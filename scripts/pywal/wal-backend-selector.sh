#!/bin/bash
set -euo pipefail

PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/usr/sbin:/bin:${PATH:-}"
TITLE="Sélection du backend Pywal"
LOG_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/pywal"
LOG_FILE="$LOG_DIR/wal-backend-selector.log"
WALLPAPER_MANAGER_SCRIPT="$HOME/.config/Scripts/wallpaper/wallpaper-manager.sh"
PYWAL_CACHE_DIR="${PYWAL_CACHE_DIR:-$HOME/.config/wal/cache}"
PYWAL_SYNC_SCRIPT="$HOME/.config/Scripts/pywal/pywal-sync.sh"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/pywal"
STATE_FILE="$STATE_DIR/backend"
CURRENT_FILE="$STATE_DIR/backend-current"
PROBE_DIR="$LOG_DIR/probe"

list_wal_backends() {
  wal --backend 2>/dev/null | sed -n 's/^ - //p'
}

backend_label() {
  local backend="$1"
  case "$backend" in
    average) printf 'average (alias haishoku)\n' ;;
    default) printf 'default (auto)\n' ;;
    wal) printf 'wal (pywal16)\n' ;;
    okthief|modern_colorthief|fast_colorthief|colorthief|colorz|haishoku) printf '%s\n' "$backend" ;;
    *) printf '%s\n' "$backend" ;;
  esac
}

normalize_backend_name() {
  local backend="${1:-}"
  case "$backend" in
    average) printf 'haishoku\n' ;;
    *) printf '%s\n' "$backend" ;;
  esac
}

backend_probe() {
  local backend="$1"
  local image="$2"
  local outdir="$3"

  mkdir -p "$outdir"

  local -a cmd=(wal --out-dir "$outdir" --cols16 -i "$image" -n -e -s -t -q)
  if [[ "$backend" != "default" ]]; then
    cmd+=(--backend "$backend")
  fi

  "${cmd[@]}" >/dev/null 2>&1
}

run_pywal_sync() {
  local script=""
  for script in \
    "$PYWAL_SYNC_SCRIPT" \
    "$HOME/.config/Scripts/pywal/pywal-sync.sh"; do
    if [[ -x "$script" ]]; then
      "$script" >/dev/null 2>&1 || true
      return 0
    fi
  done
  return 1
}

apply_static_backend_direct() {
  local backend="$1"
  local wallpaper="$2"
  local wal_bin=""

  wal_bin="$(command -v wal 2>/dev/null || true)"
  if [[ -z "$wal_bin" || ! -x "$wal_bin" ]]; then
    return 1
  fi
  if [[ -z "$wallpaper" || ! -f "$wallpaper" ]]; then
    return 1
  fi

  mkdir -p "$PYWAL_CACHE_DIR"
  local -a cmd=("$wal_bin" --out-dir "$PYWAL_CACHE_DIR" --cols16 -i "$wallpaper" -n -q -e -s -t)
  if [[ "$backend" != "default" ]]; then
    cmd+=(--backend "$backend")
  fi

  if ! "${cmd[@]}" >>"$LOG_FILE" 2>&1; then
    return 1
  fi

  run_pywal_sync || true
  return 0
}

apply_static_backend() {
  local backend="$1"
  local wallpaper="$2"

  if [[ -x "$WALLPAPER_MANAGER_SCRIPT" ]]; then
    if WAL_FORCE_BACKEND="$backend" WAL_STRICT_BACKEND=1 "$WALLPAPER_MANAGER_SCRIPT" --sync apply-path "$wallpaper" >>"$LOG_FILE" 2>&1; then
      return 0
    fi
  fi

  apply_static_backend_direct "$backend" "$wallpaper"
}

# Moteur « matugen » : pas un backend de wal, mais un thème généré depuis le
# schéma Material (wal-matugen.sh) puis appliqué par `wal --theme`.
MATUGEN_SCRIPT="$HOME/.config/Scripts/pywal/wal-matugen.sh"

