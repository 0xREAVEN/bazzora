# CLAUDE.md

Consignes pour Claude (et tout contributeur) qui travaille dans ce dépôt.

## Le projet

Bazzora est une image OCI immuable, construite avec BlueBuild au-dessus de
`ghcr.io/ublue-os/bazzite-gnome` (tag `stable-45`, Fedora 45), pour un PC
fixe Full AMD (Ryzen 7 9800X3D + Radeon RX 9070 XT). Principe : garder tout
ce que Bazzite fait bien, ajouter quelques outils et réglages, et ne retirer
que ce qui tourne, se charge au démarrage ou s'affiche sans servir sur cette
machine.

Aucun gain de performance n'est revendiqué tant qu'il n'est pas mesuré. Ne
pas écrire « plus rapide » ou « optimisé » dans la doc ou les commits sans
mesure à l'appui.

Bazzite change souvent (depuis décembre 2026, sa base GNOME vient de
`fedora-remix-atomic-desktops-preview`). Toute affirmation sur Bazzite se
vérifie sur son contenu réel (dépôt `ublue-os/bazzite`, image publiée), pas
de mémoire.

## Organisation

- `recipes/recipe.yml` : la recette BlueBuild. Paquets par le module `dnf`
  (rpm-ostree refuse de tourner dans un build depuis Fedora 45). Chaque
  paquet retiré est commenté avec la raison du retrait. `image-version` fixe
  la version Fedora suivie (`stable-<N>`) ; la CI et l'ISO la lisent.
- `files/system/` : copié tel quel à la racine de l'image (`/etc`, `/usr`),
  y compris les logos (`usr/share/bazzora/logo/`, icônes et `pixmaps`
  remplacés, filigrane Plymouth) et les surcharges systemd d'uupd.
- `files/scripts/` : scripts exécutés au build. `debloat.sh` (extensions
  GNOME, overrides glib, curseur, recettes ujust masquées),
  `os-release.sh` (nom affiché « Bazzora » dans GRUB et À propos) et
  `moonshine.sh` (RPM de Moonshine, version et empreinte figées, tenues à
  jour par `moonshine.yml` : Dependabot ne le suit pas).
- `files/justfiles/60-bazzora.just` : les commandes `ujust` de Bazzora. La
  dernière ligne de commentaire au-dessus d'une recette sert de description.
  Toute recette va dans `[group("bazzora")]` (vérifié par `test-image.sh`).
- `files/system/usr/libexec/bazzora/` : `doctor` (diagnostic en lecture
  seule), `pin-deployment` (épingle de secours avant chaque mise à jour),
  `btrfs-compress` (service de compression), `update` (Python : affichage
  de `ujust bazzora-update` au-dessus d'uupd, qui fait la vraie mise à jour).
- `files/system/usr/share/bazzora/ujust-masked.list` : recettes ujust de
  Bazzite masquées (attribut `[private]`, toujours appelables par leur nom).
- `.github/workflows/build.yml` : build, tests, démarrage en VM, promotion.
- `.github/workflows/build-iso.yml` + `disk_config/iso.toml` : l'ISO
  (bootc-image-builder), lancée à la main depuis `main`.
- `.github/workflows/cleanup.yml` : nettoyage hebdomadaire du registre.
- `.github/workflows/moonshine.yml` + `.github/scripts/maj-moonshine.sh` :
  chaque lundi, ouvre une PR `auto/moonshine-<version>` si une release est
  sortie et y lance la CI. Ne fusionne jamais. Avant la fusion, lire dans la
  PR les changements du paquet (service, udev, polkit, scripts).
- `.github/scripts/test-image.sh` et `boot-test.sh` : les tests de l'image.
- `.github/images/` : images du README absentes de l'image système (logo pour
  fond clair ; pour fond sombre, le README prend `usr/share/bazzora/logo/`).

## Chaîne de publication

Toute image est d'abord publiée sous le tag `candidate`, puis :

1. `test` : tests de fumée dans un conteneur (`test-image.sh`) : bootc,
   ujust, paquets, services, fichiers, schémas GSettings, signature Cosign ;
2. `boot` : `bootc install to-disk` sur un disque virtuel, puis démarrage
   QEMU/KVM jusqu'à l'invite de connexion et à une session graphique GNOME
   stable (unité de test passée par QEMU, rien n'est ajouté à l'image) ;
3. `promote` : sur `main` uniquement, la candidate validée devient `latest`
   (même digest, donc même signature) ;
4. `alerte` : sur `main`, un échec ouvre une issue, refermée au premier build
   réussi.

