# ==================================================
# 🚀 SYSTEM & UPDATES
# ==================================================

# La mise à jour elle-même est celle de Bazzite (uupd : système, Homebrew, Flatpak), automatique chaque nuit.
# Bazzora épingle le déploiement en cours avant chaque passage d'uupd (voir uupd.service.d).
# « bazzora-update » ne fait que l'afficher autrement que « ujust update » : résumé en français, barre pacman.

# Tout mettre à jour maintenant (système, Homebrew, Flatpak) avec un résumé en français et une barre de progression
[group("bazzora")]
bazzora-update:
    /usr/libexec/bazzora/update

# Diagnostic en lecture seule : image, GPU AMD, réglages gaming, noyau et services
[group("bazzora")]
bazzora-doctor:
    /usr/libexec/bazzora/doctor

# Ouverture et fermeture des ports pour GSConnect
[group("bazzora")]
setup-gsconnect:
    #!/usr/bin/bash
    set -euo pipefail
    echo -e "\033[1mConfiguration de GSConnect (Liaison Smartphone)\033[0m"
    read -p "Voulez-vous (O)uvrir ou (F)ermer les ports du pare-feu ? " choice
    case "$choice" in
        O|o)
            echo "🔓 Ouverture des ports pour GSConnect..."
            sudo firewall-cmd --permanent --add-service=kdeconnect
            sudo firewall-cmd --reload
            echo -e "✅ \033[32mPorts ouverts ! Ton PC est maintenant visible par ton téléphone.\033[0m"
            ;;
        F|f)
            echo "🔒 Fermeture des ports pour GSConnect..."
            sudo firewall-cmd --permanent --remove-service=kdeconnect
            sudo firewall-cmd --reload
            echo -e "❌ \033[31mPorts fermés. Ton PC est de nouveau invisible.\033[0m"
            ;;
        *) echo "Action annulée." ;;
    esac

# Restaure les configurations du système (/etc/skel), Bash et le terminal Ptyxis
[group("bazzora")]
restore-skel:
    #!/usr/bin/bash
    set -euo pipefail
    echo -e "\033[1mInitialisation des configurations Bazzora (/etc/skel)\033[0m"
    echo "Cette commande déploie les configurations Starship, MangoHud et ScopeBuddy, et configure Ptyxis."
    echo ""
    read -p "Voulez-vous (M)anquants (copier sans écraser), (E)craser tout, ou (A)nnuler ? " choice
    case "$choice" in
        M|m)
            echo "📁 Copie uniquement des fichiers manquants..."
            cp -R --update=none /etc/skel/. "$HOME/"
            echo -e "✅ \033[32mFichiers manquants restaurés !\033[0m"
            ;;
        E|e)
            echo "⚠️ Copie et écrasement des fichiers existants..."
            cp -R /etc/skel/. "$HOME/"
            echo -e "✅ \033[32mDossier personnel réinitialisé avec les paramètres Bazzora !\033[0m"
            ;;
        *)
            echo "Action annulée."
            exit 0
            ;;
    esac

    # Bash comme shell de connexion (Fish n'est plus fourni par l'image)
    LOGIN_SHELL=$(getent passwd "$USER" | cut -d: -f7)
    if [ "$LOGIN_SHELL" != "/bin/bash" ] && [ "$LOGIN_SHELL" != "/usr/bin/bash" ]; then
        echo "🐚 Définition de Bash comme shell par défaut..."
        # chsh absent de Bazzite (util-linux-user non fourni) : usermod depuis shadow-utils
        sudo usermod --shell /bin/bash "$USER" || true
    fi
    if command -v gsettings >/dev/null 2>&1; then
        PROFILE_ID=$(gsettings get org.gnome.Ptyxis default-profile-uuid 2>/dev/null | tr -d "'" || true)
        if [ -n "$PROFILE_ID" ]; then
            echo "💻 Ptyxis : utilisation du shell de connexion (Bash)..."
            gsettings set "org.gnome.Ptyxis.Profile:/org/gnome/Ptyxis/Profiles/${PROFILE_ID}/" use-custom-command false 2>/dev/null || true
        fi
    fi
    echo -e "🎉 \033[32mBash et Starship sont configurés ! Fermez et rouvrez votre terminal pour appliquer.\033[0m"

