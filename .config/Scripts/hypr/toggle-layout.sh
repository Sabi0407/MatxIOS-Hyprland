#!/bin/bash
# Fait tourner la disposition du BUREAU COURANT : dwindle → master → scrolling → dwindle (Super+Y).
# Le choix est mémorisé par bureau (hypr/configs/runtime/layouts-bureaux.tsv, relu par workspaces.lua) : il survit aux
# rechargements de la config et aux redémarrages. Les autres bureaux gardent leur propre disposition.
# Hyprland est configuré en Lua : « hyprctl keyword » n'existe plus, on passe par « hyprctl eval ».
set -u

MEMOIRE="$HOME/.config/hypr/configs/runtime/layouts-bureaux.tsv"

ws=$(hyprctl activeworkspace -j | jq -r '.id')
actuel=$(hyprctl activeworkspace -j | jq -r '.tiledLayout')

if ! [[ "$ws" =~ ^[0-9]+$ ]] || (( ws < 1 || ws > 10 )); then
    notify-send -a "Hyprland" -i video-display -t 2000 "Disposition" "Seuls les bureaux 1 à 10 ont une disposition propre." >/dev/null 2>&1
    exit 0
fi

case "$actuel" in
    dwindle) nouveau=master ;;
    master)  nouveau=scrolling ;;
    *)       nouveau=dwindle ;;
esac

[ "$(hyprctl eval "hl.workspace_rule({ workspace = $ws, layout = '$nouveau' })" 2>/dev/null)" = "ok" ] || exit 1

mkdir -p "$(dirname "$MEMOIRE")"
{ grep -v -P "^${ws}\t" "$MEMOIRE" 2>/dev/null; printf '%s\t%s\n' "$ws" "$nouveau"; } > "$MEMOIRE.tmp"
mv -f "$MEMOIRE.tmp" "$MEMOIRE"

notify-send -a "Hyprland" -i video-display -t 1800 "Disposition du bureau $ws" "$nouveau" >/dev/null 2>&1 || true