Ne jamais contourner cet ordre : `latest` ne doit pointer que sur une image
testée et démarrée. Le build est aussi planifié chaque jour à 06:00 UTC
(GitHub le démarre souvent plusieurs heures plus tard) et reprend la dernière
image publiée par Bazzite.

## Vérifier un changement

L'image ne se construit pas en local : la vraie vérification est la CI de la
pull request. Avant de pousser, au minimum :

```sh
SCRIPTS="files/scripts/*.sh $(grep -l '^#!.*bash' files/system/usr/libexec/bazzora/*) .github/scripts/*.sh"
for f in $SCRIPTS; do bash -n "$f"; done      # syntaxe (bash -n ne lit qu'un fichier à la fois)
shellcheck --severity=warning $SCRIPTS        # voir la note ci-dessous
python3 -m py_compile files/system/usr/libexec/bazzora/update
yq . recipes/recipe.yml > /dev/null           # YAML valide
just --justfile files/justfiles/60-bazzora.just --list   # justfile lisible
# Corps des recettes ujust : shellcheck ne lit pas un justfile, just les extrait une à une
J=files/justfiles/60-bazzora.just
for r in $(just --justfile "$J" --summary); do
    just --justfile "$J" --dry-run "$r" 2>&1 | shellcheck --severity=warning --shell=bash --exclude=SC2154,SC2050 -
done
```

shellcheck n'est pas lancé par la CI ; les commandes ci-dessus doivent rester
sans avertissement (version 0.12). Pour les recettes, SC2154 et SC2050 sont
exclus : ce sont des effets de l'extraction (couleurs fournies par `ujust.sh`,
paramètres vides). En particulier, avec `pipefail`, pas de `grep -q` ni
`grep -m` en fin de tube (SC2337) : lui passer l'entrée par `< <(commande)` ou
`<<<"$(commande)"`.

## Règles

- **Fusion** : jamais de fusion ni de push sur `main` sans l'accord explicite
  d'Alexis. Branche de travail, pull request, CI verte, puis demande
  d'accord.
- **Retirer un paquet** : vérifier d'abord sur la base RPM de
  `bazzite-gnome` qu'il existe et qu'aucun paquet conservé n'en dépend
  (`dnf remove` emporterait ce dépendant). Ajouter un commentaire qui dit
  pourquoi. `auto-remove` reste à `false`.
- **Tests** : `test-image.sh` lit les listes `install` et `remove` de la
  recette, rien à faire pour les paquets. Un nouveau fichier de
  configuration, service ou script doit en revanche être ajouté aux
  vérifications de `test-image.sh`.
- Un défaut déjà présent dans Bazzite n'est qu'un avertissement ; seule une
  régression introduite par Bazzora fait échouer la CI (`compare_base`).
  Garder cette logique pour tout nouveau test sensible à l'amont.
- **Identité** : `os-release.sh` ne change que les champs d'affichage. `ID`,
  `ID_LIKE`, `VARIANT_ID` et les URL restent ceux de Bazzite, dont ujust,
  uupd et `image-info.json` dépendent.
- **Chaîne d'approvisionnement** : actions GitHub épinglées par SHA (avec la
  version en commentaire), mises à jour par Dependabot. Tout téléchargement
  au build a une version figée et une empreinte SHA-256 vérifiée.
- **Dependabot** : ses PR échouent toujours en CI, faute d'accès au secret
  `SIGNING_SECRET`. Reprendre le changement dans une PR normale, puis
  fermer la sienne.
- **ISO** : `BIB_IMAGE` est épinglé sur un digest de bootc-image-builder
  (régression rpm el10, osbuild/image-builder#2879). Ne revenir à `latest`
  qu'une fois la régression corrigée.
- **Ne jamais toucher** à `cosign.pub` ni au secret `SIGNING_SECRET`, et ne
  jamais régénérer la clé : les machines installées vérifient l'image avec
  cette clé publique.
- **Changer de version Fedora** : modifier `image-version` dans une PR
  dédiée et la laisser passer toute la CI.
- **Documentation** : tout ajout, retrait ou réglage visible est reporté
  dans le README (sections Ajouts, Réglages, Retraits ou Commandes `ujust`).
- Scripts Bash : `set -uo pipefail` (ou `-euo` / `-oue` au build), messages
  `✅ / ⚠️ / ❌` comme dans `doctor` et `test-image.sh`.

## Conventions

- Tout en français : commentaires, README, messages de commit et de PR.
- Une branche par changement, une pull request vers `main`. Un push sur
  `main` qui ne touche que des `.md` ne lance pas de build.
- Sujet de commit court et descriptif, à la manière de l'historique :
  « Nom affiché « Bazzora » : menu GRUB et À propos ».
