#!/usr/bin/env bash
# osd-aide.sh "texte" [icône] — affiche un court message dans l'OSD de l'île (écran actif) ; île arrêtée : notification.
# Sert à l'aide des modes à touches (hypr/configs/submaps.lua) et au mode concentration.
texte="${1:-}"
icone="${2:-keyboard}"
[ -n "$texte" ] || exit 0
qs -p ~/.config/quickshell/dynamique-island ipc call dynamique-island osdMsg "" "$icone" "$texte" >/dev/null 2>&1 \
    || notify-send -a "Hyprland" -i input-keyboard -t 3500 "$texte" >/dev/null 2>&1
