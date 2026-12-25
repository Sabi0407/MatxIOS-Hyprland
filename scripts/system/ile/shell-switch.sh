#!/bin/bash
# shell-switch.sh — choix du shell Quickshell : « île » (dynamique-island) ou « hub » (hub-shell).
#
#   shell-switch.sh get             affiche le shell choisi (island | hub)
#   shell-switch.sh start           lance le shell choisi (pour l'autostart Hyprland)
#   shell-switch.sh apply island|hub  mémorise le choix puis redémarre le shell EN ENTIER (détaché)
#
# Redémarrage complet obligatoire : l'île est l'agent polkit et le trousseau, un rechargement à chaud casse pkexec.
# Le choix est gardé dans ~/.local/state/shell-choice.
set -u
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/shell-choice"
BASE="$HOME/.config/quickshell"
dir_of() { echo "$BASE/dynamique-island"; }   # le thème « Cadre » (hub-shell) a été supprimé : il ne reste que l'île
current() { echo island; }

case "${1:-}" in
  get) current ;;
  start) exec "$(dir_of "$(current)")/launch.sh" ;;
  apply)
    want="island"
    mkdir -p "$(dirname "$STATE")"; echo "$want" > "$STATE"
    # Travail détaché : l'appelant (l'île) est tué pendant la bascule.
    setsid -f "$0" _worker "$want" >/dev/null 2>&1 </dev/null ;;
  _worker)
    want="$2"
    for d in "$BASE/dynamique-island" "$BASE/hub-shell"; do pkill -f "quickshell --config $d" 2>/dev/null || true; done
    for _ in $(seq 1 30); do
      pgrep -f "quickshell --config $BASE/(dynamique-island|hub-shell)" >/dev/null 2>&1 || pgrep -f "quickshell --config $BASE/dynamique-island" >/dev/null 2>&1 || pgrep -f "quickshell --config $BASE/hub-shell" >/dev/null 2>&1 || break
      sleep 0.1
    done
    for d in "$BASE/dynamique-island" "$BASE/hub-shell"; do pkill -9 -f "quickshell --config $d" 2>/dev/null || true; done
    sleep 0.3
    exec "$(dir_of "$want")/launch.sh" ;;
  *) echo "usage: $0 get|start|apply island|hub" >&2; exit 2 ;;
esac
