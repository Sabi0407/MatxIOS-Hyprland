#!/bin/sh
# Copie une CAPTURE D'ÉCRAN dans le presse-papier (remplace « wl-copy » dans les scripts de capture) : note d'abord l'heure,
# pour que clip-store.sh reconnaisse l'entrée comme une capture (l'OCR de l'historique n'est proposé que pour elles).
M="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island"
mkdir -p "$M" 2>/dev/null
date +%s > "$M/clip-shot-marker" 2>/dev/null
exec wl-copy "$@"
