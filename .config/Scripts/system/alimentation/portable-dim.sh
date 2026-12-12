#!/usr/bin/env bash
# portable-dim.sh dim|restore — veille douce du portable quand on travaille sur l'écran externe (appelé par portable-inactif.lua).
#   dim     : garde la luminosité actuelle puis la baisse à 1. Si elle est déjà quasi nulle (écran éteint exprès, verrouillage),
#             rien n'est mis de côté : sinon la restauration rendrait un écran noir (c'était le bug de brightnessctl --save/--restore).
#   restore : rend la valeur gardée, jamais moins de 5 % ; ne fait rien si dim n'a rien gardé.
set -u
BL="intel_backlight"
RT="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
F="$RT/portable-dim-saved"
max="$(cat /sys/class/backlight/$BL/max_brightness 2>/dev/null || echo 400)"
cur="$(cat /sys/class/backlight/$BL/brightness 2>/dev/null || echo 0)"
plancher=$(( max * 5 / 100 ))
case "${1:-}" in
  dim)
    [[ -f "$F" ]] && exit 0
    (( cur >= plancher )) || exit 0
    printf '%s' "$cur" > "$F"
    brightnessctl -d "$BL" set 1 >/dev/null 2>&1
    ;;
  restore)
    [[ -f "$F" ]] || exit 0
    v="$(cat "$F" 2>/dev/null)"; rm -f "$F"
    [[ "$v" =~ ^[0-9]+$ ]] && (( v >= plancher )) || v=$(( max / 2 ))
    brightnessctl -d "$BL" set "$v" >/dev/null 2>&1
    ;;
  *) echo "usage: $0 dim|restore" >&2; exit 2 ;;
esac
