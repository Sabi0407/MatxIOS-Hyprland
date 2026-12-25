#!/usr/bin/env bash
# terminal-glass.sh — style « verre » du terminal : fond translucide flouté, marge, prompt en pastilles, fastfetch du modèle.
#
#   terminal-glass.sh toggle | on | off | status
#
# Coupé = terminal d'origine (opaque, prompt sur deux lignes, ton fastfetch). Le fond et la marge de kitty (fenêtres ouvertes
# comprises) sont régénérés tout de suite ; le prompt et fastfetch changent dans les nouveaux terminaux.
set -u
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}"
FLAG="$STATE_DIR/terminal-glass.disabled"
GEN="$HOME/.config/Scripts/pywal/generate-kitty-colors.sh"
current() { [[ -e "$FLAG" ]] && echo off || echo on; }
apply() {
    if [[ "$1" == "on" ]]; then rm -f "$FLAG"; else mkdir -p "$STATE_DIR"; : >"$FLAG"; fi
    [[ -x "$GEN" ]] && timeout 30 "$GEN" >/dev/null 2>&1
    command -v notify-send >/dev/null 2>&1 && notify-send -a "Terminal" -i utilities-terminal \
        "Terminal : style $([[ "$1" == on ]] && echo verre || echo d\'origine)" "Nouveaux terminaux : prompt et fastfetch" -t 2200 >/dev/null 2>&1
    true
}
case "${1:-toggle}" in
    toggle) [[ "$(current)" == on ]] && apply off || apply on ;;
    on|off) apply "$1" ;;
    status) current ;;
    *) echo "usage: $0 toggle|on|off|status" >&2; exit 2 ;;
esac
