#!/usr/bin/env bash
# =============================================================================
# Test de démarrage de Bazzora dans une machine virtuelle (QEMU/KVM)
#
# Usage : boot-test.sh <disque.raw> [journal-série] [capture.png]
#
# Démarre le disque installé par « bootc install to-disk » et surveille la
# console série (console=ttyS0) :
#   ✅ invite de connexion (serial-getty) ET
#      session graphique GNOME stable (GDM)      → démarrage réussi
#   ❌ GNOME absent ou instable, panique du
#      noyau, mode d'urgence, arrêt
#      inattendu de la VM, boucle de redémarrage
#      ou délai dépassé                          → échec
# Au premier démarrage, bazzite-hardware-setup applique ses arguments noyau puis
# redémarre une fois : jusqu'à MAX_REDEMARRAGES redémarrages sont donc admis.
# Les unités systemd en échec sont listées en avertissement.
#
# Écran graphique : une unité de test est donnée à systemd par QEMU (identifiants SMBIOS
# « systemd.extra-unit.* »), sans rien ajouter à l'image. Elle attend une session Wayland dont
# le gnome-shell garde le même processus 15 s, puis écrit « bazzora-ecran : … » sur la console.
# La VM n'a pas de GPU : l'affichage est logiciel, le pilote amdgpu n'est pas testé.
# =============================================================================
set -uo pipefail

DISQUE="${1:?disque à démarrer manquant}"
JOURNAL="${2:-serial.log}"
CAPTURE="${3:-ecran.png}"
DELAI="${BOOT_TIMEOUT:-900}"
MAX_REDEMARRAGES="${MAX_REBOOTS:-2}"

# Script exécuté dans la VM. Au premier démarrage, l'écran affiché est l'assistant GNOME
# (gnome-initial-setup), sinon la connexion GDM : les deux passent par une session Wayland.
SONDE=$(cat <<'EOF'
pid=""; stable=0
for _ in $(seq 60); do
    session=""
    for s in $(loginctl list-sessions --no-legend | awk '{print $1}'); do
        [ "$(loginctl show-session "$s" -p Type --value)" = wayland ] \
            && session=$(loginctl show-session "$s" -p Name --value)
    done
    actuel=$(pgrep -o -x gnome-shell)
    if [ -n "$session" ] && [ -n "$actuel" ] && [ "$actuel" = "$pid" ]; then
        stable=$((stable + 1))
    else
        stable=0
    fi
    pid=$actuel
    if [ "$stable" -ge 3 ]; then
        echo "bazzora-ecran : session graphique active ($session)"
        exit 0
    fi
    sleep 5
done
systemctl status gdm.service --no-pager -n 0 | head -n 5
loginctl list-sessions --no-legend
journalctl -b --no-pager -o cat -p warning -t gdm -t gnome-shell -t gnome-session -t gnome-session-binary | tail -n 20
echo "bazzora-ecran : échec, pas de session graphique stable en 5 min"
EOF
)
UNITE="[Unit]
Description=Test Bazzora, session graphique
After=gdm.service

[Service]
ExecStart=/usr/bin/bash -c 'echo $(base64 -w0 <<<"$SONDE") | base64 -d | bash'
StandardOutput=journal+console
"
LIEN="[Unit]
Wants=bazzora-ecran.service
"
CRED=io.systemd.credential.binary

: > "$JOURNAL"
MONITEUR=$(mktemp -u /tmp/qemu-moniteur.XXXXXX)
sudo qemu-system-x86_64 \
    -enable-kvm -cpu host -machine q35 -smp 4 -m 6144 \
    -drive file="$DISQUE",format=raw,if=virtio \
    -nic user,model=virtio-net-pci \
    -smbios "type=11,value=${CRED}:systemd.extra-unit.bazzora-ecran.service=$(base64 -w0 <<<"$UNITE")" \
    -smbios "type=11,value=${CRED}:systemd.unit-dropin.graphical.target=$(base64 -w0 <<<"$LIEN")" \
    -monitor unix:"$MONITEUR",server,nowait \
    -display none -serial file:"$JOURNAL" &
QEMU=$!
trap 'sudo kill "$QEMU" 2>/dev/null || true' EXIT