# Activer ou désactiver l'installation automatique des Flatpaks au démarrage (pour éviter le spam de notifications). Options: status | enable | disable
[group("bazzora")]
toggle-flatpak-setup ACTION="":
    #!/usr/bin/bash
    set -eo pipefail
    source /usr/lib/ujust/ujust.sh

    # Timers installés par le module BlueBuild default-flatpaks (v2)
    SERVICE="system-flatpak-setup.timer"
    USER_SERVICE="user-flatpak-setup.timer"

    if systemctl is-enabled --quiet "$SERVICE" 2>/dev/null; then
        STATUS="Enabled"
    else
        STATUS="Disabled"
    fi

    OPTION="{{ ACTION }}"

    if [ "$OPTION" == "help" ]; then
        echo "Utilisation : ujust toggle-flatpak-setup <option>"
        echo "  <option>: Spécifiez l'action pour passer le menu interactif"
        echo "  Utilisez 'enable' pour activer l'installation automatique au démarrage"
        echo "  Utilisez 'disable' pour désactiver l'installation automatique au démarrage"
        exit 0
    elif [ "$OPTION" == "status" ]; then
        echo "$STATUS"
        exit 0
    elif [ -z "$OPTION" ]; then
        echo "${bold}Configuration de l'installation automatique des Flatpaks${normal}"
        echo "Ce service vérifie et installe les Flatpaks manquants au démarrage."
        echo "S'il vous envoie une notification à chaque fois, vous pouvez le désactiver"
        echo "une fois l'installation initiale (ou le rebase) terminée."
        echo ""

        if [ "$STATUS" == "Enabled" ]; then
            echo -e "État actuel : ${green}${bold}Activé${normal}"
        else
            echo -e "État actuel : ${yellow}${bold}Désactivé${normal}"
        fi
        echo ""

        # Menu quitté par Échap : ugum sort en erreur, la recette continue jusqu'à « Aucune modification »
        OPTION=$(ugum choose "Désactiver le service (Recommandé)" "Activer le service" "Quitter sans rien modifier") || true
    fi

    case "${OPTION}" in
        "Désactiver le service (Recommandé)"|"disable")
            echo "Désactivation de l'installation automatique des Flatpaks..."
            sudo systemctl disable --now "$SERVICE"
            sudo systemctl disable --global "$USER_SERVICE"
            systemctl --user disable --now "$USER_SERVICE" 2>/dev/null || true
            echo -e "${yellow}${bold}Désactivé !${normal} L'installation automatique est désactivée au démarrage."
            ;;
        "Activer le service"|"enable")
            echo "Activation de l'installation automatique des Flatpaks..."
            sudo systemctl enable --now "$SERVICE"
            sudo systemctl enable --global "$USER_SERVICE"
            echo -e "${green}${bold}Activé !${normal} Le service se lancera au prochain démarrage."
            ;;
        *)
            echo "Aucune modification apportée."
            ;;
    esac

# Nettoie les résidus Flatpak, Homebrew et le cache rpm-ostree
[group("bazzora")]
clean-bazzora:
    #!/usr/bin/bash
    set -euo pipefail
    echo "🧹 Suppression des runtimes Flatpak inutilisés..."
    flatpak uninstall --unused -y
    if command -v brew >/dev/null 2>&1; then
        echo "🍺 Nettoyage du cache Homebrew..."
        brew cleanup --prune=all
    fi
    echo "📦 Nettoyage des métadonnées rpm-ostree..."
    sudo rpm-ostree cleanup -bm
    echo -e "✅ \033[32mSystème Bazzora nettoyé avec succès !\033[0m"

# ==================================================
# 🎮 GAMING & HDR
# ==================================================

# FSR 4 global (RDNA 4) : fourni par Bazzite, « ujust global-fsr4 » (alias toggle-global-fsr4).

# Active/Désactive le HDR et Wayland natif sous Proton (sans Gamescope) ou affiche l'état HDR des écrans
[group("bazzora")]
toggle-proton-hdr:
    #!/usr/bin/bash
    set -euo pipefail
    FILE="$HOME/.config/environment.d/99-proton-wayland-hdr.conf"
    echo -e "\033[1mProton Wayland & HDR Natif (GNOME / Mutter)\033[0m"
    echo "Active le pilote Wayland natif de Proton et le pass-through HDR direct vers Mutter."
    echo "Astuce : Réglez la luminosité SDR du bureau via le curseur du menu rapide GNOME (40-60%)."
    echo ""
    read -p "Voulez-vous (A)ctiver globalement, (D)ésactiver, ou (I)nspecter l'état HDR des écrans ? " choice
    case "$choice" in
        A|a)
            mkdir -p "$HOME/.config/environment.d"
            printf "PROTON_ENABLE_WAYLAND=1\nPROTON_ENABLE_HDR=1\n" > "$FILE"
            echo -e "✅ \033[32mActivé\033[0m : PROTON_ENABLE_WAYLAND=1 & PROTON_ENABLE_HDR=1"
            echo "Reconnectez votre session GNOME (ou utilisez ces variables par jeu dans Steam)."
            echo "Utilisez un Proton récent (dernier GE-Proton via ProtonPlus) : avec GE-Proton10-34, la fenêtre du jeu restait invisible."
            ;;
        D|d)
            rm -f "$FILE"
            echo -e "❌ \033[31mDésactivé\033[0m : Configuration globale Proton Wayland/HDR retirée."
            ;;
        I|i)
            echo -e "\n🔍 \033[1mMode couleur de chaque écran (GNOME)\033[0m"
            echo "bt2100 = HDR actif ; default = SDR. « supported-color-modes » liste ce que l'écran accepte."
            if command -v gdctl >/dev/null 2>&1; then
                gdctl show --verbose | grep -E "Monitor |color-mode|supported-color-modes" \
                    || echo "Aucune information de mode couleur renvoyée par gdctl."
            else
                echo "gdctl indisponible : voir Paramètres › Écrans."
            fi
            echo ""
            echo "Variables Proton de la session :"
            systemctl --user show-environment | grep -E "^PROTON_ENABLE_(WAYLAND|HDR)=" || echo "  (aucune : HDR Proton global désactivé)"
            ;;
        *) echo "Action annulée." ;;
    esac

