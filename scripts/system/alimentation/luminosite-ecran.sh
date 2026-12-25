#!/usr/bin/env bash
# luminosite-ecran.sh up|down — luminosité de l'écran où se trouve le curseur.
#   Portable (eDP-1) : brightnessctl (l'OSD de l'île suit le rétroéclairage tout seul).
#   Écran externe    : DDC/CI avec ddcutil (VCP 0x10), message dans l'OSD de l'île. Sans ddcutil ou si l'écran ne répond pas,
#                      on retombe sur le portable : les touches ne deviennent jamais muettes.
# Pas de 5 % ; un seul appel à la fois (touches répétées : les suivants sont ignorés tant que l'écran n'a pas répondu).
set -u
sens="${1:-up}"
case "$sens" in up) signe="+" ;; down) signe="-" ;; *) echo "usage: $0 up|down" >&2; exit 2 ;; esac
PAS=5
portable() { brightnessctl set "${PAS}%${signe}" >/dev/null 2>&1; }

# Écran sous le curseur (nom Hyprland).
mon=""
if command -v jq >/dev/null 2>&1; then
  pos="$(hyprctl cursorpos 2>/dev/null)"; x="${pos%%,*}"; y="${pos##*, }"
  if [[ "$x" =~ ^-?[0-9]+$ && "$y" =~ ^-?[0-9]+$ ]]; then
    mon="$(hyprctl -j monitors 2>/dev/null | jq -r --argjson x "$x" --argjson y "$y" \
      '[.[] | select(.x <= $x and $x < (.x + (.width / .scale)) and .y <= $y and $y < (.y + (.height / .scale)))][0].name // empty')"
  fi
fi

if [[ -z "$mon" || "$mon" == "eDP-1" ]] || ! command -v ddcutil >/dev/null 2>&1; then portable; exit 0; fi

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/luminosite-ecran.lock"
flock -n 9 || exit 0
lecture="$(ddcutil getvcp 10 --brief 2>/dev/null)" || { portable; exit 0; }
# Sortie : « VCP 10 C <actuel> <max> »
read -r _ _ _ cur max <<<"$lecture"
[[ "$cur" =~ ^[0-9]+$ && "$max" =~ ^[0-9]+$ && "$max" -gt 0 ]] || { portable; exit 0; }
pas=$(( max * PAS / 100 )); [[ $pas -ge 1 ]] || pas=1
if [[ "$signe" == "+" ]]; then new=$(( cur + pas )); else new=$(( cur - pas )); fi
(( new > max )) && new=$max
(( new < 0 )) && new=0
ddcutil setvcp 10 "$new" --noverify >/dev/null 2>&1 || { portable; exit 0; }
pct=$(( new * 100 / max ))
qs -p "$HOME/.config/quickshell/dynamique-island" ipc call dynamique-island osdMsg "$mon" "sun" "Luminosité ${pct} %" >/dev/null 2>&1 || true
