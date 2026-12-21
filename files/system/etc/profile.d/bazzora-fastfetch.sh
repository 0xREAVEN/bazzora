# shellcheck shell=bash
# Bazzite redirige « fastfetch » vers sa propre configuration (/etc/profile.d/bazzite-neofetch.sh).
# Ce fichier, lu après le sien (ordre alphabétique), rétablit la configuration et le logo Bazzora.
# Une configuration personnelle (~/.config/fastfetch/config.jsonc) reste prioritaire.

if [ -n "${BASH_VERSION:-}" ] && [[ $- == *i* ]]; then
    if [ ! -f "${XDG_CONFIG_HOME:-$HOME/.config}/fastfetch/config.jsonc" ]; then
        alias fastfetch='/usr/bin/fastfetch -c /etc/fastfetch/config.jsonc'
        alias neofetch='/usr/bin/fastfetch -c /etc/fastfetch/config.jsonc'
        alias neowofetch='/usr/bin/fastfetch -c /etc/fastfetch/config.jsonc'
    else
        unalias fastfetch neofetch neowofetch 2>/dev/null || true
    fi
fi