# Débloque ou verrouille l'overdrive AMD GPU (ppfeaturemask) pour LACT / CoreCtrl
[group("bazzora")]
toggle-amdgpu-overdrive:
    #!/usr/bin/bash
    set -eo pipefail
    source /usr/lib/ujust/ujust.sh
    # Même méthode que bazzite-hardware-setup : seul le bit overdrive (0x4000) est ajouté
    # au masque du pilote, les autres fonctions PowerPlay gardent leur état par défaut.
    PARAM=/sys/module/amdgpu/parameters/ppfeaturemask
    if [ ! -r "$PARAM" ]; then
        echo "Pilote amdgpu non chargé : aucune carte AMD à configurer."
        exit 1
    fi
    MASQUE=$(( $(cat "$PARAM") ))
    KARG=$(rpm-ostree kargs | grep -oE 'amdgpu\.ppfeaturemask=[^ ]+' | head -n1 || true)
    if (( MASQUE & 0x4000 )); then
        STATUS="${green}${bold}Activé${normal}"
    else
        STATUS="${yellow}${bold}Désactivé${normal}"
    fi
    echo -e "État actuel de l'overdrive AMD GPU : $STATUS (masque $(printf '0x%x' "$MASQUE"))"
    echo "Nécessaire pour permettre à LACT ou CoreCtrl de modifier les fréquences,"
    echo "les tensions (undervolt) et les courbes de ventilation personnalisées."
    if [ "$KARG" = "amdgpu.ppfeaturemask=0xffffffff" ]; then
        echo -e "${yellow}${bold}Ancienne valeur Bazzora${normal} (0xffffffff : tous les bits PowerPlay)."
        echo "Pour n'activer que l'overdrive : Désactiver, redémarrer, puis Activer."
    fi
    echo ""
    # Menu quitté par Échap : ugum sort en erreur, la recette continue jusqu'à « Aucune modification »
    ACTION=$(ugum choose "Activer l'overdrive" "Désactiver l'overdrive" "Annuler") || true
    case "$ACTION" in
        "Activer l'overdrive")
            if [ -n "$KARG" ]; then
                ANCIEN=${KARG#*=}
                if (( ANCIEN & 0x4000 )); then
                    echo "Overdrive déjà présent dans les arguments du noyau ($KARG)."
                    exit 0
                fi
                NOUVEAU=$(printf '0x%x' $(( ANCIEN | 0x4000 )))
                sudo rpm-ostree kargs --delete="$KARG" --append="amdgpu.ppfeaturemask=$NOUVEAU"
            else
                NOUVEAU=$(printf '0x%x' $(( MASQUE | 0x4000 )))
                sudo rpm-ostree kargs --append-if-missing="amdgpu.ppfeaturemask=$NOUVEAU"
            fi
            echo -e "${green}${bold}Activé !${normal} amdgpu.ppfeaturemask=$NOUVEAU — redémarrez pour appliquer."
            ;;
        "Désactiver l'overdrive")
            if [ -z "$KARG" ]; then
                echo "Aucun argument amdgpu.ppfeaturemask : rien à retirer."
                exit 0
            fi
            sudo rpm-ostree kargs --delete-if-present="$KARG"
            echo -e "${yellow}${bold}Désactivé !${normal} $KARG retiré — redémarrez pour appliquer."
            ;;
        *) echo "Aucune modification apportée." ;;
    esac

