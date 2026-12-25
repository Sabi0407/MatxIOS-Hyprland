#!/usr/bin/env bash
# thunar-fond.sh <image> — définit l'image comme fond d'écran (tous les écrans), par le script de l'île :
# même transition et même palette que le sélecteur.
f="${1:-}"
[[ -f "$f" ]] || exit 0
exec "$HOME/.config/quickshell/dynamique-island/scripts/wallpaper.sh" set "$(readlink -f -- "$f")"
