#!/usr/bin/env bash
# =============================================================================
# Tests de fumée de l'image Bazzora (exécutés en CI avant toute publication)
#
# Usage : test-image.sh <image-à-tester> <image-de-base>
#   ex. : test-image.sh ghcr.io/0xreaven/bazzora@sha256:... ghcr.io/ublue-os/bazzite-gnome:latest
#
# Chaque test affiche ✅ / ❌. Le script se termine en erreur si au moins un test
# échoue : le job de promotion vers « latest » n'est alors jamais exécuté.
#
# Les vérifications sensibles aux défauts de Bazzite elle-même (bootc lint,
# schémas glib stricts) sont comparées à l'image de base : un défaut déjà présent
# en amont n'est qu'un avertissement, seule une régression introduite par
# Bazzora fait échouer la CI.
# =============================================================================
set -uo pipefail

IMAGE="${1:?image à tester manquante}"
BASE="${2:?image de base manquante}"
RECIPE="${RECIPE:-recipes/recipe.yml}"
ECHECS=0

ok()      { echo "✅ $*"; }
ko()      { echo "❌ $*"; ECHECS=$((ECHECS + 1)); }
attention() { echo "⚠️  $*"; }
section() { echo; echo "::group::$*"; }
fin()     { echo "::endgroup::"; }

# Exécute une commande dans l'image testée (réseau coupé : l'image doit être autonome)
dans_image() { podman run --rm --network=none "$IMAGE" "$@"; }
dans_base()  { podman run --rm --network=none "$BASE" "$@"; }

# Lance une vérification ; si elle échoue, la rejoue sur la base pour distinguer
# une régression Bazzora d'un défaut hérité de Bazzite.
compare_base() {
    local nom=$1; shift
    if dans_image "$@" >/tmp/sortie.log 2>&1; then
        ok "$nom"
        return
    fi
    if [ "$BASE_PULLED" != 1 ]; then
        podman pull -q "$BASE" >/dev/null && BASE_PULLED=1
    fi
    if dans_base "$@" >/dev/null 2>&1; then
        ko "$nom (régression par rapport à la base)"
        sed 's/^/    /' /tmp/sortie.log | tail -40
    else
        attention "$nom échoue aussi sur la base Bazzite : défaut amont, non bloquant"
    fi
}
BASE_PULLED=0

# -----------------------------------------------------------------------------
section "1. Conformité bootc"
compare_base "bootc container lint" bootc container lint
fin