# Ordonnanceur de processus sched_ext (bpfland, lavd…) : essayer, garder au démarrage ou désactiver. Options : enable | try | disable | status | help, puis l'ordonnanceur et le mode (ex. « ujust toggle-scx enable bpfland gaming »)
[group("bazzora")]
toggle-scx ACTION="" SCHED="" MODE="":
    #!/usr/bin/bash
    set -eo pipefail
    source /usr/lib/ujust/ujust.sh
    if [[ $(id -u) -eq 0 ]]; then
        echo "Ne lancez pas cette commande en root."
        exit 1
    fi
    if ! command -v scxctl >/dev/null 2>&1; then
        echo "scxctl introuvable : cette image ne fournit pas les outils sched_ext (scx-tools)."
        exit 1
    fi

    # Bazzite installe les ordonnanceurs (scx-scheds) et scx_loader (scx-tools), mais laisse
    # scx_loader désactivé et ne nomme aucun ordonnanceur par défaut. Au démarrage, scx_loader
    # ne lance que celui de « default_sched » : il le lit dans /etc/scx_loader/config.toml,
    # avant /etc/scx_loader.toml et /usr/share/scx_loader/. Ensuite, les profils tuned de
    # Bazzite changent le mode quand scx_loader est activé : performance → gaming,
    # équilibré → auto, économie d'énergie → powersave (le profil performance de Bazzora hérite
    # de celui de Bazzite). scx_loader démarre aussi à la demande par D-Bus : l'état ne
    # l'interroge que s'il tourne déjà, pour ne pas relancer l'ordonnanceur par défaut.
    CONFIG=/etc/scx_loader/config.toml
    MARQUE="# Écrit par « ujust toggle-scx » (Bazzora)"
    MODES=(gaming auto lowlatency powersave server)

    loader_actif() { systemctl is-active --quiet scx_loader.service; }
    loader_active_au_demarrage() { [[ $(systemctl is-enabled scx_loader.service 2>/dev/null) == enabled ]]; }
    config_bazzora() { [[ -f "$CONFIG" ]] && grep -qF "$MARQUE" <<<"$(head -n 1 "$CONFIG")"; }
    # Ordonnanceur courant en minuscules (vide si aucun) : « running Bpfland in Gaming mode »
    sched_courant() {
        loader_actif || return 0
        scxctl get 2>/dev/null | sed -n 's/^running \([A-Za-z0-9]*\).*/\1/p' | tr '[:upper:]' '[:lower:]'
    }
    # Ordonnanceurs que scx_loader sait lancer : supported schedulers: ["bpfland", "lavd", ...]
    liste_scheds() {
        scxctl list | sed -n 's/^supported schedulers: //p' | tr -d '[]",'
    }
    # Mode TOML de scx_loader à partir du nom accepté par scxctl
    mode_toml() {
        case "$1" in
            gaming) echo Gaming ;; auto) echo Auto ;; lowlatency) echo LowLatency ;;
            powersave) echo PowerSave ;; server) echo Server ;;
        esac
    }

    afficher_etat() {
        local courant
        courant=$(sched_courant)
        if [[ -n "$courant" ]]; then
            echo -e "En cours      : ${green}${bold}$(scxctl get | sed 's/^running //')${normal}"
        else
            echo -e "En cours      : ${yellow}${bold}aucun${normal} (ordonnanceur du noyau, EEVDF)"
        fi
        if loader_active_au_demarrage; then
            # Le fichier peut manquer (scx_loader activé hors de cette recette) : sed échouerait
            local defaut="" mode=""
            if [[ -f "$CONFIG" ]]; then
                defaut=$(sed -n 's/^default_sched *= *"scx_\(.*\)"/\1/p' "$CONFIG")
                mode=$(sed -n 's/^default_mode *= *"\(.*\)"/\1/p' "$CONFIG")
            fi
            if [[ -n "$defaut" ]]; then
                echo -e "Au démarrage  : ${green}${bold}$defaut${normal}, mode ${mode:-Auto} ($CONFIG)"
            else
                echo -e "Au démarrage  : ${yellow}${bold}scx_loader activé, mais aucun ordonnanceur par défaut${normal}"
            fi
        else
            echo "Au démarrage  : désactivé"
        fi
        echo "Profil tuned  : $(tuned-adm active 2>/dev/null | sed 's/.*: //' || echo inconnu)"
    }

    choisir_sched() {
        if [[ -n "$SCHED" ]]; then
            SCHED=${SCHED#scx_}
        else
            local dispo=() s
            read -r -a dispo <<< "$(liste_scheds)"
            # bpfland d'abord : polyvalent, réglé pour le jeu en mode gaming
            local choix=()
            for s in bpfland lavd cosmos; do
                [[ " ${dispo[*]} " == *" $s "* ]] && choix+=("$s")
            done
            for s in "${dispo[@]}"; do
                [[ " ${choix[*]} " == *" $s "* ]] || choix+=("$s")
            done
            echo "bpfland : polyvalent, privilégie les tâches interactives (recommandé)."
            echo "lavd    : pensé pour le jeu (Steam Deck), vise une latence faible et régulière."
            echo "cosmos  : léger, ordonnanceur par défaut de scx_loader."
            SCHED=$(ugum choose "${choix[@]}")
        fi
        if ! grep -qx "$SCHED" <<<"$(liste_scheds | tr ' ' '\n')"; then
            echo "Ordonnanceur inconnu : « $SCHED ». Disponibles : $(liste_scheds)"
            exit 1
        fi
    }

    choisir_mode() {
        if [[ -z "$MODE" ]]; then
            echo "Le mode change seul avec le profil d'énergie (performance → gaming, équilibré → auto)."
            MODE=$(ugum choose "${MODES[@]}")
        fi
        if [[ -z $(mode_toml "$MODE") ]]; then
            echo "Mode inconnu : « $MODE ». Modes : ${MODES[*]}"
            exit 1
        fi
    }

    lancer() {
        if [[ -n $(sched_courant) ]]; then
            sudo scxctl switch -s "$SCHED" -m "$MODE"
        else
            sudo scxctl start -s "$SCHED" -m "$MODE"
        fi
    }

    essayer() {
        sudo systemctl start scx_loader.service
        choisir_sched
        choisir_mode
        lancer
        echo -e "✅ ${green}${bold}$SCHED actif${normal} jusqu'au prochain redémarrage."
        echo "Pour le garder : « ujust toggle-scx enable $SCHED $MODE »."
    }

    activer() {
        sudo systemctl start scx_loader.service
        choisir_sched
        choisir_mode
        if [[ -f "$CONFIG" ]] && ! config_bazzora; then
            sudo cp -a "$CONFIG" "$CONFIG.bak"
            echo "Ancienne configuration sauvegardée : $CONFIG.bak"
        fi
        sudo mkdir -p "$(dirname "$CONFIG")"
        printf '%s\n# Ordonnanceur lancé par scx_loader au démarrage. Modifier avec « ujust toggle-scx ».\ndefault_sched = "scx_%s"\ndefault_mode = "%s"\n' \
            "$MARQUE" "$SCHED" "$(mode_toml "$MODE")" \
            | sudo tee "$CONFIG" >/dev/null
        sudo systemctl enable scx_loader.service
        lancer
        echo -e "✅ ${green}${bold}$SCHED activé${normal}, maintenant et à chaque démarrage."
        echo "Le mode suit ensuite le profil d'énergie (performance → gaming)."
    }

    desactiver() {
        if [[ -n $(sched_courant) ]]; then
            sudo scxctl stop
        fi
        if config_bazzora; then
            sudo rm -f "$CONFIG"
            if [[ -f "$CONFIG.bak" ]]; then
                sudo mv "$CONFIG.bak" "$CONFIG"
                echo "Configuration précédente restaurée : $CONFIG"
            fi
        fi
        sudo systemctl disable --now scx_loader.service
        echo -e "${yellow}${bold}Désactivé.${normal} Retour à l'ordonnanceur du noyau (EEVDF), au démarrage aussi."
    }

    OPTION="{{ ACTION }}"
    SCHED="{{ SCHED }}"
    MODE="{{ MODE }}"
    if [[ -z "$OPTION" ]]; then
        echo "${bold}sched_ext : ordonnanceur de processus alternatif${normal}"
        echo "Remplace l'ordonnanceur du noyau sans redémarrer. Utile en jeu quand le processeur est chargé"
        echo "(compilation, stream, shaders) ; sinon, la différence est souvent faible."
        echo ""
        afficher_etat
        echo ""
        OPTION=$(ugum choose \
            "Essayer jusqu'au redémarrage" \
            "Activer (au démarrage aussi)" \
            "Désactiver" \
            "Quitter sans rien modifier")
    fi
    case "$OPTION" in
        "Essayer jusqu'au redémarrage"|try) essayer ;;
        "Activer (au démarrage aussi)"|enable) activer ;;
        "Désactiver"|disable) desactiver ;;
        status) afficher_etat ;;
        help)
            echo "Utilisation : ujust toggle-scx <option> [ordonnanceur] [mode]"
            echo "  try      lance un ordonnanceur jusqu'au prochain redémarrage"
            echo "  enable   le lance maintenant et à chaque démarrage (scx_loader activé)"
            echo "  disable  revient à l'ordonnanceur du noyau et désactive scx_loader"
            echo "  status   ordonnanceur en cours, celui du démarrage et profil d'énergie"
            echo "  ordonnanceurs : $(loader_actif && liste_scheds || echo 'bpfland, lavd, cosmos…')"
            echo "  modes : ${MODES[*]}"
            echo "Exemple : ujust toggle-scx enable bpfland gaming"
            ;;
        *) echo "Aucune modification apportée." ;;
    esac

