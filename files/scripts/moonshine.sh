#!/usr/bin/env bash
# Moonshine : serveur de streaming de jeux pour les clients Moonlight (https://github.com/hgaiser/moonshine).
# Absent des dépôts Fedora et sans COPR officiel : le RPM vient des releases du projet, version figée
# et empreinte vérifiée. Un téléchargement corrompu ou modifié fait échouer le build.
# Pour mettre à jour : changer la version ET l'empreinte ensemble (fichier SHA256SUMS de la release).
# Le service (moonshine@<utilisateur>) reste désactivé : « ujust toggle-moonshine » l'active.
set -euo pipefail

MOONSHINE_VERSION="0.22.0"
MOONSHINE_SHA256="5f422c9aefaf738344fee889da6d9cab4adafd70fed356d71c8f3a4e7f416d34"

echo "Installation de Moonshine ${MOONSHINE_VERSION}..."
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
RPM="$TMP/moonshine-${MOONSHINE_VERSION}-1.x86_64.rpm"
curl -fsSL --retry 3 -o "$RPM" \
    "https://github.com/hgaiser/moonshine/releases/download/v${MOONSHINE_VERSION}/$(basename "$RPM")"
echo "${MOONSHINE_SHA256}  ${RPM}" | sha256sum -c -
dnf -y install "$RPM"
rpm -q moonshine
