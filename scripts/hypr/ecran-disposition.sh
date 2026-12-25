#!/usr/bin/env bash
# ecran-disposition.sh — place l'écran externe par rapport au portable et règle sa fréquence / sa synchro adaptative (VRR).
#   ecran-disposition.sh disposition <left|right|above>   externe à gauche, à droite (défaut) ou au-dessus du portable
#   ecran-disposition.sh refresh <hz>                     fréquence de l'écran externe (parmi ses modes, à la définition actuelle)
#   ecran-disposition.sh vrr <0|1>                        synchro adaptative (FreeSync / G-Sync compatible) de l'écran externe
#   ecran-disposition.sh status                           JSON : écran externe, modes, fréquences, VRR
# Appliqué tout de suite (hyprctl eval, API Lua) puis mémorisé pour la session (fichier d'état relu par hyprland.lua), pour survivre
# à un rechargement. Règles COMPLÈTES (capot-wallpaper-common.sh) : le miroir en cours est conservé, jamais levé par erreur.
set -u
source "$HOME/.config/Scripts/hypr/capot-wallpaper-common.sh"
INTERNAL="eDP-1"
mons() { hyprctl -j monitors all 2>/dev/null; }
ext_name() { mons | jq -r --arg i "$INTERNAL" '[.[] | select(.name != $i and (.name | startswith("HEADLESS") | not) and .disabled == false)][0].name // empty'; }
field() { mons | jq -r --arg n "$1" --arg f "$2" '.[] | select(.name == $n) | .[$f]'; }
mode_str() { mons | jq -r --arg n "$1" '.[] | select(.name == $n) | "\(.width)x\(.height)@\(.refreshRate * 100 | round / 100)"'; }
apply() {     # $1 sortie, $2 mode, $3 position, $4 vrr : règle complète (miroir actuel conservé), appliquée puis mémorisée
  hypr_monitor_apply "$1" "$2" "$3" 1 "$(hypr_monitor_mirror_name "$1")" "${4:-0}"
}

ext="$(ext_name)"
case "${1:-}" in
  disposition)
    [ -n "$ext" ] || { echo "aucun écran externe"; exit 1; }
    pos="${2:-right}"
    iw="$(field "$INTERNAL" width)"; ih="$(field "$INTERNAL" height)"
    ew="$(field "$ext" width)"; eh="$(field "$ext" height)"
    ivrr="$(field "$INTERNAL" vrr | sed 's/true/1/;s/false/0/')"; evrr="$(field "$ext" vrr | sed 's/true/1/;s/false/0/')"
    case "$pos" in
      left)  ep="0x140";  ip="${ew}x140" ;;
      above) ep="0x0";    ip="0x${eh}" ;;
      *)     ip="0x140";  ep="${iw}x140" ;;
    esac
    apply "$INTERNAL" "$(mode_str "$INTERNAL")" "$ip" "${ivrr:-0}"
    apply "$ext" "$(mode_str "$ext")" "$ep" "${evrr:-0}"
    ;;
  refresh)
    [ -n "$ext" ] || { echo "aucun écran externe"; exit 1; }
    hz="${2:-}"; [[ "$hz" =~ ^[0-9]+(\.[0-9]+)?$ ]] || exit 2
    w="$(field "$ext" width)"; h="$(field "$ext" height)"
    x="$(field "$ext" x)"; y="$(field "$ext" y)"; v="$(field "$ext" vrr | sed 's/true/1/;s/false/0/')"
    apply "$ext" "${w}x${h}@${hz}" "${x}x${y}" "${v:-0}"
    ;;
  vrr)
    [ -n "$ext" ] || { echo "aucun écran externe"; exit 1; }
    v="${2:-0}"; [ "$v" = 1 ] || v=0
    x="$(field "$ext" x)"; y="$(field "$ext" y)"
    apply "$ext" "$(mode_str "$ext")" "${x}x${y}" "$v"
    ;;
  status)
    mons | jq -c --arg i "$INTERNAL" '[.[] | select(.name != $i and (.name | startswith("HEADLESS") | not))][0] // {} |
      { name, make, model, width, height, refresh: (.refreshRate * 100 | round / 100), vrr, x, y, disabled, availableModes }' 2>/dev/null || echo '{}'
    ;;
  *) sed -n '2,8p' "$0"; exit 2 ;;
esac