# Moonshine : stream des jeux vers Moonlight, dans un écran virtuel séparé du bureau. Options : enable | disable | status | help
[group("bazzora")]
toggle-moonshine ACTION="":
    #!/usr/bin/bash
    set -eo pipefail
    source /usr/lib/ujust/ujust.sh
    if [[ $(id -u) -eq 0 ]]; then
        echo "Ne lancez pas cette commande en root."
        exit 1
    fi
    # Moonshine (RPM) est dans l'image, service désactivé. Le service système tourne sous le compte
    # de l'utilisateur ; sa configuration est copiée une seule fois, puis se règle dans son panneau.
    SERVICE="moonshine@$USER.service"
    CONFIG="$HOME/.config/moonshine/config.toml"
    MODELE=/usr/share/bazzora/moonshine/config.toml
    PANNEAU=http://localhost:47990
    LINGER="/var/lib/systemd/linger/$USER"

    afficher_etat() {
        if systemctl is-enabled --quiet "$SERVICE" 2>/dev/null; then
            echo -e "Moonshine : ${green}${bold}activé${normal} ($(systemctl is-active "$SERVICE" || true))"
        else
            echo -e "Moonshine : ${yellow}${bold}désactivé${normal}"
        fi
        if firewall-cmd --quiet --query-service=moonshine 2>/dev/null; then
            echo "Pare-feu  : service moonshine ouvert"
        else
            echo "Pare-feu  : service moonshine non ouvert"
        fi
        if [[ -e "$LINGER" ]]; then
            echo "Linger    : activé (démarrage avec le PC, sans ouvrir de session)"
        else
            echo "Linger    : non activé (démarrage à l'ouverture de session)"
        fi
        echo "Panneau   : $PANNEAU (depuis ce PC seulement)"
        echo "Journal   : journalctl -u $SERVICE"
    }

    activer() {
        # Sunshine (Bazzite : « ujust setup-sunshine », Flatpak ou Homebrew) utilise les mêmes ports,
        # panneau compris : refuser s'il tourne (« sunshine » ou « sunshine-<version> ») ou s'il
        # démarre avec la session.
        local unite
        for unite in app-dev.lizardbyte.app.Sunshine homebrew.sunshine homebrew.sunshine-beta; do
            if pgrep '^sunshine' >/dev/null || systemctl --user is-enabled --quiet "$unite" 2>/dev/null; then
                echo "❌ Sunshine est actif et utilise les mêmes ports : « ujust setup-sunshine disable » d'abord."
                exit 1
            fi
        done
        if [[ ! -e "$CONFIG" ]]; then
            install -Dm600 "$MODELE" "$CONFIG"
            echo "Configuration de départ copiée : $CONFIG"
        fi
        # Le groupe « moonshine » du paquet n'existe pas forcément dans le /etc du PC (conservé d'une
        # image à l'autre). Il faut le créer, puis réappliquer les règles udev qui s'en servent.
        sudo systemd-sysusers /usr/lib/sysusers.d/moonshine.conf
        sudo modprobe -a uinput uhid cuse
        sudo udevadm control --reload
        sudo udevadm trigger --subsystem-match=misc
        sudo firewall-cmd --quiet --permanent --add-service=moonshine
        sudo firewall-cmd --quiet --reload
        # Linger : systemd lance les services de l'utilisateur dès le démarrage du PC et crée son
        # /run/user/<uid>, sans lequel Moonshine ne démarre pas tant que GDM attend le mot de passe.
        sudo loginctl enable-linger "$USER"
        sudo systemctl enable "$SERVICE"
        sudo systemctl restart "$SERVICE"
        echo -e "✅ ${green}${bold}Activé${normal}, maintenant et à chaque démarrage, sans ouvrir de session."
        echo "1. Installez Moonlight (6.0 ou plus récent) sur l'appareil qui reçoit et choisissez ce PC."
        echo "2. Moonlight affiche un code PIN : saisissez-le dans $PANNEAU, page Clients."
        echo "Lancer Steam ou un jeu Steam depuis Moonlight ferme d'abord le Steam ouvert sur le bureau."
    }

    desactiver() {
        sudo systemctl disable --now "$SERVICE"
        sudo firewall-cmd --quiet --permanent --remove-service=moonshine
        sudo firewall-cmd --quiet --reload
        echo -e "${yellow}${bold}Désactivé.${normal} Configuration et appareils appairés conservés (~/.config/moonshine)."
        # Le linger profite à tous les services de l'utilisateur : ne pas le retirer d'office.
        if [[ -e "$LINGER" ]]; then
            echo "Vos autres services utilisateur démarrent toujours sans session (linger conservé)."
            echo "Pour l'annuler aussi : sudo loginctl disable-linger $USER"
        fi
    }

    OPTION="{{ ACTION }}"
    if [[ -z "$OPTION" ]]; then
        echo "${bold}Moonshine : stream des jeux vers Moonlight${normal}"
        afficher_etat
        echo ""
        OPTION=$(ugum choose "Activer" "Désactiver" "Quitter sans rien modifier")
    fi
    case "$OPTION" in
        "Activer"|enable) activer ;;
        "Désactiver"|disable) desactiver ;;
        status) afficher_etat ;;
        help)
            echo "Utilisation : ujust toggle-moonshine <option>"
            echo "  enable   lance Moonshine maintenant et à chaque démarrage, sans ouvrir de session, ouvre le pare-feu"
            echo "  disable  l'arrête et referme le pare-feu (le linger est conservé)"
            echo "  status   service, pare-feu, linger et adresse du panneau"
            ;;
        *) echo "Aucune modification apportée." ;;
    esac

