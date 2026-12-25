#!/bin/bash
# Fait tourner la disposition du BUREAU COURANT : dwindle → master → scrolling → monocle → grille → dwindle (Super+Y).
# Monocle (24/12/2026) : une fenêtre à la fois sur tout l'espace ; Super+U / Super+Maj+U passent de l'une à l'autre.
# Grille (24/12/2026) : disposition maison en Lua (hypr/configs/dispositions.lua, nom Hyprland « lua:grille »), cases égales.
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
    dwindle)   nouveau=master ;;
    master)    nouveau=scrolling ;;
    scrolling) nouveau=monocle ;;
    monocle)   nouveau=lua:grille ;;
    *)         nouveau=dwindle ;;
esac

[ "$(hyprctl eval "hl.workspace_rule({ workspace = $ws, layout = '$nouveau' })" 2>/dev/null)" = "ok" ] || exit 1

mkdir -p "$(dirname "$MEMOIRE")"
{ grep -v -P "^${ws}\t" "$MEMOIRE" 2>/dev/null; printf '%s\t%s\n' "$ws" "$nouveau"; } > "$MEMOIRE.tmp"
mv -f "$MEMOIRE.tmp" "$MEMOIRE"

case "$nouveau" in
    monocle)    detail="monocle : une fenêtre à la fois (Super+U pour passer à la suivante)" ;;
    lua:grille) detail="grille : toutes les fenêtres en cases égales" ;;
    *)          detail="$nouveau" ;;
esac
notify-send -a "Hyprland" -i video-display -t 1800 "Disposition du bureau $ws" "$detail" >/dev/null 2>&1 || true
