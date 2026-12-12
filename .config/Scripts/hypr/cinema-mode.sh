#!/usr/bin/env bash
# cinema-mode.sh — « mode cinéma » de Hyprland pendant une vidéo mpv en plein écran (lancé par mpv/scripts/cinema.lua).
#
#   cinema-mode.sh on  [pid_mpv]   coupe le flou, la lueur et les animations
#   cinema-mode.sh off [pid_mpv]   rétablit EXACTEMENT les valeurs d'avant
#   cinema-mode.sh status          affiche « on » ou « off »
#
# Les valeurs d'origine sont lues dans Hyprland au moment de « on » (pas de valeurs écrites en dur : elles suivent tes
# réglages) et gardées dans $XDG_RUNTIME_DIR/hypr-cinema.state. Avec plusieurs mpv en plein écran, on ne rétablit que
# quand le dernier sort ; le pid passé à « off » est celui de l'instance qui part (sa fenêtre existe encore à ce moment).
# L'API est hl.config via « hyprctl eval » : « hyprctl keyword » ne marche plus avec la config Lua.
# Coupure : ~/.local/state/cinema-mode.disabled
set -u
STATE="${XDG_RUNTIME_DIR:-/tmp}/hypr-cinema.state"
DISABLED="${XDG_STATE_HOME:-$HOME/.local/state}/cinema-mode.disabled"
command -v jq >/dev/null 2>&1 || exit 0

get() {  # $1 = option → true/false/nombre (vide si illisible)
    hyprctl getoption "$1" -j 2>/dev/null | jq -r 'if has("bool") then .bool elif has("int") then .int else empty end'
}
apply() {  # animations, flou, lueur (true/false)
    hyprctl eval "hl.config({ animations = { enabled = $1 }, decoration = { blur = { enabled = $2 }, glow = { enabled = $3 } } })" >/dev/null 2>&1
}
is_bool() { [[ "$1" == true || "$1" == false ]]; }
mpv_fullscreen_count() {  # mpv en plein écran, hors le pid $1
    hyprctl clients -j 2>/dev/null | jq --argjson me "${1:-0}" '[.[] | select(.class == "mpv" and .fullscreen != 0 and .pid != $me)] | length' 2>/dev/null || echo 0
}
restore() {
    local a b g
    read -r a b g <"$STATE" 2>/dev/null || return 0
    if is_bool "${a:-}" && is_bool "${b:-}" && is_bool "${g:-}"; then apply "$a" "$b" "$g"; fi
    # command rm : « rm » est aliasé en interactif sur ce PC
    command rm -f "$STATE"
}

case "${1:-status}" in
    on)
        [[ -e "$DISABLED" ]] && exit 0
        if [[ -e "$STATE" ]]; then
            # Déjà actif tant qu'un mpv est en plein écran ; sinon c'est un reste (mpv planté) : on rétablit puis on repart.
            [[ "$(mpv_fullscreen_count 0)" -gt 0 ]] && exit 0
            restore
        fi
        a="$(get animations:enabled)"; b="$(get decoration:blur:enabled)"; g="$(get decoration:glow:enabled)"
        is_bool "$a" && is_bool "$b" && is_bool "$g" || exit 0
        printf '%s %s %s\n' "$a" "$b" "$g" >"$STATE"
        apply false false false
        ;;
    off)
        [[ -e "$STATE" ]] || exit 0
        [[ "$(mpv_fullscreen_count "${2:-0}")" -gt 0 ]] && exit 0
        restore
        ;;
    status) [[ -e "$STATE" ]] && echo on || echo off ;;
    *) echo "usage: $0 on|off [pid]|status" >&2; exit 2 ;;
esac