apply_matugen() {
  local image="${1:-}"
  if [[ -z "$image" || ! -f "$image" ]]; then
    return 1
  fi
  [[ -x "$MATUGEN_SCRIPT" ]] || return 1
  "$MATUGEN_SCRIPT" "$image" "$PYWAL_CACHE_DIR" >>"$LOG_FILE" 2>&1 || return 1
  run_pywal_sync || true
  return 0
}

fail_msg() {
  notify-send -a "Pywal" "Pywal" "$1" -u critical -i dialog-error -t 2600 >/dev/null 2>&1 || true
}

is_valid_backend() {
  local backend="$1"
  [[ "$backend" == "wal" ]] && return 0
  local b
  for b in "${WAL_BACKENDS[@]:-}"; do
    [[ "$b" == "$backend" ]] && return 0
  done
  return 1
}

save_backend_state() {
  local backend="$1"
  if ! is_valid_backend "$backend"; then
    return 1
  fi
  mkdir -p "$STATE_DIR"
  printf '%s\n' "$backend" > "$STATE_FILE"
}

save_backend_current() {
  local backend="$1"
  mkdir -p "$STATE_DIR"
  printf '%s\n' "$backend" > "$CURRENT_FILE"
}

get_current_wallpaper() {
  local path=""
  local wall_cmd=""
  # Fond affiché par l'île (WallpaperLayer.qml remplace awww) : chemin gardé par wallpaper.sh.
  path="$(head -n 1 "${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper" 2>/dev/null)"
  if [[ -n "$path" && -f "$path" ]]; then
    printf '%s\n' "$path"
    return 0
  fi
  path=""
  if command -v swww >/dev/null 2>&1; then
    wall_cmd="swww"
  elif command -v awww >/dev/null 2>&1; then
    wall_cmd="awww"
  fi
  if [[ -n "$wall_cmd" ]]; then
    path="$("$wall_cmd" query 2>/dev/null | awk -F'image: ' 'NF>1 {print $2; exit}')"
    path="${path%%' ('*}"
    path="${path#file://}"
  fi
  if [[ -n "$path" && -f "$path" ]]; then
    printf '%s\n' "$path"
    return 0
  fi
  return 1
}

get_test_image() {
  local current=""
  current="$(get_current_wallpaper || true)"
  if [[ -n "$current" && -f "$current" ]]; then
    printf '%s\n' "$current"
    return 0
  fi
  local last="$HOME/.config/dernier_wallpaper.txt"
  if [[ -s "$last" ]]; then
    current="$(head -n 1 "$last" 2>/dev/null || true)"
    current="${current#file://}"
    if [[ -n "$current" && -f "$current" ]]; then
      printf '%s\n' "$current"
      return 0
    fi
  fi
  return 1
}

build_choices() {
  local image="${1:-}"
  local probe_root="${2:-$PROBE_DIR}"
  local -a choices=()
  local -a fallback_choices=()

  local backend
  for backend in "${WAL_BACKENDS[@]:-}"; do
    [[ -n "$backend" ]] || continue
    fallback_choices+=("$backend")
    if [[ -z "$image" || ! -f "$image" ]]; then
      choices+=("$backend")
      continue
    fi
    if backend_probe "$backend" "$image" "$probe_root/$backend"; then
      choices+=("$backend")
    fi
  done

  if [[ ${#choices[@]} -eq 0 ]]; then
    choices=("${fallback_choices[@]}")
  fi

  printf '%s\n' "${choices[@]}"
}

if [[ -z "${1:-}" ]]; then
  fail_msg "Choisis le moteur dans Réglages › Apparence (ou passe son nom en argument)."
  exit 1
fi

if ! command -v wal >/dev/null 2>&1; then
  fail_msg "La commande wal est introuvable (PATH incomplet ?)"
  exit 1
fi

mkdir -p "$LOG_DIR"
mkdir -p "$PROBE_DIR"

mapfile -t WAL_BACKENDS < <(list_wal_backends || true)
TEST_IMAGE="$(get_test_image || true)"
mapfile -t CHOICES < <(build_choices "${TEST_IMAGE:-}" "$PROBE_DIR")
if command -v matugen >/dev/null 2>&1 && [[ -x "$MATUGEN_SCRIPT" ]]; then
  CHOICES+=("matugen")
fi
if [[ ${#CHOICES[@]} -eq 0 ]]; then
  fail_msg "Aucun backend Pywal détecté."
  exit 1
fi

# Choix imposé depuis l'extérieur (Réglages › Apparence de l'île).
CHOICE="$1"
found=0
[[ "$CHOICE" == "matugen" ]] && found=1
for b in "${CHOICES[@]}"; do
  [[ "$b" == "$CHOICE" ]] && found=1 && break
done
if [[ "$found" -ne 1 ]]; then
  fail_msg "Backend indisponible sur l'image courante : $CHOICE"
  exit 1
fi
if [[ -z "${CHOICE:-}" ]]; then
  exit 0
fi


if [[ "$CHOICE" == "matugen" ]]; then
  MATUGEN_IMAGE="${TEST_IMAGE:-}"
  if [[ -z "$MATUGEN_IMAGE" || ! -f "$MATUGEN_IMAGE" ]]; then
    fail_msg "Aucune image de fond à analyser pour matugen."
    exit 1
  fi
  if ! apply_matugen "$MATUGEN_IMAGE"; then
    fail_msg "Echec du moteur matugen. Voir $LOG_FILE"
    exit 1
  fi
  mkdir -p "$STATE_DIR"
  printf '%s\n' "matugen" > "$STATE_FILE"
  save_backend_current "matugen" || true
  exit 0
fi

EFFECTIVE_BACKEND="$CHOICE"
if [[ "$CHOICE" == "average" ]]; then
  EFFECTIVE_BACKEND="haishoku"
fi
STATE_BACKEND="$EFFECTIVE_BACKEND"

if ! is_valid_backend "$EFFECTIVE_BACKEND"; then
  fail_msg "Backend indisponible : $CHOICE"
  exit 1
fi

if [[ -n "${TEST_IMAGE:-}" && -f "$TEST_IMAGE" ]]; then
  if ! backend_probe "$EFFECTIVE_BACKEND" "$TEST_IMAGE" "$PROBE_DIR/selected"; then
    fail_msg "Backend indisponible sur l'image courante : $CHOICE"
    exit 1
  fi
fi

WALL_FILE="$HOME/.config/dernier_wallpaper.txt"
CURRENT_WALLPAPER="$(get_current_wallpaper || true)"
if [[ -n "$CURRENT_WALLPAPER" ]]; then
  printf '%s\n' "$CURRENT_WALLPAPER" > "$WALL_FILE"
fi
if [[ ! -s "$WALL_FILE" ]]; then
  fail_msg "Aucun wallpaper récent à réappliquer."
  exit 1
fi
CURRENT_WALLPAPER=$(<"$WALL_FILE")
if [[ ! -f "$CURRENT_WALLPAPER" ]]; then
  fail_msg "Le fond actuel est introuvable : $CURRENT_WALLPAPER"
  exit 1
fi

if ! apply_static_backend "$EFFECTIVE_BACKEND" "$CURRENT_WALLPAPER"; then
  fail_msg "Echec de l'application du backend $CHOICE. Voir $LOG_FILE"
  exit 1
fi
if ! save_backend_state "$STATE_BACKEND"; then
  notify-send -a "Pywal" "Pywal" "Impossible de sauvegarder le backend ($STATE_FILE)" -i preferences-desktop-theme || true
fi
save_backend_current "$STATE_BACKEND" || true