# ==================================================
# 🤖 APPLICATIONS
# ==================================================

# Claude Desktop (paquet communautaire, non officiel) depuis le dépôt DNF de aaddrick/claude-desktop-debian. Options : install | uninstall | status
[group("bazzora")]
manage-claude-desktop ACTION="":
    #!/usr/bin/bash
    set -eo pipefail
    source /usr/lib/ujust/ujust.sh
    if [[ $(id -u) -eq 0 ]]; then
        echo "Ne lancez pas cette commande en root."
        exit 1
    fi

    # Anthropic ne publie Claude Desktop pour Linux qu'en .deb (Debian/Ubuntu). Le projet
    # communautaire aaddrick/claude-desktop-debian reconditionne ce .deb officiel en .rpm et
    # le publie dans un dépôt DNF signé. Le paquet est superposé à l'image (rpm-ostree) :
    # il se met ensuite à jour avec le système (ujust update et mises à jour automatiques de Bazzite).
    PAQUET=claude-desktop-unofficial
    DEPOT=/etc/yum.repos.d/claude-desktop-unofficial.repo
    CLE=/etc/pki/rpm-gpg/RPM-GPG-KEY-claude-desktop-unofficial
    URL=https://pkg.claude-desktop-debian.dev
    # Cowork exécute ses tâches dans une VM QEMU/KVM, lancée directement (sans libvirt) :
    # Bazzite fournit déjà le firmware OVMF (edk2-ovmf) ; QEMU et virtiofsd ne sont présents
    # que dans Bazzite-DX, ils sont donc installés avec l'appli.
    COWORK=(qemu-system-x86-core virtiofsd)

    # Paquet demandé dans le déploiement par défaut (celui du prochain démarrage)
    superpose() {
        rpm-ostree status --json \
            | jq -e --arg p "$1" '.deployments[0]["requested-packages"] // [] | index($p)' >/dev/null
    }

    verifier_kvm() {
        echo "${bold}Prérequis de Cowork (VM QEMU/KVM)${normal}"
        if grep -qw svm /proc/cpuinfo; then
            echo "  ✅ virtualisation AMD-V (SVM) exposée par le processeur"
        else
            echo "  ❌ SVM absent : activez « SVM Mode » dans le BIOS/UEFI"
        fi
        if [[ -c /dev/kvm && -r /dev/kvm && -w /dev/kvm ]]; then
            echo "  ✅ /dev/kvm accessible à $USER"
        elif [[ -c /dev/kvm ]]; then
            echo "  ❌ /dev/kvm présent mais pas accessible à $USER ($(stat -c '%a %G' /dev/kvm))"
        else
            echo "  ❌ /dev/kvm absent (module kvm_amd non chargé ?)"
        fi
        if [[ -c /dev/vhost-vsock ]] || modinfo vhost_vsock >/dev/null 2>&1; then
            echo "  ✅ vhost-vsock disponible"
        else
            echo "  ❌ module vhost_vsock introuvable"
        fi
        if command -v qemu-system-x86_64 >/dev/null 2>&1; then
            echo "  ✅ QEMU : $(command -v qemu-system-x86_64)"
        elif superpose qemu-system-x86-core; then
            echo "  ⏳ QEMU installé, actif au prochain redémarrage"
        else
            echo "  ⚠️  QEMU absent (relancer « ujust manage-claude-desktop install »)"
        fi
        if [[ -x /usr/libexec/virtiofsd ]]; then
            echo "  ✅ virtiofsd : /usr/libexec/virtiofsd"
        elif superpose virtiofsd; then
            echo "  ⏳ virtiofsd installé, actif au prochain redémarrage"
        else
            echo "  ⚠️  virtiofsd absent (relancer « ujust manage-claude-desktop install »)"
        fi
    }

    afficher_etat() {
        if rpm -q "$PAQUET" >/dev/null 2>&1; then
            echo "Claude Desktop : ${green}${bold}installé${normal} ($(rpm -q "$PAQUET"))"
        elif superpose "$PAQUET"; then
            echo "Claude Desktop : ${yellow}${bold}installé, actif au prochain redémarrage${normal}"
        else
            echo "Claude Desktop : non installé"
        fi
    }

    installer() {
        echo "${yellow}${bold}Paquet communautaire, non publié par Anthropic.${normal}"
        echo "Mainteneur : https://github.com/aaddrick/claude-desktop-debian"
        echo "Il sera superposé à l'image avec rpm-ostree. En cas d'échec des mises à jour : « rpm-ostree reset »."
        echo ""
        if [[ ! -f "$DEPOT" ]]; then
            echo "🔑 Ajout de la clé de signature du dépôt..."
            TMP=$(mktemp)
            trap 'rm -f "$TMP"' EXIT
            curl -fsSL "$URL/KEY.gpg" -o "$TMP"
            echo "Empreinte de la clé (à comparer avec celle du projet si besoin) :"
            gpg --show-keys --with-fingerprint "$TMP" 2>/dev/null | sed 's/^/    /' || true
            sudo install -m 0644 "$TMP" "$CLE"
            echo "📦 Ajout du dépôt $DEPOT..."
            # Repris du fichier publié par le projet ($URL/rpm/claude-desktop-unofficial.repo),
            # clé locale : rpm-ostree vérifie les signatures sans la retélécharger.
            sudo tee "$DEPOT" >/dev/null <<EOF
    [claude-desktop-unofficial]
    name=Claude Desktop (unofficial packaging) for Fedora/RHEL
    baseurl=$URL/rpm/\$basearch
    enabled=1
    gpgcheck=1
    repo_gpgcheck=1
    gpgkey=file://$CLE
    metadata_expire=1h
    EOF
        else
            echo "Dépôt déjà présent : $DEPOT"
        fi

        local paquets=()
        superpose "$PAQUET" || paquets+=("$PAQUET")
        command -v qemu-system-x86_64 >/dev/null 2>&1 || superpose qemu-system-x86-core || paquets+=(qemu-system-x86-core)
        [[ -x /usr/libexec/virtiofsd ]] || superpose virtiofsd || paquets+=(virtiofsd)
        if [[ ${#paquets[@]} -eq 0 ]]; then
            echo "Rien à installer : tout est déjà superposé."
        else
            echo "Installation : ${paquets[*]}"
            sudo rpm-ostree install -y "${paquets[@]}"
            echo -e "\n🔁 ${bold}Redémarrez pour lancer Claude Desktop.${normal}"
        fi
        echo ""
        verifier_kvm
        echo ""
        echo "Après le redémarrage : « claude-desktop-unofficial --doctor » vérifie l'appli et Cowork."
    }

    desinstaller() {
        local paquets=()
        superpose "$PAQUET" && paquets+=("$PAQUET")
        # QEMU et virtiofsd ne sont superposés que par cette recette : retirés avec l'appli
        for p in "${COWORK[@]}"; do
            superpose "$p" && paquets+=("$p")
        done
        if [[ ${#paquets[@]} -gt 0 ]]; then
            echo "Désinstallation : ${paquets[*]}"
            sudo rpm-ostree uninstall -y "${paquets[@]}"
            echo -e "\n🔁 ${bold}Redémarrez pour appliquer.${normal}"
        else
            echo "Claude Desktop n'est pas superposé à l'image."
        fi
        sudo rm -f "$DEPOT" "$CLE"
        echo "Dépôt et clé retirés. Vos réglages restent dans ~/.config/Claude."
    }

    OPTION="{{ ACTION }}"
    if [[ -z "$OPTION" ]]; then
        echo "${bold}Claude Desktop (paquet communautaire)${normal}"
        afficher_etat
        echo ""
        OPTION=$(ugum choose \
            "Installer Claude Desktop" \
            "Désinstaller" \
            "Quitter sans rien modifier")
    fi
    case "$OPTION" in
        "Installer Claude Desktop"|install) installer ;;
        "Désinstaller"|uninstall) desinstaller ;;
        status) afficher_etat; echo ""; verifier_kvm ;;
        help)
            echo "Utilisation : ujust manage-claude-desktop <option>"
            echo "  install    ajoute le dépôt, installe Claude Desktop, QEMU et virtiofsd (Cowork)"
            echo "  uninstall  retire l'appli, QEMU, virtiofsd, le dépôt et la clé"
            echo "  status     état de l'installation et des prérequis KVM"
            ;;
        *) echo "Aucune modification apportée." ;;
    esac

# Ollama (Homebrew, moteur Vulkan sur la carte graphique) avec l'interface Alpaca (Flatpak). Options : install | uninstall | status
[group("bazzora")]
manage-ollama ACTION="":
    #!/usr/bin/bash
    set -eo pipefail
    source /usr/lib/ujust/ujust.sh
    if [[ $(id -u) -eq 0 ]]; then
        echo "Ne lancez pas cette commande en root."
        exit 1
    fi

    # Il n'existe pas de Flatpak officiel d'Ollama, et les extensions Ollama/AMD d'Alpaca sont
    # abandonnées sur Flathub (janvier 2026). La formule Homebrew « ollama » est compilée pour
    # le processeur seul sous Linux : c'est le cask « ollama-binary » (binaire officiel) qui
    # embarque le moteur Vulkan, utilisé avec le pilote RADV de l'image. Le cask ne fournit
    # pas de service : un service utilisateur systemd lance Ollama avec la session.
    # Alpaca (Flatpak) n'embarque aucun moteur : il sert d'interface, branchée sur ce service.
    CASK=ollama-binary
    ALPACA=com.jeffser.Alpaca
    UNITE="$HOME/.config/systemd/user/ollama.service"
    ADRESSE=127.0.0.1:11434

    BREW=""
    if command -v brew >/dev/null 2>&1; then BREW=$(command -v brew)
    elif [[ -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then BREW=/home/linuxbrew/.linuxbrew/bin/brew; fi
    OLLAMA=/home/linuxbrew/.linuxbrew/bin/ollama

    cask_installe() { [[ -n "$BREW" ]] && "$BREW" list --cask "$CASK" >/dev/null 2>&1; }
    alpaca_installe() { flatpak info "$ALPACA" >/dev/null 2>&1; }

    afficher_etat() {
        if cask_installe; then
            echo -e "Ollama  : ${green}${bold}installé${normal} ($("$OLLAMA" --version 2>/dev/null | tail -n 1))"
        else
            echo -e "Ollama  : ${yellow}${bold}non installé${normal}"
        fi
        if systemctl --user is-active --quiet ollama.service 2>/dev/null; then
            echo -e "Service : ${green}${bold}actif${normal} (http://$ADRESSE)"
            # Ligne du journal qui nomme la carte retenue pour le calcul. Elle peut manquer (service
            # tout juste lancé, journal purgé) : « || true » évite que set -e arrête alors la recette.
            CARTE=$(journalctl --user -u ollama.service -b --no-pager -o cat 2>/dev/null \
                | grep 'msg="inference compute"' | tail -n 1 \
                | sed -n 's/.*library=\([^ ]*\).*description="\([^"]*\)".*/\2 (\1)/p' || true)
            echo "Calcul  : ${CARTE:-processeur seul, ou carte non détectée (journalctl --user -u ollama)}"
        else
            echo -e "Service : ${yellow}${bold}arrêté${normal}"
        fi
        if alpaca_installe; then
            echo -e "Alpaca  : ${green}${bold}installé${normal}"
        else
            echo -e "Alpaca  : ${yellow}${bold}non installé${normal}"
        fi
    }

    installer() {
        if [[ -z "$BREW" ]]; then
            echo "Homebrew est introuvable : impossible d'installer Ollama."
            exit 1
        fi
        echo "📦 Installation d'Ollama (cask Homebrew $CASK)..."
        cask_installe || "$BREW" install --cask "$CASK"

        echo "⚙️  Service utilisateur ollama.service..."
        mkdir -p "$(dirname "$UNITE")"
        {
            echo "[Unit]"
            echo "Description=Ollama (Homebrew ollama-binary, moteur Vulkan)"
            echo "After=network.target"
            echo ""
            echo "[Service]"
            echo "ExecStart=$OLLAMA serve"
            echo "# N'écoute qu'en local. La puce graphique intégrée est écartée par Ollama lui-même."
            echo "Environment=OLLAMA_HOST=$ADRESSE"
            echo "Restart=on-failure"
            echo "RestartSec=3"
            echo ""
            echo "[Install]"
            echo "WantedBy=default.target"
        } > "$UNITE"
        systemctl --user daemon-reload
        systemctl --user enable ollama.service
        systemctl --user restart ollama.service

        echo "🦙 Installation d'Alpaca (Flatpak)..."
        alpaca_installe || flatpak install -y --noninteractive --system flathub "$ALPACA"

        sleep 2
        echo ""
        afficher_etat
        echo ""
        echo -e "🎉 ${green}${bold}Terminé.${normal} En terminal : « ollama run <modèle> »."
        echo "Dans Alpaca : Gérer les instances > Ajouter > Ollama (External), adresse http://$ADRESSE."
        echo "Mise à jour : « ujust bazzora-update » (Homebrew et Flatpak), puis « systemctl --user restart ollama »."
    }

    desinstaller() {
        if [[ -f "$UNITE" ]]; then
            systemctl --user disable --now ollama.service 2>/dev/null || true
            rm -f "$UNITE"
            systemctl --user daemon-reload
            echo "Service ollama.service retiré."
        fi
        if cask_installe; then
            "$BREW" uninstall --cask "$CASK"
        else
            echo "Ollama (cask $CASK) n'est pas installé."
        fi
        if alpaca_installe; then
            flatpak uninstall -y --noninteractive "$ALPACA"
        else
            echo "Alpaca n'est pas installé."
        fi
        echo "Les modèles restent dans ~/.ollama et les conversations Alpaca dans ~/.var/app/$ALPACA :"
        echo "supprimez ces dossiers à la main pour récupérer la place."
    }

    OPTION="{{ ACTION }}"
    if [[ -z "$OPTION" ]]; then
        echo "${bold}Ollama et Alpaca (IA locale sur la carte graphique)${normal}"
        afficher_etat
        echo ""
        OPTION=$(ugum choose \
            "Installer Ollama et Alpaca" \
            "Désinstaller" \
            "Quitter sans rien modifier")
    fi
    case "$OPTION" in
        "Installer Ollama et Alpaca"|install) installer ;;
        "Désinstaller"|uninstall) desinstaller ;;
        status) afficher_etat ;;
        help)
            echo "Utilisation : ujust manage-ollama <option>"
            echo "  install    installe Ollama (Homebrew), son service utilisateur et Alpaca (Flatpak)"
            echo "  uninstall  retire le service, Ollama et Alpaca (modèles et conversations conservés)"
            echo "  status     état de l'installation et carte utilisée pour le calcul"
            ;;
        *) echo "Aucune modification apportée." ;;
    esac

# ==================================================
# 🍺 HOMEBREW
# ==================================================

# Bold Brew (interface Homebrew) : lanceur de Bazzite, qui installe bbrew au premier lancement.

# Gérer Visual Studio Code (usage: ujust manage-vscode install/uninstall)
[group("bazzora")]
manage-vscode action="install":
    #!/usr/bin/bash
    set -euo pipefail
    if [ "{{action}}" == "install" ]; then
        echo "--- Installation de VS Code via Homebrew ---"
        # Homebrew refuse les dépôts tiers non approuvés : même séquence que les recettes de Bazzite
        brew trust ublue-os/tap
        brew tap ublue-os/tap
        brew install --cask visual-studio-code-linux
        echo "✅ VS Code installé !"
    elif [ "{{action}}" == "uninstall" ]; then
        echo "--- Désinstallation de VS Code ---"
        brew uninstall --cask visual-studio-code-linux
        echo "🗑️ VS Code supprimé."
    else
        echo "Erreur : Utilisez 'ujust manage-vscode install' ou 'ujust manage-vscode uninstall'"
        exit 1
    fi
