# CLAUDE.md

Consignes pour Claude (et tout contributeur) qui travaille dans ce dépôt.

## Le projet

Bazzora est une image OCI immuable, construite avec BlueBuild au-dessus de
`ghcr.io/ublue-os/bazzite-gnome`, pour un PC fixe Full AMD (Ryzen 7 9800X3D +
Radeon). Principe : garder tout ce que Bazzite fait bien, ajouter quelques
outils et réglages, et ne retirer que ce qui tourne, se charge au démarrage
ou s'affiche sans servir sur cette machine.

Aucun gain de performance n'est revendiqué tant qu'il n'est pas mesuré. Ne
pas écrire « plus rapide » ou « optimisé » dans la doc ou les commits sans
mesure à l'appui.

## Organisation

- `recipes/recipe.yml` : la recette BlueBuild. Chaque paquet retiré est
  commenté avec la raison du retrait. `image-version` fixe la version
  Fedora suivie (`stable-<N>`).
- `files/system/` : copié tel quel à la racine de l'image (`/etc`, `/usr`).
- `files/scripts/debloat.sh` : script exécuté au build (extensions GNOME,
  overrides glib, curseur, réglages).
- `files/justfiles/60-bazzora.just` : les commandes `ujust` de Bazzora. La
  dernière ligne de commentaire au-dessus d'une recette sert de description.
- `files/system/usr/libexec/bazzora/` : `doctor` (diagnostic en lecture
  seule) et `pin-deployment` (épingle de secours).
- `files/system/usr/share/bazzora/ujust-masked.list` : recettes ujust de
  Bazzite masquées.
- `.github/workflows/build.yml` : build, tests, démarrage en VM, promotion.
- `.github/scripts/test-image.sh` et `boot-test.sh` : les tests de l'image.

## Chaîne de publication

Toute image est d'abord publiée sous le tag `candidate`, puis :

1. `test` : tests de fumée dans un conteneur (`test-image.sh`) : bootc,
   ujust, paquets, services, fichiers, schémas GSettings, signature Cosign ;
2. `boot` : `bootc install to-disk` sur un disque virtuel, puis démarrage
   QEMU/KVM jusqu'à l'invite de connexion ;
3. `promote` : sur `main` uniquement, la candidate validée devient `latest`
   (même digest, donc même signature).

Ne jamais contourner cet ordre : `latest` ne doit pointer que sur une image
testée et démarrée.

## Vérifier un changement

L'image ne se construit pas en local : la vraie vérification est la CI de la
pull request. Avant de pousser, au minimum :

```sh
SCRIPTS="files/scripts/debloat.sh files/system/usr/libexec/bazzora/* .github/scripts/*.sh"
for f in $SCRIPTS; do bash -n "$f"; done      # syntaxe (bash -n ne lit qu'un fichier à la fois)
shellcheck --severity=warning $SCRIPTS        # aucun avertissement aujourd'hui : garder ce niveau
yq . recipes/recipe.yml > /dev/null           # YAML valide
just --justfile files/justfiles/60-bazzora.just --list   # justfile lisible
```

## Règles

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
- **Chaîne d'approvisionnement** : actions GitHub épinglées par SHA (avec la
  version en commentaire), mises à jour par Dependabot. Tout téléchargement
  au build a une version figée et une empreinte SHA-256 vérifiée.
- **Ne jamais toucher** à `cosign.pub` ni au secret `SIGNING_SECRET`.
- **Changer de version Fedora** : modifier `image-version` dans une PR
  dédiée et la laisser passer toute la CI.
- **Documentation** : tout ajout, retrait ou réglage visible est reporté
  dans le README (sections Ajouts, Réglages, Retraits ou Commandes `ujust`).
- Scripts Bash : `set -uo pipefail` (ou `-oue` au build), messages
  `✅ / ⚠️ / ❌` comme dans `doctor` et `test-image.sh`.

## Conventions

- Tout en français : commentaires, README, messages de commit et de PR.
- Une branche par changement, une pull request vers `main`. Un push sur
  `main` qui ne touche que des `.md` ne lance pas de build.
- Sujet de commit court et descriptif, à la manière de l'historique :
  « Initramfs reconstruit : les modules retirés ne se chargent plus ».