# -----------------------------------------------------------------------------
section "2. Commandes ujust"
if dans_image ujust --summary >/tmp/ujust.txt 2>&1; then
    ok "le justfile ujust complet se charge (aucune recette en double)"
    for recette in update bazzora-update bazzora-doctor restore-skel setup-gsconnect manage-vscode \
                   toggle-amdgpu-overdrive global-fsr4 check-anticheat toggle-proton-hdr \
                   toggle-flatpak-setup clean-bazzora manage-claude-desktop manage-ollama toggle-scx \
                   toggle-moonshine; do
        if grep -qx "$recette" < <(tr ' ' '\n' </tmp/ujust.txt); then
            ok "recette ujust présente : $recette"
        else
            ko "recette ujust absente : $recette"
        fi
    done
    # Recettes de Bazzora : toutes rangées dans la catégorie [bazzora] de « ujust »
    # (le just de l'image lit 60-bazzora.just du dépôt et le décrit en JSON)
    if JSON=$(podman run --rm -i --network=none "$IMAGE" \
            sh -c 'cat >/tmp/bazzora.just && just --justfile /tmp/bazzora.just --dump --dump-format json' \
            <files/justfiles/60-bazzora.just 2>/dev/null) \
       && HORS=$(jq -r '.recipes[] | select(.private | not)
                 | select([.attributes[]? | objects | .group? // empty] | index("bazzora") | not)
                 | .name' <<<"$JSON"); then
        if [ -z "$HORS" ]; then
            ok "recettes Bazzora regroupées dans [bazzora] ($(jq '.recipes | length' <<<"$JSON") recettes)"
        else
            ko "recettes Bazzora hors de la catégorie [bazzora] : $(tr '\n' ' ' <<<"$HORS")"
        fi
    else
        attention "catégorie [bazzora] non vérifiée (just ou jq n'a pas pu lire 60-bazzora.just)"
    fi
    # Recettes Bazzite masquées ([private]) : absentes de la liste
    VISIBLES=""
    while IFS= read -r recette; do
        case "$recette" in ''|'#'*) continue ;; esac
        grep -qx "$recette" < <(tr ' ' '\n' </tmp/ujust.txt) && VISIBLES+="$recette "
    done < <(dans_image cat /usr/share/bazzora/ujust-masked.list)
    if [ -z "$VISIBLES" ]; then
        ok "recettes Bazzite sans objet masquées"
    else
        ko "recettes censées être masquées mais visibles : $VISIBLES"
    fi
else
    ko "ujust ne se charge pas"
    sed 's/^/    /' /tmp/ujust.txt | tail -20
fi
fin

# -----------------------------------------------------------------------------
section "3. Paquets (debloat et ajouts)"
mapfile -t RETIRES < <(yq -r '.modules[] | select(.type == "dnf") | .remove.packages[]' "$RECIPE")
mapfile -t AJOUTES < <(yq -r '.modules[] | select(.type == "dnf") | .install.packages[]' "$RECIPE")

PRESENTS=$(dans_image rpm -q "${RETIRES[@]}" 2>&1 | grep -v "is not installed" || true)
if [ -z "$PRESENTS" ]; then
    ok "les ${#RETIRES[@]} paquets de « remove: » sont absents"
else
    ko "paquets censés être retirés mais présents :"
    sed 's/^/    /' <<<"$PRESENTS"
fi

MANQUANTS=$(dans_image rpm -q "${AJOUTES[@]}" 2>&1 | grep "is not installed" || true)
if [ -z "$MANQUANTS" ]; then
    ok "les ${#AJOUTES[@]} paquets de « install: » sont présents"
else
    ko "paquets ajoutés manquants :"
    sed 's/^/    /' <<<"$MANQUANTS"
fi

# Paquets volontairement conservés : matériel utilisé, snapshots, gestion multi-GPU, et paquets
# génériques orphelins au sens RPM mais utilisés (ils disparaîtraient si auto-remove était activé)
GARDES=(cardwire ds-inhibit snapper bees btrfs-assistant broadcom-wl kmod-evdi new-lg4ff hid-fanatecff hid-tmff2 t150-driver
        dbus-broker rsync dnsmasq pciutils)
ABSENTS=$(dans_image rpm -q "${GARDES[@]}" 2>&1 | grep "is not installed" || true)
if [ -z "$ABSENTS" ]; then
    ok "les ${#GARDES[@]} paquets conservés sont présents"
else
    # Un paquet absent aussi de la base Bazzite (module noyau pas encore reconstruit pour un
    # nouveau noyau, paquet retiré en amont) n'est pas une régression Bazzora : avertissement seulement.
    if [ "$BASE_PULLED" != 1 ]; then
        podman pull -q "$BASE" >/dev/null && BASE_PULLED=1
    fi
    REGRESSIONS=""
    while read -r paquet; do
        if dans_base rpm -q "$paquet" >/dev/null 2>&1; then
            REGRESSIONS+="$paquet"$'\n'
        else
            attention "$paquet absent aussi de la base Bazzite : défaut amont, non bloquant"
        fi
    done < <(awk '{print $2}' <<<"$ABSENTS")
    if [ -z "$REGRESSIONS" ]; then
        ok "paquets conservés : aucun retiré par Bazzora"
    else
        ko "paquets censés être conservés mais retirés par Bazzora :"
        sed '/^$/d; s/^/    /' <<<"$REGRESSIONS"
    fi
fi

# Paquets interdits par la politique Full AMD (qu'ils viennent de la base ou non)
INTERDITS=$(dans_image bash -c 'rpm -qa | grep -Ei "^(waydroid|hhd|inputplumber|nvidia)" || true')
if [ -z "$INTERDITS" ]; then
    ok "aucun paquet Waydroid / handheld / Nvidia"
else
    ko "paquets interdits détectés :"
    sed 's/^/    /' <<<"$INTERDITS"
fi

# Dépôts COPR de la recette : utiles au build seulement (repos.cleanup). Laissés actifs, chaque mise à
# jour d'un PC avec des paquets superposés les interrogerait.
mapfile -t COPRS < <(yq -r '.modules[] | select(.type == "dnf") | .repos.copr[]' "$RECIPE")
COPR_ACTIFS=$(dans_image bash -c '
    for copr in "$@"; do
        for f in /etc/yum.repos.d/*.repo; do
            grep -qiF "[copr:copr.fedorainfracloud.org:${copr/\//:}]" "$f" 2>/dev/null \
                && grep -qE "^enabled[[:space:]]*=[[:space:]]*1" "$f" && echo "$copr ($f)"
        done
    done' _ "${COPRS[@]}" || true)
if [ -z "$COPR_ACTIFS" ]; then
    ok "les ${#COPRS[@]} dépôts COPR de la recette sont désactivés dans l'image"
else
    ko "dépôts COPR encore activés dans l'image :"
    sed 's/^/    /' <<<"$COPR_ACTIFS"
fi

# Accompagnement de Waydroid livré par Bazzite hors du paquet (retiré par debloat.sh). Un fichier
# apparu en amont sous un nouveau nom n'est pas une régression Bazzora : avertissement seulement.
RESTES_WAYDROID=$(dans_image bash -c 'ls -d /usr/bin/waydroid-* /usr/libexec/waydroid-* /etc/default/waydroid-* /usr/share/applications/Waydroid /usr/share/polkit-1/*/*waydroid* 2>/dev/null || true')
if [ -z "$RESTES_WAYDROID" ]; then
    ok "aucun reste de Waydroid (lanceur, scripts, règles polkit)"
else
    attention "restes de Waydroid à ajouter à debloat.sh :"
    sed 's/^/    /' <<<"$RESTES_WAYDROID"
fi

# Initramfs reconstruit : les modules noyau et règles de chargement retirés n'y sont plus
INITRAMFS=$(dans_image bash -c 'lsinitrd /usr/lib/modules/*/initramfs.img' 2>&1 || true)
if ! grep -q "systemd-modules-load" <<<"$INITRAMFS"; then
    ko "initramfs illisible"
    sed 's/^/    /' <<<"$INITRAMFS" | tail -10
else
    # Modules hors noyau des paquets retirés et leurs règles modules-load.d
    RESTES=$(grep -oE '(extra/(gcadapter_oc|kvmfr|system76|openrazer)[^ ]*|modules-load\.d/(gcadapter_oc|kvmfr|system76-driver|system76-io|open-vm-tools)\.conf)' <<<"$INITRAMFS" | sort -u || true)
    if [ -z "$RESTES" ]; then
        ok "initramfs sans les modules retirés"
    else
        ko "initramfs non reconstruit, éléments retirés encore présents :"
        sed 's/^/    /' <<<"$RESTES"
    fi

    # Écran de démarrage : le filigrane Bazzora doit être celui embarqué dans l'initramfs
    FILIGRANE=usr/share/plymouth/themes/spinner/watermark.png
    if ! grep -q "$FILIGRANE" <<<"$INITRAMFS"; then
        attention "filigrane Plymouth absent de l'initramfs (thème non embarqué)"
    elif dans_image bash -c "cmp -s <(lsinitrd -f $FILIGRANE /usr/lib/modules/*/initramfs.img) /$FILIGRANE"; then
        ok "initramfs avec le filigrane Bazzora"
    else
        ko "initramfs : le filigrane Plymouth n'est pas celui de Bazzora"
    fi
fi
fin

# -----------------------------------------------------------------------------
section "4. Services systemd"
etat() { dans_image systemctl is-enabled "$1" 2>/dev/null || true; }
[ "$(etat lactd.service)" = "enabled" ] && ok "lactd.service activé" || ko "lactd.service non activé ($(etat lactd.service))"
[ "$(etat bazzora-btrfs-compress.service)" = "enabled" ] && ok "bazzora-btrfs-compress.service activé" \
    || ko "bazzora-btrfs-compress.service non activé ($(etat bazzora-btrfs-compress.service))"
if dans_image systemd-analyze verify /usr/lib/systemd/system/bazzora-btrfs-compress.service >/tmp/verify.log 2>&1; then
    ok "bazzora-btrfs-compress.service valide (systemd-analyze verify)"
else
    ko "bazzora-btrfs-compress.service invalide"
    sed 's/^/    /' /tmp/verify.log | tail -20
fi
# Moonshine : service livré désactivé (ujust toggle-moonshine), relancé tant que /run/user/<uid> manque
if dans_image systemd-analyze verify moonshine@root.service >/tmp/verify.log 2>&1; then
    ok "moonshine@.service valide (systemd-analyze verify)"
else
    ko "moonshine@.service invalide"
    sed 's/^/    /' /tmp/verify.log | tail -20
fi
[ "$(etat moonshine@root.service)" = "disabled" ] && ok "moonshine@.service désactivé par défaut" \
    || ko "moonshine@.service : « $(etat moonshine@root.service) » (disabled attendu)"
for unite in cockpit.socket cockpit.service; do
    [ "$(etat "$unite")" = "masked" ] && ok "$unite masqué" || ko "$unite non masqué ($(etat "$unite"))"
done
# Mises à jour par uupd (Bazzite) : le déploiement en cours est épinglé avant chaque passage.
# Un service renommé en amont rendrait le complément inopérant : le test échoue alors.
[ "$(etat uupd.timer)" = "enabled" ] && ok "uupd.timer activé (mises à jour automatiques)" || ko "uupd.timer non activé ($(etat uupd.timer))"
for unite in uupd.service uupd-manual.service; do
    if dans_image test -f "/usr/lib/systemd/system/$unite" \
        && dans_image grep -qx 'ExecStartPre=-/usr/libexec/bazzora/pin-deployment' \
            "/usr/lib/systemd/system/$unite.d/10-bazzora-pin.conf"; then
        ok "$unite : épinglage avant mise à jour"
    else
        ko "$unite : épinglage absent (service introuvable ou complément non chargé)"
    fi
done
fin

# -----------------------------------------------------------------------------
section "5. Fichiers de configuration"
for fichier in \
    /etc/environment.d/10-amd-gaming.conf \
    /etc/sysctl.d/99-bazzora-gaming.conf \
    /etc/tmpfiles.d/bazzora-thp.conf \
    /etc/profile.d/bazzora-firstrun.sh \
    /etc/profile.d/bazzora-starship.sh \
    /etc/profile.d/bazzora-fastfetch.sh \
    /etc/fastfetch/config.jsonc \
    /etc/gtk-3.0/settings.ini \
    /etc/gtk-4.0/settings.ini \
    /etc/pipewire/pipewire.conf.d/10-bazzora-gaming.conf \
    /etc/skel/.config/starship.toml \
    /etc/skel/.config/MangoHud/MangoHud.conf \
    /etc/skel/.config/scopebuddy/scb.conf \
    /usr/share/bazzora/logo/bazzora.svg \
    /usr/share/bazzora/logo/bazzora-nom.svg \
    /usr/share/bazzora/logo/fastfetch.ansi \
    /usr/share/plymouth/themes/spinner/watermark.png \
    /usr/share/backgrounds/bazzora/background.jpg \
    /usr/share/icons/Bibata-Modern-Ice/index.theme \
    /usr/share/icons/default/index.theme \
    /usr/libexec/bazzora/pin-deployment \
    /usr/libexec/bazzora/doctor \
    /usr/libexec/bazzora/btrfs-compress \
    /usr/libexec/bazzora/update \
    /usr/bin/moonshine \
    /usr/share/bazzora/moonshine/config.toml \
    /usr/lib/firewalld/services/moonshine.xml \
    /usr/lib/systemd/system/moonshine@.service.d/10-bazzora.conf \
    /usr/lib/udev/rules.d/72-moonshine-isolation.rules \
    /usr/lib/sysusers.d/moonshine.conf \
    /usr/lib/systemd/system/bazzora-btrfs-compress.service \
    /usr/share/bazzora/ujust-masked.list \
    /usr/lib/tuned/profiles/throughput-performance-bazzora/tuned.conf \
    /usr/share/ublue-os/motd/tips/20-bazzora.md \
    /usr/share/ublue-os/icons/update.svg \
    /usr/share/fonts/fira-code/FiraCode-Regular.ttf \
    /usr/share/fonts/nerd-fonts/SymbolsNerdFont-Regular.ttf \
    /etc/fonts/conf.d/10-nerd-font-symbols.conf; do
    if dans_image test -s "$fichier"; then ok "$fichier"; else ko "$fichier manquant ou vide"; fi
done

for variable in MESA_SHADER_CACHE_MAX_SIZE=50G XCURSOR_THEME=Bibata-Modern-Ice; do
    if dans_image grep -qx "$variable" /etc/environment.d/10-amd-gaming.conf; then
        ok "variable $variable"
    else
        ko "variable $variable absente"
    fi
done

# Mode « performance » : profil tuned Bazzora (garde les limites dirty_bytes de Bazzora)
if dans_image grep -qx 'performance=throughput-performance-bazzora' /etc/tuned/ppd.conf; then
    ok "ppd.conf : performance → throughput-performance-bazzora"
else
    ko "ppd.conf : le mode performance n'utilise pas le profil tuned Bazzora"
fi

for script in pin-deployment doctor btrfs-compress update; do
    if dans_image test -x "/usr/libexec/bazzora/$script"; then
        ok "$script exécutable"
    else
        ko "$script non exécutable"
    fi
done

# Raccourci « Mises à jour système » : celui de Bazzora, pas celui de Bazzite
if dans_image grep -q "ujust bazzora-update" /usr/share/applications/system-update.desktop; then
    ok "raccourci « Mises à jour système » vers ujust bazzora-update"
else
    ko "raccourci « Mises à jour système » absent ou remplacé (ujust bazzora-update attendu)"
fi

# Bold Brew : lanceur de Bazzite (installe bbrew au premier lancement), plus remplacé par Bazzora
if dans_image grep -q "bbrew-helper" /usr/share/applications/bbrew.desktop; then
    ok "lanceur Bold Brew de Bazzite"
else
    ko "lanceur Bold Brew absent ou remplacé (bbrew-helper attendu)"
fi

# Signature : la politique de conteneurs connaît la clé Bazzora (installation par l'ISO en « ostree-image-signed »)
if dans_image grep -q "ghcr.io/0xreaven/bazzora" /etc/containers/policy.json; then
    ok "policy.json : signature Bazzora exigée"
else
    ko "policy.json : aucune règle pour ghcr.io/0xreaven/bazzora"
fi

# Secure Boot : l'installateur (disk_config/iso.toml) enrôle cette clé avec mokutil
if dans_image test -s /etc/pki/akmods/certs/akmods-ublue.der && dans_image test -x /usr/bin/mokutil; then
    ok "clé Secure Boot Universal Blue et mokutil présents (enrôlement à l'installation)"
else
    ko "clé /etc/pki/akmods/certs/akmods-ublue.der ou mokutil absent : l'ISO ne peut plus préparer Secure Boot"
fi

# Identité : bannière et image-info.json décrivent Bazzora
NOM_IMAGE=$(dans_image jq -r '."image-name"' /usr/share/ublue-os/image-info.json 2>/dev/null || true)
[ "$NOM_IMAGE" = "bazzora" ] && ok "image-info.json : image-name = bazzora" || ko "image-info.json : image-name = ${NOM_IMAGE:-illisible}"
if dans_image grep -q "Bienvenue sur Bazzora" /usr/share/ublue-os/motd/template.md; then
    ok "bannière d'accueil Bazzora"
else
    ko "bannière d'accueil non personnalisée"
fi
# Raccourcis clavier : fournis par le fichier dconf de Bazzite, qui doit rester en place
if dans_image grep -q "ptyxis --new-window" /etc/dconf/db/distro.d/00-bazzite-desktop-silverblue-global; then
    ok "raccourcis clavier Bazzite conservés (Ctrl+Alt+T, Mission Center)"
else
    ko "raccourcis clavier absents de /etc/dconf/db/distro.d/00-bazzite-desktop-silverblue-global"
fi
if [ -n "$(dans_image bash -c 'ls /usr/share/ublue-os/motd/tips/{20-bazzite,30-gnome}.md 2>/dev/null')" ]; then
    ko "astuces Bazzite sur des éléments retirés (Lutris, Waydroid, Compiz, Hot Edge) encore présentes"
else
    ok "astuces de la bannière adaptées à Bazzora"
fi
fin

# -----------------------------------------------------------------------------
section "6. Syntaxe des scripts et configurations"
# bash -n ne lit que son premier argument : un appel par fichier
if dans_image bash -c 'r=0; for f in "$@"; do bash -n "$f" || r=1; done; exit $r' _ \
        /etc/profile.d/bazzora-{firstrun,starship,fastfetch}.sh \
        /usr/libexec/bazzora/{pin-deployment,doctor,btrfs-compress}; then
    ok "scripts shell valides"
else
    ko "erreur de syntaxe dans un script shell"
fi

# Affichage de « ujust bazzora-update » : relit un court journal uupd (format réel) et vérifie le résumé.
# /usr/libexec/uupd-update doit exister : c'est lui que le script lance pour une vraie mise à jour.
dans_image test -x /usr/libexec/uupd-update && ok "uupd-update de Bazzite présent" \
    || ko "/usr/libexec/uupd-update absent : ujust bazzora-update ne peut plus lancer la mise à jour"
JOURNAL_UUPD='{"level":"INFO","msg":"Updating","module":"system","status":"starting","title":"System","progress":0,"total":4,"overall":0}
{"level":"INFO","msg":"Command output","module":"system","status":"running","output":"[1/2] Fetching ostree chunk abc (50,1 Mo)...done"}
{"level":"INFO","msg":"Command output","module":"system","status":"running","output":"Staging deployment...done"}
{"level":"INFO","msg":"System module has completed.","module":"system","status":"finished","exit_code":0}
{"level":"INFO","msg":"Updating","module":"brew","status":"starting","title":"Brew","progress":1,"total":4,"overall":25}
{"level":"INFO","msg":"Command output","module":"brew","status":"running","output":"==> Upgraded 2 outdated packages:"}
{"level":"INFO","msg":"Brew module has completed.","module":"brew","status":"finished","exit_code":0}
{"level":"INFO","msg":"Updating","module":"flatpak","status":"starting","title":"Flatpak","progress":2,"total":4,"overall":50}
{"level":"INFO","msg":"Command output","module":"flatpak","status":"running","output":"Nothing to update."}
{"level":"INFO","msg":"Flatpak module has completed.","module":"flatpak","status":"finished","exit_code":1}
{"level":"INFO","msg":"Updates Completed Successfully"}'
if RESUME=$(printf '%s\n' "$JOURNAL_UUPD" | podman run -i --rm --network=none "$IMAGE" \
        /usr/libexec/bazzora/update --rejouer /dev/stdin 2>&1); then
    ko "bazzora-update : un module en échec doit donner un code de sortie non nul"
elif grep -q "nouvelle image téléchargée" <<<"$RESUME" && grep -q "2 paquets mis à jour" <<<"$RESUME" \
        && grep -q "Flatpak.*échec" <<<"$RESUME"; then
    ok "bazzora-update : résumé du journal uupd correct"
else
    ko "bazzora-update : résumé inattendu"; echo "$RESUME" | sed 's/^/    /'
fi

# Moonshine : bibliothèques présentes, configuration de départ lue par le programme lui-même.
# Sans carte graphique, son diagnostic échoue ensuite : seule la lecture du fichier compte ici.
LIBS_MS=$(dans_image ldd /usr/bin/moonshine 2>&1 || true)
if grep -q 'libopus' <<<"$LIBS_MS" && ! grep -q 'not found' <<<"$LIBS_MS"; then
    ok "moonshine : bibliothèques présentes"
else
    ko "moonshine : bibliothèque manquante"
    sed 's/^/    /' <<<"$LIBS_MS" | tail -20
fi
SORTIE_MS=$(dans_image env MOONSHINE_LOG=info timeout 60 moonshine /usr/share/bazzora/moonshine/config.toml healthcheck 2>&1 || true)
if grep -q 'GPU\|Vulkan' <<<"$SORTIE_MS" && ! grep -q 'configuration file' <<<"$SORTIE_MS"; then
    ok "moonshine : configuration de départ valide"
else
    ko "moonshine : configuration de départ refusée ou diagnostic illisible"
    sed 's/^/    /' <<<"$SORTIE_MS" | tail -20
fi
if dans_image firewall-offline-cmd --info-service=moonshine >/tmp/pare-feu.log 2>&1; then
    ok "pare-feu : service moonshine reconnu"
else
    ko "pare-feu : service moonshine invalide"
    sed 's/^/    /' /tmp/pare-feu.log | tail -10
fi

if dans_image systemd-tmpfiles --dry-run --create \
        /etc/tmpfiles.d/bazzora-thp.conf >/tmp/tmpfiles.log 2>&1; then
    ok "règles tmpfiles.d valides"
else
    ko "règles tmpfiles.d invalides"
    sed 's/^/    /' /tmp/tmpfiles.log | tail -20
fi

if dans_image bash -c 'd=$(mktemp -d) && dconf compile "$d/db" /etc/dconf/db/distro.d'; then
    ok "base dconf distro.d compilable"
else
    ko "base dconf distro.d invalide"
fi

compare_base "schémas GSettings stricts (glib-compile-schemas --strict)" \
    glib-compile-schemas --strict --dry-run /usr/share/glib-2.0/schemas

# Une valeur invalide dans un override est ignorée sans erreur hors mode strict : on lit les valeurs effectives
lire() { dans_image env GSETTINGS_BACKEND=memory gsettings get "$1" "$2" 2>/dev/null || true; }
for cle in "org.gnome.desktop.interface cursor-theme 'Bibata-Modern-Ice'" \
           "org.gnome.desktop.interface icon-theme 'Papirus-Dark'" \
           "org.gnome.desktop.peripherals.mouse accel-profile 'flat'"; do
    read -r schema nom attendu <<<"$cle"
    VALEUR=$(lire "$schema" "$nom")
    [ "$VALEUR" = "$attendu" ] && ok "$schema $nom = $VALEUR" || ko "$schema $nom = ${VALEUR:-illisible} ($attendu attendu)"
done

# Indexeur LocalSearch : préfixes Wine et bibliothèques de jeux exclus
for cle in "ignored-directories-with-content system.reg" "ignored-directories compatdata"; do
    read -r nom attendu <<<"$cle"
    if grep -q "'$attendu'" <<<"$(lire org.freedesktop.Tracker3.Miner.Files "$nom")"; then
        ok "indexeur : $nom contient $attendu"
    else
        ko "indexeur : $nom ne contient pas $attendu"
    fi
done

if dans_image python3 -c 'import tomllib; tomllib.load(open("/etc/skel/.config/starship.toml", "rb"))' 2>/dev/null; then
    ok "configuration Starship valide"
else
    ko "configuration Starship invalide"
fi

if dans_image python3 -c 'import json; json.load(open("/etc/fastfetch/config.jsonc"))' 2>/dev/null; then
    ok "configuration Fastfetch valide"
else
    ko "configuration Fastfetch invalide"
fi

# Écran de connexion : le logo que GDM affiche (clé logo de org.gnome.login-screen) est celui de Bazzora.
# Le greeter lit le profil dconf « gdm » (dont /usr/share/gdm/greeter-dconf-defaults, base compilée),
# puis les valeurs par défaut des schémas.
LOGO_GDM=$(grep -m1 . < <(dans_image bash -c 'DCONF_PROFILE=gdm dconf read /org/gnome/login-screen/logo 2>/dev/null; gsettings get org.gnome.login-screen logo 2>/dev/null' | tr -d "'") || true)
if [ -z "$LOGO_GDM" ]; then
    ko "logo GDM : réglage introuvable (profil dconf gdm, schéma org.gnome.login-screen)"
    dans_image bash -c 'cat /etc/dconf/profile/gdm 2>&1; grep -rlas -e gdm-logo -e login-screen /usr/share/gdm /etc/dconf /usr/share/glib-2.0/schemas 2>/dev/null' | sed 's/^/    /' | head -20
elif [ "$(dans_image sha256sum "$LOGO_GDM" 2>/dev/null | cut -d' ' -f1)" = "$(sha256sum files/system/usr/share/pixmaps/fedora-gdm-logo.png | cut -d' ' -f1)" ]; then
    ok "logo GDM Bazzora ($LOGO_GDM)"
else
    ko "logo GDM : $LOGO_GDM n'est pas le logo Bazzora"
fi

# Paramètres > À propos : l'icône nommée par LOGO= dans os-release est le cristal Bazzora
LOGO_OS=$(dans_image bash -c '. /usr/lib/os-release; echo "${LOGO:-}"' 2>/dev/null || true)
ICONE_OS="/usr/share/icons/hicolor/scalable/places/${LOGO_OS}.svg"
if [ -z "$LOGO_OS" ]; then
    ko "logo système : LOGO= absent de /usr/lib/os-release"
elif [ "$(dans_image sha256sum "$ICONE_OS" 2>/dev/null | cut -d' ' -f1)" = "$(sha256sum files/system/usr/share/bazzora/logo/bazzora.svg | cut -d' ' -f1)" ]; then
    ok "logo système Bazzora ($ICONE_OS)"
else
    ko "logo système : $ICONE_OS (LOGO=$LOGO_OS) n'est pas le logo Bazzora"
fi

# Icônes PNG du logo (toutes les tailles que Bazzite remplace) : celles de Bazzora
ICONES_PNG=(files/system/usr/share/icons/hicolor/*/bazzite-logo-icon.png)
if [ "$(dans_image sha256sum "${ICONES_PNG[@]#files/system}" 2>/dev/null | cut -d' ' -f1)" = "$(sha256sum "${ICONES_PNG[@]}" | cut -d' ' -f1)" ]; then
    ok "icônes PNG du logo : les ${#ICONES_PNG[@]} tailles sont celles de Bazzora"
else
    ko "icônes PNG du logo : au moins une taille n'est pas celle de Bazzora"
fi

# Paramètres > À propos : gnome-control-center de Fedora est compilé avec des logos fixes
# (/usr/share/pixmaps/fedora_logo_med.png, fedora_whitelogo_med.png pour le thème sombre) prioritaires sur LOGO=
LOGOS_GCC=$(dans_image bash -c "grep -aohE '/usr/share/pixmaps/[A-Za-z0-9_.-]+[.](png|svg)' /usr/bin/gnome-control-center | sort -u" 2>/dev/null || true)
if [ -z "$LOGOS_GCC" ]; then
    attention "À propos : aucun logo fixe dans gnome-control-center (l'icône LOGO= est utilisée)"
fi
for logo in $LOGOS_GCC; do
    if [ -f "files/system$logo" ] && [ "$(dans_image sha256sum "$logo" 2>/dev/null | cut -d' ' -f1)" = "$(sha256sum "files/system$logo" | cut -d' ' -f1)" ]; then
        ok "À propos : $logo est le logo Bazzora"
    else
        ko "À propos : $logo n'est pas le logo Bazzora"
    fi
done

# Nom affiché (titre des entrées GRUB créées par ostree, À propos) : Bazzora ; identifiant inchangé (outils Bazzite)
NOMS_OS=$(dans_image bash -c '. /usr/lib/os-release; echo "$NAME|$PRETTY_NAME|${BOOTLOADER_NAME:-}|$ID"' 2>/dev/null || true)
IFS='|' read -r OS_NAME OS_PRETTY OS_BOOT OS_ID <<<"$NOMS_OS"
if [ "$OS_NAME" = "Bazzora" ] && [[ "$OS_PRETTY" == Bazzora* ]] && [[ -z "$OS_BOOT" || "$OS_BOOT" == Bazzora* ]] && [ "$OS_ID" = "bazzite" ]; then
    ok "os-release : nom affiché « $OS_PRETTY », ID=$OS_ID conservé"
else
    ko "os-release : NAME=$OS_NAME PRETTY_NAME=$OS_PRETTY BOOTLOADER_NAME=$OS_BOOT ID=$OS_ID"
fi

# « fastfetch » doit utiliser la configuration Bazzora, pas celle de Bazzite (alias de bazzite-neofetch.sh)
# Shell de connexion interactif : /etc/profile lit /etc/profile.d/*.sh comme sur le bureau
# (le dossier personnel de root est vide dans le conteneur, sans .bashrc pour lire /etc/bashrc).
ALIAS_FF=$(dans_image bash -lic 'alias fastfetch' 2>/dev/null || true)
if grep -q '/etc/fastfetch/config.jsonc' <<<"$ALIAS_FF"; then
    ok "alias fastfetch vers la configuration Bazzora"
else
    ko "alias fastfetch : la configuration Bazzite reste utilisée (${ALIAS_FF:-aucun alias})"
fi
fin

# -----------------------------------------------------------------------------
echo
if [ "$ECHECS" -eq 0 ]; then
    echo "🎉 Tous les tests sont passés : l'image peut être publiée."
else
    echo "🛑 $ECHECS test(s) en échec : l'image ne sera PAS publiée."
    exit 1
fi
