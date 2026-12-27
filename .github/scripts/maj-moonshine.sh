#!/usr/bin/env bash
# Mise à jour de Moonshine : compare la version figée dans files/scripts/moonshine.sh à la dernière
# release du projet et, s'il y en a une plus récente, ouvre une pull request (version + empreinte).
# Lancé par .github/workflows/moonshine.yml. Il ne fusionne rien.
#
# Usage : maj-moonshine.sh [--essai]
#   --essai  affiche la pull request qui serait ouverte, sans rien modifier ni publier
#
# Une version n'est proposée qu'une fois : si sa PR a été fermée sans fusion, elle n'est pas rouverte.
set -euo pipefail

DEPOT="hgaiser/moonshine"
SCRIPT="files/scripts/moonshine.sh"
PREFIXE="auto/moonshine-"
RELEASES="https://github.com/${DEPOT}/releases"

ESSAI=false
case "${1:-}" in
    "") ;;
    --essai) ESSAI=true ;;
    *) echo "Usage : $0 [--essai]" >&2; exit 2 ;;
esac

erreur() { echo "::error::$*" >&2; exit 1; }

for OUTIL in gh jq curl bsdtar rpm; do
    command -v "$OUTIL" >/dev/null || erreur "outil manquant : $OUTIL"
done
cd "$(git rev-parse --show-toplevel)"

