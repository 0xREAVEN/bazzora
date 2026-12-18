#!/usr/bin/env bash
# Nom affiché de Bazzora : menu GRUB (titre des entrées ostree), Paramètres › À propos.
# Seuls les champs d'affichage changent : ID, ID_LIKE, VARIANT_ID et les URL restent ceux de Bazzite,
# dont les outils (ujust, uupd, image-info.json) dépendent.
set -euo pipefail

OS_RELEASE=/usr/lib/os-release
grep -q '^PRETTY_NAME=' "$OS_RELEASE" || { echo "PRETTY_NAME absent de $OS_RELEASE" >&2; exit 1; }

# « Bazzite » en tête de NAME, PRETTY_NAME et BOOTLOADER_NAME devient « Bazzora » (le reste est conservé)
sed -Ei 's/^(NAME|PRETTY_NAME|BOOTLOADER_NAME)="?Bazzite/\1="Bazzora/; s/^(NAME|PRETTY_NAME|BOOTLOADER_NAME)="Bazzora([^"]*)$/\1="Bazzora\2"/' "$OS_RELEASE"

grep -E '^(NAME|PRETTY_NAME|BOOTLOADER_NAME|ID)=' "$OS_RELEASE"
