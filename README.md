<div align="center">

<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="files/system/usr/share/bazzora/logo/bazzora-nom.svg">
    <img src=".github/images/bazzora-nom-clair.svg" alt="Bazzora" width="440">
  </picture>
</h1>

**Mon image Bazzite-GNOME personnelle, pour un PC fixe Full AMD (Ryzen 7 9800X3D + Radeon RX 9070 XT).**

[![BlueBuild Build](https://github.com/0xREAVEN/bazzora/actions/workflows/build.yml/badge.svg)](https://github.com/0xREAVEN/bazzora/actions/workflows/build.yml)
![Base](https://img.shields.io/badge/Base-Bazzite--GNOME-purple?logo=linux)
![Licence](https://img.shields.io/badge/Licence-Apache%202.0-blue.svg)
![BlueBuild](https://img.shields.io/badge/Conçu%20avec-BlueBuild-cyan)

</div>

---

Bazzora est une image OCI immuable construite avec [BlueBuild](https://blue-build.org/) au-dessus de
[`bazzite-gnome`](https://bazzite.gg/). C'est un projet personnel : il adapte Bazzite à **ma** machine
et à mes habitudes, sans prétendre être une distribution plus rapide que Bazzite.

Le principe : garder tout ce que Bazzite fait bien, ajouter quelques outils et réglages, et ne retirer
que ce qui tourne, se charge au démarrage ou s'affiche à l'écran sans servir sur cette machine.

Aucun gain de performance n'est revendiqué : les réglages ci-dessous n'ont pas été mesurés.

---

## Hérité de Bazzite (non modifié)

* Noyau gaming de Bazzite (OGC), Mesa RADV/ACO en 32 et 64 bits, Steam, Gamescope.
* `vm.max_map_count = 2147483642`, contrôle de congestion TCP `bbr`, ZRAM compressé en zstd.
* Module `ntsync` chargé au démarrage (Proton-GE active NTSYNC de lui-même), profils d'énergie tuned (`balanced` / `performance`).
* Watchdogs actifs (récupération après un blocage complet) : `ujust configure-watchdog` pour les désactiver.
* Délai de 20 s avant la fenêtre *« L'application ne répond pas »*.
* Upgrade FSR 4 global pour les Radeon RDNA 4 : `ujust global-fsr4`. La commande utilise une DLL tirée du pilote Windows d'AMD,
  à télécharger soi-même.
* Ordonnanceurs sched_ext (`scx-scheds`, `scx-tools`) installés mais inactifs : `ujust toggle-scx` pour les essayer.
* Police Fira Code et symboles Nerd Fonts (paquet `nerd-fonts`, repli fontconfig) : utilisés par le terminal et le prompt Starship.
* Raccourcis `Ctrl+Alt+T` (Ptyxis) et `Ctrl+Maj+Échap` (Mission Center).
* Easy Anti-Cheat Linux v2 (Fortnite) : `ujust check-anticheat` vérifie le PC, `ujust check-anticheat --set-kargs` pose les
  arguments noyau requis (`lockdown=integrity`, IOMMU, kexec désactivé) et `--unset-kargs` les retire. Le lockdown interdit
  l'undervolt du processeur par logiciel et l'hibernation ; il est sans effet sur LACT.

## Ajouts

* **Paquets RPM** : [LACT](https://github.com/ilya-zlobintsev/LACT) (COPR `ilyaz/LACT`) avec le démon `lactd` activé au démarrage,
  Starship (COPR `atim/starship`), GParted, Papirus, gnome-initial-setup. Les deux dépôts COPR ne servent qu'au build :
  ils sont désactivés dans l'image.
* **Curseur Bibata Modern Ice** (version figée, empreinte SHA-256 vérifiée au build), thème sombre `adw-gtk3-dark`, icônes Papirus-Dark.
* **Flatpaks installés au premier démarrage** : applications GNOME de base, Firefox, Mission Center, Flatseal, Warehouse,
  Gear Lever, Extension Manager, Refine, Heroic, Faugus Launcher, ProtonPlus, GOverlay (liste dans [recipe.yml](recipes/recipe.yml)).
* **Bureau GNOME épuré** : seules les extensions AppIndicator (active) et GSConnect sont conservées. Dock réduit à Firefox, Steam,
  Ptyxis et Fichiers, fenêtres centrées à l'ouverture, coin actif désactivé, police Noto Sans.
* **Fond d'écran Bazzora** (5120 × 2160), seul proposé dans Paramètres › Apparence.
* **Bash + Starship** à la place de Fish, avec une initialisation au premier terminal
  ([bazzora-firstrun.sh](files/system/etc/profile.d/bazzora-firstrun.sh)).
* **Configurations de départ** pour Starship, MangoHud et ScopeBuddy ([skel](files/system/etc/skel/.config)), copiées dans `~/.config`
  sans écraser les fichiers existants.
* **Bannière d'accueil du terminal** avec les commandes utiles et une astuce ; `ujust toggle-user-motd` la masque.
* **Raccourci « Mises à jour système »** dans les applications : il lance `ujust bazzora-update`.
* **[Moonshine](https://github.com/hgaiser/moonshine)** (désactivé par défaut, version figée, empreinte SHA-256 vérifiée au build) :
  stream des jeux vers l'application [Moonlight](https://moonlight-stream.org/) (6.0 ou plus récente). Chaque jeu tourne dans son
  propre écran virtuel : les écrans du bureau et leur HDR ne changent pas. `ujust toggle-moonshine enable` l'active, ouvre le
  pare-feu et copie une [configuration de départ](files/system/usr/share/bazzora/moonshine/config.toml) (Steam, Heroic, Faugus).
  Il active aussi le *linger* (`loginctl enable-linger`) : Moonshine démarre avec le PC, sans ouvrir de session, et les autres
  services de l'utilisateur aussi. `disable` conserve ce réglage et indique la commande pour l'annuler.
  Lancer un jeu Steam ferme d'abord le Steam du bureau. Un seul jeu à la fois, qu'un autre appareil appairé peut rejoindre.
  L'application [Nightjar](https://github.com/RamazanKara/nightjar) fonctionne aussi ; un appareil appairé peut alors mettre
  le PC en veille, le redémarrer ou l'éteindre (réglable dans le panneau). Ne pas ouvrir ses ports sur internet (passer par
  un VPN comme Tailscale).
* **Logo Bazzora** (cristal de bazzite et croix de manette, palette Fedora), en SVG :
  [logo seul](files/system/usr/share/bazzora/logo/bazzora.svg), [avec le nom](files/system/usr/share/bazzora/logo/bazzora-nom.svg),
  [avec le nom, pour fond clair](.github/images/bazzora-nom-clair.svg) (README seulement). Il remplace celui de Bazzite :
  - au démarrage (filigrane Plymouth, embarqué dans l'initramfs reconstruit) et sur l'écran de connexion GDM ;
  - dans Paramètres › À propos, les icônes `bazzite-logo` / `distributor-logo` et les images de `/usr/share/pixmaps` ;
  - dans `fastfetch`, qui utilise la configuration Bazzora sauf si `~/.config/fastfetch/config.jsonc` existe.
* **Nom affiché « Bazzora »** (menu GRUB, À propos) : seuls `NAME`, `PRETTY_NAME` et `BOOTLOADER_NAME` d'os-release
  changent ; `ID=bazzite` est conservé pour les outils de Bazzite ([os-release.sh](files/scripts/os-release.sh)).

## Réglages

| Réglage | Valeur | Ce que ça fait | Fichier |
| :--- | :--- | :--- | :--- |
| Cache de shaders Mesa | `MESA_SHADER_CACHE_MAX_SIZE=50G` | Garde les shaders compilés au-delà de la limite Mesa par défaut (1 Go). Peut occuper jusqu'à 50 Go dans `~/.cache`. | [10-amd-gaming.conf](files/system/etc/environment.d/10-amd-gaming.conf) |
| Swap | `vm.swappiness = 100`, `vm.page-cluster = 0` | Utilise davantage le swap ZRAM de Bazzite (60 par défaut dans le noyau) et le relit page par page, sans lecture anticipée. | [99-bazzora-gaming.conf](files/system/etc/sysctl.d/99-bazzora-gaming.conf) |
| Cache de fichiers | `vm.vfs_cache_pressure = 50` | Garde plus longtemps en mémoire les informations sur les fichiers et dossiers (100 par défaut). | [99-bazzora-gaming.conf](files/system/etc/sysctl.d/99-bazzora-gaming.conf) |
| Écritures disque | `dirty_bytes` 256 Mo / 64 Mo, écriture toutes les 15 s | Écrit les données par plus petits lots. Également appliqué en mode « performance » via un profil tuned dédié. | idem + [throughput-performance-bazzora](files/system/usr/lib/tuned/profiles/throughput-performance-bazzora/tuned.conf) |
| Réseau | `net.core.default_qdisc = fq`, `netdev_max_backlog = 4096` | Pacing des paquets (Fedora utilise `fq_codel`), en complément du BBR de Bazzite, qui ne concerne que le TCP. File d'attente de réception plus longue (1000 par défaut). | [99-bazzora-gaming.conf](files/system/etc/sysctl.d/99-bazzora-gaming.conf) |
| THP | `defrag = defer+madvise`, `max_ptes_none = 409` | Change la politique de défragmentation des huge pages (elles restent en mode `madvise`). | [bazzora-thp.conf](files/system/etc/tmpfiles.d/bazzora-thp.conf) |
| Audio | PipeWire `min-quantum = 256` | Plancher anti-craquements : aucune application ne descend sous 256 échantillons (≈ 5,3 ms à 48 kHz). Le quantum par défaut reste 1024 ; ce n'est pas une baisse de latence. | [10-bazzora-gaming.conf](files/system/etc/pipewire/pipewire.conf.d/10-bazzora-gaming.conf) |
| Compression disque | btrfs `compress=zstd:1` | L'installeur la demande dans `/etc/fstab`, mais btrfs l'ignore (la racine est montée d'abord, sans elle). Un service remonte `/var` avec la compression au démarrage ; seuls les nouveaux fichiers sont compressés. | [btrfs-compress](files/system/usr/libexec/bazzora/btrfs-compress) |
| Souris | `accel-profile = 'flat'` | Pas d'accélération du pointeur. | [debloat.sh](files/scripts/debloat.sh) |
| Indexeur de fichiers | préfixes Wine (`system.reg`), `drive_c`, `compatdata`, `steamapps`, `shadercache` exclus | LocalSearch n'analyse plus les exécutables Windows des jeux (boucle d'erreurs et fuite mémoire constatées avec localsearch 3.12). | [debloat.sh](files/scripts/debloat.sh) |

## Retraits

Liste complète et commentée dans [recipe.yml](recipes/recipe.yml) : 88 paquets, environ 885 Mio une fois installés
(relevé dans le build du 21 décembre 2026, Fedora 45).

* **Retirés parce qu'ils tournent ou se chargent au démarrage** : agents de machines virtuelles
  (QEMU, Spice, VMware, VirtualBox, Hyper-V), `intel-lpmd`, modules System76, adaptateur GameCube (`gcadapter_oc`), Looking Glass (`kvmfr`).
* **Retirés parce qu'ils s'affichent** : Lutris, Yelp, Web App Manager, l'interface de cardwire, l'ancien
  bazzite-updater, les presets et la recherche Steam Deck (Yafti), l'extension User Themes, Fish, et Waydroid
  (lanceur et recette `ujust` ; Bazzite livre déjà son service désactivé) avec les scripts qui l'accompagnent.
* **Retirés pour la place disque** : firmwares et bibliothèques Intel/Nvidia (≈ 365 Mo).
* **Bibliothèques orphelines** : celles qui ne servaient qu'à un composant retiré, soit LLVM 22 pour l'OpenCL Intel
  (≈ 260 Mo), les KDE Frameworks de l'ancien bazzite-updater (≈ 75 Mo) et la pile LXC de Waydroid. Les bibliothèques
  et outils génériques restent (rsync, wget2, dnsmasq, D-Bus, Qt, icônes Breeze). Le nettoyage automatique de dnf
  (`auto-remove`) reste désactivé : il emporterait aussi des paquets utilisés sans dépendance déclarée, comme `dbus-broker`.
* **Retirés car inutiles ici** : accessibilité (Orca, braille, synthèse vocale), OpenRazer.
* **Volontairement conservés** : pilotes de volants (Thrustmaster, Logitech, et Fanatec quand Bazzite le fournit), Wi-Fi Broadcom,
  DisplayLink, `ds-inhibit` (manettes PlayStation), cardwire (gestion de l'iGPU du 9800X3D), snapper, bees et
  btrfs-assistant (inactifs tant que `ujust configure-snapshots` / `configure-beesd` ne les activent pas),
  outils Framework, CEC, lecteur d'empreintes. Cockpit est installé mais ses services sont masqués.

L'initramfs est reconstruit pendant le build : sans cela, celui de Bazzite continuerait de charger au démarrage
les modules retirés (adaptateur GameCube, Looking Glass, System76).

Les recettes ujust de Bazzite sans objet ici (Decky, Framework, Nvidia, Intel, CEC, HTPC…) sont masquées
de la liste mais restent appelables par leur nom : voir [ujust-masked.list](files/system/usr/share/bazzora/ujust-masked.list).

---

## Commandes `ujust`

Toutes les commandes ajoutées par Bazzora sont rangées dans la catégorie `[bazzora]` de `ujust` ;
les autres (marquées « Bazzite » ci-dessous) restent dans leurs catégories d'origine.

```bash
ujust bazzora-update            # Mise à jour système, Homebrew, Flatpaks (uupd de Bazzite) : résumé en français, barre pacman
ujust update                    # (Bazzite) La même mise à jour, journal brut en anglais ; automatique chaque nuit (uupd)
ujust bazzora-doctor            # Diagnostic en lecture seule : image, GPU, réglages, services
ujust toggle-amdgpu-overdrive   # Ajoute le bit overdrive (0x4000) au masque amdgpu, comme Bazzite, pour LACT
ujust toggle-proton-hdr         # Proton Wayland + HDR pour tous les jeux, ou état HDR de chaque écran (Proton récent requis)
ujust toggle-scx                # Ordonnanceur sched_ext (bpfland, lavd…) : essai, activation au démarrage, retour au noyau
ujust toggle-moonshine          # Moonshine : stream des jeux vers Moonlight, sans toucher aux écrans du bureau : activation, arrêt, état
ujust check-anticheat           # (Bazzite) Prérequis Easy Anti-Cheat ; --set-kargs pose les arguments noyau
ujust global-fsr4               # (Bazzite) Upgrade FSR 4 global sur RDNA 4 (pilote Windows d'AMD à télécharger)
ujust configure-snapshots       # (Bazzite) Snapshots snapper de /var/home
ujust toggle-flatpak-setup      # Active ou coupe l'installation automatique des Flatpaks au démarrage
ujust clean-bazzora             # Nettoie Flatpaks inutilisés, cache Homebrew et métadonnées rpm-ostree
ujust restore-skel              # Copie les configurations de /etc/skel dans $HOME
ujust setup-gsconnect           # Ouvre ou ferme les ports du pare-feu pour GSConnect
ujust manage-vscode install     # Installe ou retire VS Code via Homebrew
ujust manage-claude-desktop     # Claude Desktop (paquet communautaire non officiel, dépôt DNF), avec QEMU/virtiofsd pour Cowork
ujust manage-ollama             # Ollama (Homebrew, Vulkan sur la carte graphique) et son interface Alpaca (Flatpak)
```

---

## Installation

### ISO
L'ISO est reconstruite à la main, pas à chaque mise à jour de l'image : sa date figure sur la page des Releases. Le système installé
se met ensuite à jour normalement. L'ISO du 4 novembre 2026 vient de l'ancien installateur : ses écrans peuvent différer
de l'étape 3, et la clé Secure Boot (étape 4) s'enrôle après coup avec `ujust enroll-secure-boot-key`.

1. Télécharger depuis les [Releases](https://github.com/0xREAVEN/bazzora/releases) les parties `bazzora-latest.iso.part*`,
   la somme de contrôle `bazzora-latest.iso-CHECKSUM` et sa signature `bazzora-latest.iso-CHECKSUM.sigstore.json`.
2. Reconstituer et vérifier (Linux) :
   ```bash
   cat bazzora-latest.iso.part* > bazzora-latest.iso
   # Authenticité : la somme de contrôle est signée avec la clé du dépôt
   cosign verify-blob --key cosign.pub --bundle bazzora-latest.iso-CHECKSUM.sigstore.json bazzora-latest.iso-CHECKSUM
   # Intégrité : l'ISO correspond à la somme de contrôle signée
   sha256sum -c bazzora-latest.iso-CHECKSUM
   ```
   Sous Windows : `cmd /c copy /b bazzora-latest.iso.part* bazzora-latest.iso`, puis comparer `Get-FileHash bazzora-latest.iso -Algorithm SHA256`
   au fichier `-CHECKSUM` (la vérification de la signature demande `cosign`).
3. Copier l'ISO sur une clé [Ventoy](https://www.ventoy.net/) ou la flasher avec [Fedora Media Writer](https://fedoraproject.org/workstation/download)
   ou [BalenaEtcher](https://etcher.balena.io/), puis démarrer dessus.
   L'installateur (Anaconda, construit par [bootc-image-builder](disk_config/iso.toml)) ne demande que le disque ;
   compte, langue et fuseau horaire se règlent au premier démarrage.
4. **Secure Boot activé** : au premier redémarrage, l'écran bleu MOK Manager demande d'enrôler la clé Universal Blue :
   **Enroll MOK**, **Continue**, mot de passe `universalblue` (clavier QWERTY). À défaut : `ujust enroll-secure-boot-key`.

### Rebase depuis Bazzite ou Silverblue
```bash
rpm-ostree rebase ostree-unverified-registry:ghcr.io/0xreaven/bazzora:latest
systemctl reboot
ujust restore-skel        # « M » : copie les fichiers manquants sans écraser les vôtres
rpm-ostree rebase ostree-image-signed:docker://ghcr.io/0xreaven/bazzora:latest
systemctl reboot
```

---

## Retour arrière et sécurité

* **Version Fedora maîtrisée** : la recette suit `bazzite-gnome:stable-45`, qui reçoit les mises à jour de Bazzite
  sans changer de version majeure. Le passage à Fedora 46 se fait en changeant `image-version` dans une PR testée ;
  la CI et l'ISO lisent cette valeur.
* **Mises à jour découpées** : l'image est reconstruite en couches stables (`build-chunked-oci`), si bien qu'une mise à jour
  ne télécharge que les couches modifiées.
* **Retour arrière** : `rpm-ostree rollback && systemctl reboot`, ou choisir le déploiement précédent dans le menu de démarrage.
* **Version de secours épinglée** : avant chaque mise à jour par uupd (celle de la nuit comme `ujust bazzora-update` ou `ujust update`), le déploiement
  en cours est épinglé ([10-bazzora-pin.conf](files/system/usr/lib/systemd/system/uupd.service.d/10-bazzora-pin.conf)).
  Une seule épingle Bazzora existe à la fois ; les épingles manuelles (`ostree admin pin`) ne sont jamais touchées.
* **Publication testée** : chaque build est publié sous le tag `candidate`, puis vérifié en deux temps :
  - tests de fumée dans un conteneur : conformité `bootc`, chargement de `ujust`, paquets retirés et conservés, services
    (LACT, Cockpit masqué), fichiers de configuration, schémas GSettings, signature Cosign
    ([test-image.sh](.github/scripts/test-image.sh)) ;
  - démarrage réel : installation par `bootc install to-disk` sur un disque virtuel, puis démarrage dans QEMU/KVM
    jusqu'à l'invite de connexion et à une session graphique GNOME stable
    ([boot-test.sh](.github/scripts/boot-test.sh)). Sans GPU AMD : le pilote graphique et les jeux ne sont pas testés.

  L'image ne devient `latest` que si les deux passent ([build.yml](.github/workflows/build.yml)).
* **Image bloquée signalée** : un build de `main` raté ouvre une issue, refermée au premier build réussi.
  `ujust bazzora-doctor` avertit aussi quand l'image du PC a plus de 3 jours, et dit si une plus récente est publiée.
* **Signature** : `cosign verify --key cosign.pub ghcr.io/0xreaven/bazzora` pour l'image ; la somme de contrôle de l'ISO
  est signée avec la même clé (voir Installation).
* **Chaîne de build** : les actions GitHub sont épinglées par empreinte (SHA) et mises à jour par Dependabot ; un workflow
  hebdomadaire ([cleanup.yml](.github/workflows/cleanup.yml)) supprime les anciennes images candidates du registre.
  Un autre ([moonshine.yml](.github/workflows/moonshine.yml)) cherche chaque lundi une nouvelle version de Moonshine et
  ouvre une pull request, testée par la même CI et fusionnée à la main.

---

## Licence et remerciements

Licence **Apache 2.0** (voir [LICENSE](LICENSE)).

Merci à [Bazzite](https://bazzite.gg/) et [Universal Blue](https://universal-blue.org/), sur qui tout repose,
à [BlueBuild](https://blue-build.org/), [Fedora Silverblue](https://fedoraproject.org/silverblue/),
[LACT](https://github.com/ilya-zlobintsev/LACT), [Bibata Cursor](https://github.com/ful1e5/Bibata_Cursor)
et [Papirus](https://github.com/PapirusDevelopmentTeam/papirus-icon-theme).
