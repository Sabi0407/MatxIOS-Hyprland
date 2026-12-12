#!/usr/bin/env bash
# Installe le module « téléchargements pilotables par l'île » dans Firefox
# (autoconfig). À relancer après une mise à jour de Firefox seulement si
# l'île ne peut plus mettre en pause / reprendre (les fichiers ajoutés ne
# sont pas touchés par pacman, mais un réinstallation propre les retire).
#   sudo ~/.config/Scripts/system/ile/firefox-island/install.sh
#   sudo ~/.config/Scripts/system/ile/firefox-island/install.sh --remove
set -euo pipefail
SRC="$(cd "$(dirname "$0")" && pwd)"
FF=/usr/lib/firefox
if [[ ${1:-} == --remove ]]; then
    rm -fv "$FF/defaults/pref/autoconfig.js" "$FF/dynamique-island.cfg"
    rm -rfv "$FF/dynamique-island"
    exit 0
fi
install -Dvm644 "$SRC/autoconfig.js" "$FF/defaults/pref/autoconfig.js"
install -Dvm644 "$SRC/dynamique-island.cfg" "$FF/dynamique-island.cfg"
install -Dvm644 "$SRC/downloads.sys.mjs" "$FF/dynamique-island/downloads.sys.mjs"
echo "Installé. Redémarre Firefox pour l'activer."
