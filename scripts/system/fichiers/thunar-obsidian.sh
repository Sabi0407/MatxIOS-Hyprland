#!/bin/bash
# thunar-obsidian.sh — « Ouvrir dans Obsidian » (clic droit dans Thunar) : remonte jusqu'au coffre (dossier qui contient
# .obsidian) et l'ouvre dans Obsidian, sur la note si c'est un fichier .md. Hors d'un coffre : simple notification.
p="$(realpath -- "${1:-.}")"
d="$p"; [ -d "$d" ] || d="$(dirname "$d")"
while [ "$d" != "/" ] && [ ! -d "$d/.obsidian" ]; do d="$(dirname "$d")"; done
if [ ! -d "$d/.obsidian" ]; then
    notify-send -a "Fichiers" -i obsidian "Obsidian" "« ${p##*/} » n'est pas dans un coffre Obsidian"
    exit 1
fi
uri="obsidian://open?path=$(python3 -I -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$p")"
setsid xdg-open "$uri" >/dev/null 2>&1 &
