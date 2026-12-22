#!/usr/bin/env bash
set -euo pipefail

PROFILE="${1:-toggle}"
STATE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/hypr"
STATE_FILE="$STATE_DIR/perf-profile.state"

mkdir -p "$STATE_DIR"

notify() {
  local title="$1"
  local msg="$2"
  if command -v notify-send >/dev/null 2>&1; then
    notify-send -a "Hyprland" -i video-display "$title" "$msg" -t 1800 >/dev/null 2>&1 || true
  fi
}

apply_kw() {
  # « a:b:c » + valeur → hl.config({ a = { b = { c = valeur } } }) : `hyprctl keyword` n'existe plus avec la config Lua.
  local key="$1" value="$2" lua="" tail="" i
  local -a parts
  IFS=':' read -ra parts <<< "$key"
  for ((i = 0; i < ${#parts[@]} - 1; i++)); do lua+="${parts[i]} = { "; tail+=" }"; done
  lua+="${parts[-1]} = ${value}${tail}"
  hyprctl eval "hl.config({ ${lua} })" >/dev/null 2>&1 || true
}

apply_battery() {
  apply_kw animations:enabled 0
  apply_kw decoration:blur:enabled false
  apply_kw decoration:blur:passes 1
  apply_kw decoration:blur:size 5
  apply_kw general:gaps_in 3
  apply_kw general:gaps_out 6
  apply_kw general:border_size 2
  printf 'battery\n' > "$STATE_FILE"
  notify "Profil Hyprland" "Mode batterie activé"
}

apply_desk() {
  # Profil « bureau » = la configuration telle qu'écrite (look.lua, Réglages) : on la recharge au lieu de réappliquer des
  # valeurs figées ici (flou 7, bordure 3…) qui ne correspondaient plus à la config (flou 14, bordure 2).
  printf 'desk\n' > "$STATE_FILE"
  "$HOME/.config/Scripts/hypr/hypr-safe-reload.sh" reload >/dev/null 2>&1 || true
  notify "Profil Hyprland" "Mode bureau activé"
}

current_profile() {
  if [[ -f "$STATE_FILE" ]]; then
    cat "$STATE_FILE" 2>/dev/null || true
    return 0
  fi
  printf 'desk\n'
}

toggle_profile() {
  case "$(current_profile)" in
    battery) apply_desk ;;
    *) apply_battery ;;
  esac
}

print_status() {
  local p
  p="$(current_profile)"
  printf 'profile=%s\n' "${p:-desk}"
}

case "$PROFILE" in
  battery) apply_battery ;;
  desk|performance) apply_desk ;;
  toggle) toggle_profile ;;
  restore)
    # Au démarrage la configuration est déjà chargée : seul le profil batterie est à remettre.
    case "$(current_profile)" in
      battery) apply_battery ;;
      *) ;;
    esac
    ;;
  status) print_status ;;
  *)
    echo "Usage: $0 {battery|desk|toggle|restore|status}" >&2
    exit 1
    ;;
esac
