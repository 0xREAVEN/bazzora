*Une mise à jour pose problème ?* Bazzora épingle la version en cours avant chaque mise à jour : choisissez-la au menu de démarrage, puis `rpm-ostree rollback`
*Envie d'undervolter ou de régler les ventilateurs de la Radeon ?* Activez l'overdrive avec `ujust toggle-amdgpu-overdrive`, puis ouvrez **LACT**
*Jeu compatible FSR 3.1 ?* `ujust global-fsr4` force l'upscaling FSR 4 sur les Radeon RDNA 4 sous Proton
*Fortnite ou un jeu protégé par Easy Anti-Cheat ?* `ujust check-anticheat` vérifie le PC, `ujust check-anticheat --set-kargs` pose les arguments noyau requis
*Écran HDR ?* `ujust toggle-proton-hdr` active Proton Wayland et le HDR natif sous GNOME
*Processeur chargé pendant les jeux ?* `ujust toggle-scx` essaie ou active un ordonnanceur sched_ext (bpfland, lavd)
*Un doute après une mise à jour ?* `ujust bazzora-doctor` vérifie les réglages gaming (NTSYNC, BBR, LACT, cache de shaders, profil d'énergie…)
Le cache de shaders Mesa est porté à **50 Go** (1 Go par défaut) : les shaders déjà compilés y restent, même après de nombreuses heures de jeu
*Besoin d'un logiciel absent de Flathub ?* Installez-le dans un conteneur Distrobox plutôt qu'avec rpm-ostree~[En savoir plus](https://docs.bazzite.gg/Installing_and_Managing_Software/Distrobox/)
*Relier votre téléphone ?* `ujust setup-gsconnect` ouvre les ports du pare-feu pour GSConnect