DEBUT=$(date +%s)
RESULTAT=""
INVITE=0
while :; do
    if grep -qaE "(^|[[:space:]])login:[[:space:]]*$" "$JOURNAL"; then
        INVITE=1
    fi
    if grep -qa "bazzora-ecran : échec" "$JOURNAL"; then
        RESULTAT=ecran; break
    fi
    if [ "$INVITE" = 1 ] && grep -qa "bazzora-ecran : session graphique active" "$JOURNAL"; then
        RESULTAT=ok; break
    fi
    if grep -qaE "Kernel panic|emergency mode|Give root password|dracut-emergency|Failed to mount /sysroot" "$JOURNAL"; then
        RESULTAT=echec; break
    fi
    if (( $(grep -ac "reboot: Restarting system" "$JOURNAL") > MAX_REDEMARRAGES )); then
        RESULTAT=boucle; break
    fi
    if ! sudo kill -0 "$QEMU" 2>/dev/null; then
        RESULTAT=arret; break
    fi
    if (( $(date +%s) - DEBUT > DELAI )); then
        if [ "$INVITE" = 1 ]; then RESULTAT=muet; else RESULTAT=delai; fi
        break
    fi
    sleep 5
done
DUREE=$(( $(date +%s) - DEBUT ))
REDEMARRAGES=$(grep -ac "reboot: Restarting system" "$JOURNAL" || true)

# Capture de l'écran de la VM (jointe au build) : utile surtout en cas d'échec, jamais bloquante
if sudo kill -0 "$QEMU" 2>/dev/null; then
    sudo python3 - "$MONITEUR" "$PWD/$CAPTURE" <<'EOF' || echo "::warning::Capture d'écran de la VM impossible"
import socket, sys, time
s = socket.socket(socket.AF_UNIX)
s.settimeout(10)
s.connect(sys.argv[1])
s.recv(4096)
s.sendall(f"screendump {sys.argv[2]} -f png\n".encode())
time.sleep(3)
EOF
    sudo chmod a+r "$CAPTURE" 2>/dev/null || true
fi

# Unités en échec pendant le démarrage : signalées sans bloquer
tr -d '\r' < "$JOURNAL" | grep -aoE "Failed to start .*" | sort -u | while IFS= read -r ligne; do
    echo "::warning::Démarrage VM : ${ligne}"
done

# Compression btrfs : le service écrit son résultat sur la console
if [ "$RESULTAT" = ok ]; then
    COMP=$(tr -d '\r' < "$JOURNAL" | grep -ao "bazzora-btrfs-compress : .*" | tail -n 1)
    case "$COMP" in
        *"compression active"*|*"déjà active"*) echo "✅ ${COMP}" ;;
        *"échec"*) echo "::error::${COMP}"; RESULTAT=compression ;;
        "") echo "::warning::Aucune trace de bazzora-btrfs-compress sur la console série" ;;
        *) echo "::warning::${COMP}" ;;
    esac
fi

case "$RESULTAT" in
    ok)
        echo "✅ $(tr -d '\r' < "$JOURNAL" | grep -ao "bazzora-ecran : .*" | tail -n 1)"
        echo "✅ Invite de connexion et écran graphique atteints en ${DUREE} s (${REDEMARRAGES} redémarrage(s) en route)"
        ;;
    echec)
        echo "::error::Échec du démarrage (panique, mode d'urgence ou racine introuvable) après ${DUREE} s"
        ;;
    boucle)
        echo "::error::Boucle de redémarrage : plus de ${MAX_REDEMARRAGES} redémarrages en ${DUREE} s"
        ;;
    arret)
        echo "::error::La machine virtuelle s'est arrêtée avant l'invite de connexion (${DUREE} s)"
        ;;
    delai)
        echo "::error::Pas d'invite de connexion après ${DELAI} s"
        ;;
    ecran)
        echo "::error::GNOME ne s'affiche pas : pas de session graphique stable (${DUREE} s)"
        ;;
    muet)
        echo "::error::Invite de connexion atteinte, mais aucun résultat du test graphique après ${DELAI} s"
        ;;
    compression)
        echo "::error::La compression btrfs n'a pas pu être activée"
        ;;
esac

if [ "$RESULTAT" != ok ]; then
    echo "--- 80 dernières lignes de la console série ---"
    tail -n 80 "$JOURNAL" | tr -d '\r'
    exit 1
fi