# --- Version figée et dernière version publiée (préversions et brouillons exclus par l'API) ---
ACTUELLE=$(sed -n 's/^MOONSHINE_VERSION="\(.*\)"$/\1/p' "$SCRIPT")
EMPREINTE_ACTUELLE=$(sed -n 's/^MOONSHINE_SHA256="\(.*\)"$/\1/p' "$SCRIPT")
[[ -n "$ACTUELLE" && -n "$EMPREINTE_ACTUELLE" ]] || erreur "version ou empreinte introuvable dans $SCRIPT"
TAG=$(gh api "repos/${DEPOT}/releases/latest" --jq .tag_name)
[[ "$TAG" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || erreur "numéro de version inattendu : $TAG"
NOUVELLE="${TAG#v}"

if [[ "$(printf '%s\n' "$ACTUELLE" "$NOUVELLE" | sort -V | tail -n1)" == "$ACTUELLE" ]]; then
    echo "✅ Moonshine ${ACTUELLE} est à jour (dernière release : ${NOUVELLE})"
    exit 0
fi
echo "Nouvelle version : ${ACTUELLE} → ${NOUVELLE}"

BRANCHE="${PREFIXE}${NOUVELLE}"
if ! $ESSAI; then
    # PR déjà ouverte par ce script (même fermée depuis), ou ouverte à la main pour cette version
    DEJA=$(gh pr list --state all --limit 200 --json number,title,state,headRefName,isCrossRepository |
        jq -r --arg b "$BRANCHE" --arg t "Moonshine ${NOUVELLE} " '[.[] | select(.isCrossRepository | not)
            | select(.headRefName == $b or (.state == "OPEN" and (.title | startswith($t))))][0].number // empty')
    if [[ -n "$DEJA" ]]; then
        echo "✅ Version déjà proposée par la PR #${DEJA}"
        exit 0
    fi
fi

# --- Téléchargement et vérification des deux RPM ---
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

telecharger() { # <version> <destination>
    curl -fsSL --retry 3 -o "$2" "${RELEASES}/download/v$1/moonshine-$1-1.x86_64.rpm"
}
NOM="moonshine-${NOUVELLE}-1.x86_64.rpm"
telecharger "$ACTUELLE" "$TMP/ancien.rpm"
telecharger "$NOUVELLE" "$TMP/nouveau.rpm"
echo "${EMPREINTE_ACTUELLE}  $TMP/ancien.rpm" | sha256sum -c - >/dev/null \
    || erreur "le RPM ${ACTUELLE} publié ne correspond plus à l'empreinte figée"

EMPREINTE=$(sha256sum "$TMP/nouveau.rpm" | cut -d' ' -f1)
ANNONCEE=$(curl -fsSL --retry 3 "${RELEASES}/download/${TAG}/SHA256SUMS" |
    awk -v nom="$NOM" '$2 == nom || $2 == "*" nom { print $1 }')
[[ "$EMPREINTE" == "$ANNONCEE" ]] \
    || erreur "empreinte de ${NOM} : ${EMPREINTE} calculée, « ${ANNONCEE} » dans SHA256SUMS"
echo "✅ Empreinte conforme à SHA256SUMS : ${EMPREINTE}"

# --- Ce qui change dans le paquet : fichiers, dépendances, scripts d'installation ---
# Les RPM sont seulement extraits, rien n'en est exécuté. --no-dereference : un lien symbolique
# du paquet n'est jamais suivi vers un fichier du runner.
for V in ancien nouveau; do
    mkdir "$TMP/$V"
    bsdtar -xf "$TMP/$V.rpm" -C "$TMP/$V" 2>/dev/null || erreur "extraction du RPM ($V) impossible"
    rpm -qp --requires --scripts "$TMP/$V.rpm" >"$TMP/$V/DEPENDANCES-ET-SCRIPTS" 2>/dev/null
done
CODE=0
(cd "$TMP" && diff -ruN --no-dereference ancien nouveau) >"$TMP/diff" || CODE=$?
[[ $CODE -le 1 ]] || erreur "comparaison des RPM impossible (diff : code $CODE)"

# Une description de PR est limitée à 65 536 caractères
LIMITE=40000
COUPE=""
if [[ $(wc -c <"$TMP/diff") -gt $LIMITE ]]; then
    COUPE="Comparaison coupée : la suite est à lire dans les RPM."
fi
# iconv retire un caractère coupé en deux ou un octet invalide (code 1 dans ce cas, sans gravité)
head -c "$LIMITE" "$TMP/diff" | iconv -c -f UTF-8 -t UTF-8 >"$TMP/diff.txt" || true

{
    cat <<FIN
Moonshine passe de la ${ACTUELLE} à la ${NOUVELLE}. PR ouverte automatiquement par \`moonshine.yml\`.

- Nouveautés : [notes de la ${NOUVELLE}](${RELEASES}/tag/${TAG}), [toutes les releases](${RELEASES})
- Code : [comparaison ${ACTUELLE} → ${NOUVELLE}](https://github.com/${DEPOT}/compare/v${ACTUELLE}...${TAG})
- Empreinte SHA-256 calculée sur le RPM, identique à celle de \`SHA256SUMS\`

## Avant de fusionner

- La CI (build, tests, démarrage en VM) a été lancée sur cette branche. GitHub peut aussi afficher un build « en attente d'approbation » : c'est le même, inutile de l'approuver.
- Lire les changements du paquet ci-dessous, surtout le service, les règles udev et polkit et les scripts d'installation.
- La CI ne teste pas un vrai stream.
- Fermer cette PR sans la fusionner écarte la ${NOUVELLE} ; la version suivante sera proposée normalement.

## Changements dans le paquet

FIN
    echo '~~~~~~~~~~~~diff'
    cat "$TMP/diff.txt"
    echo
    echo '~~~~~~~~~~~~'
    echo "$COUPE"
} >"$TMP/corps.md"
TITRE="Moonshine ${NOUVELLE} (mise à jour automatique)"

if $ESSAI; then
    printf '\n--- Essai, rien n'\''est publié ---\n%s\n\n' "$TITRE"
    cat "$TMP/corps.md"
    exit 0
fi

# --- Branche, pull request, CI ---
sed -i -e "s/^MOONSHINE_VERSION=.*/MOONSHINE_VERSION=\"${NOUVELLE}\"/" \
    -e "s/^MOONSHINE_SHA256=.*/MOONSHINE_SHA256=\"${EMPREINTE}\"/" "$SCRIPT"
git switch -q -C "$BRANCHE"
git -c user.name="github-actions[bot]" \
    -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
    commit -q -m "$TITRE" -- "$SCRIPT"
# --force : la branche peut rester d'un lancement interrompu avant l'ouverture de la PR
git push -q --force origin "$BRANCHE"

URL=$(gh pr create --base main --head "$BRANCHE" --title "$TITRE" --body-file "$TMP/corps.md" \
    --assignee "$GITHUB_REPOSITORY_OWNER") \
    || erreur "PR refusée. Vérifier Settings › Actions › General › « Allow GitHub Actions to create and approve pull requests », puis relancer ce workflow."
echo "✅ PR ouverte : ${URL}"

# Une PR ouverte avec le jeton de GitHub Actions attend une approbation manuelle pour lancer la CI ;
# workflow_dispatch la lance tout de suite. Hors de main, build.yml ne publie jamais « latest ».
gh workflow run build.yml --ref "$BRANCHE"
echo "✅ CI lancée sur ${BRANCHE}"

# Les PR automatiques des versions précédentes, encore ouvertes, sont remplacées par celle-ci
gh pr list --state open --limit 200 --json number,headRefName,isCrossRepository,author |
    jq -r --arg p "$PREFIXE" --arg b "$BRANCHE" '.[] | select((.isCrossRepository | not) and .author.is_bot
        and (.headRefName | startswith($p)) and .headRefName != $b) | .number' |
    while read -r NUMERO; do
        gh pr close "$NUMERO" --delete-branch --comment "Remplacée par ${URL}" </dev/null
    done
