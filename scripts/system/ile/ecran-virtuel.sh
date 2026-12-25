#!/bin/bash
# ecran-virtuel.sh create|remove|clean [nom] — écran virtuel (HEADLESS) pour tester l'île ou le verrouillage sans toucher aux vrais écrans.
#
# Pourquoi un script : un écran créé par `hyprctl output create headless` apparaît à la suite des autres (ici sur le HDMI) et Hyprland
# affiche « Votre disposition d'écrans est incorrecte : le moniteur HEADLESS-n chevauche un ou plusieurs autres ». La règle de position
# n'est prise en compte qu'une fois l'écran initialisé : on la réapplique donc jusqu'à ce que la position lue soit la bonne. Le nom
# commence par HEADLESS : l'île et les scripts du capot ignorent ces écrans (Flags.isExternal, gestion-capot-ecrans.sh).
#   create  → crée l'écran, le range hors de la disposition (4200x0 : au-delà de ~8000 px la règle est ignorée), affiche son nom
#   remove  → le supprime
#   clean   → supprime TOUS les écrans HEADLESS restés (après un essai interrompu)
set -u
NOM="${2:-HEADLESS-TEST}"
PX="${EV_X:-4200}"; PY="${EV_Y:-0}"
MODE="${EV_MODE:-1920x1080@60}"

presents() { hyprctl -j monitors all 2>/dev/null | jq -r '.[].name' 2>/dev/null; }
position_ok() { hyprctl -j monitors all 2>/dev/null | jq -e --arg n "$1" --argjson x "$PX" --argjson y "$PY" '.[] | select(.name == $n and .x == $x and .y == $y)' >/dev/null 2>&1; }
ranger() {
  local m="$1" i
  for i in $(seq 1 20); do
    hyprctl eval "hl.monitor({ output = \"$m\", mode = \"$MODE\", position = \"${PX}x${PY}\", scale = 1 })" >/dev/null 2>&1
    sleep 0.1
    position_ok "$m" && return 0
  done
  return 1
}

case "${1:-}" in
  create)
    if ! presents | grep -qx "$NOM"; then
      hyprctl output create headless "$NOM" >/dev/null 2>&1
      for _ in $(seq 1 40); do presents | grep -qx "$NOM" && break; sleep 0.05; done
    fi
    if ! presents | grep -qx "$NOM"; then
      NOM="$(presents | grep '^HEADLESS' | tail -n1)"
      [ -n "$NOM" ] || { echo "échec : aucun écran virtuel créé" >&2; exit 1; }
    fi
    ranger "$NOM" || { hyprctl output remove "$NOM" >/dev/null 2>&1; echo "échec : l'écran virtuel n'a pas pu être rangé hors de la disposition, supprimé" >&2; exit 1; }
    echo "$NOM" ;;
  remove)
    hyprctl output remove "$NOM" >/dev/null 2>&1 ;;
  clean)
    for m in $(presents | grep '^HEADLESS'); do hyprctl output remove "$m" >/dev/null 2>&1; done ;;
  *) sed -n '2,10p' "$0"; exit 2 ;;
esac
