#!/usr/bin/env bash
# blur-fullscreen.sh — coupe le flou d'Hyprland tant qu'une fenêtre est en plein écran (économise le GPU : le flou
# des calques de l'île, du dock… se recalculait derrière la vidéo / le jeu), et le rétablit à la sortie.
# Même comportement en style Material et verre liquide. Appelé par l'île (shell.qml) à chaque événement
# plein écran / bureau / fenêtre, et une fois au démarrage. Idempotent : ne touche à Hyprland que si l'état change.
#   Base (hors plein écran) : flou allumé, sauf profil batterie (hypr-perf-profile.sh) qui le coupe déjà.
set -u
STATE="${XDG_CACHE_HOME:-$HOME/.cache}/hypr/perf-profile.state"
command -v hyprctl >/dev/null && command -v jq >/dev/null || exit 0

base=1
[[ "$(cat "$STATE" 2>/dev/null)" == "battery" ]] && base=0

# Un bureau actif est en plein écran sur au moins un écran ?
fs=$(hyprctl monitors -j 2>/dev/null | jq -r '[.[] | .activeWorkspace.id] | @json' 2>/dev/null)
full=0
if [[ -n "$fs" ]]; then
    full=$(hyprctl workspaces -j 2>/dev/null | jq --argjson ids "$fs" '[.[] | select(.id as $i | $ids | index($i)) | select(.hasfullscreen == true)] | length' 2>/dev/null || echo 0)
fi
[[ "$full" =~ ^[0-9]+$ ]] || full=0

want=$base
(( full > 0 )) && want=0

cur=$(hyprctl getoption decoration:blur:enabled -j 2>/dev/null | jq -r '.bool' 2>/dev/null)
[[ "$cur" == "true" ]] && cur=1
[[ "$cur" == "false" ]] && cur=0
[[ "$cur" == "$want" ]] && exit 0

hyprctl eval "hl.config({ decoration = { blur = { enabled = $([[ $want == 1 ]] && echo true || echo false) } } })" >/dev/null 2>&1
exit 0
