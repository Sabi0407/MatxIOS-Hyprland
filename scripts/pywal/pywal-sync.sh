#!/bin/bash
set -euo pipefail

# Orchestrateur exécuté après un `wal` pour aligner tous les composants.
# Mode rapide: PYWAL_SYNC_FAST=1 (réduit les tâches pour accélérer l'application).

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pywal-common.sh
. "$SCRIPT_DIR/pywal-common.sh"

if pywal_source_colors; then
    pywal_sync_cache_dirs >/dev/null 2>&1 || true
fi

resolve_colors_ref() {
    local ref=""
    ref="$(pywal_locate_file "colors.sh" 2>/dev/null || true)"
    if [[ -n "$ref" ]]; then
        printf '%s\n' "$ref"
        return 0
    fi
    ref="$(pywal_locate_file "colors.json" 2>/dev/null || true)"
    if [[ -n "$ref" ]]; then
        printf '%s\n' "$ref"
        return 0
    fi
    return 1
}

get_mtime() {
    stat -c %Y "$1" 2>/dev/null || echo 0
}

run_with_timeout() {
    local timeout_s="${1:-0}"
    shift || true
    case "$timeout_s" in
        ''|*[!0-9]*) timeout_s=0 ;;
    esac
    if [ "$timeout_s" -gt 0 ] && command -v timeout >/dev/null 2>&1; then
        timeout --kill-after=2 "${timeout_s}s" "$@"
        return $?
    fi
    "$@"
}

file_is_fresh() {
    local file="$1"
    local ref_mtime="$2"
    [[ -f "$file" ]] || return 1
    local file_mtime
    file_mtime="$(get_mtime "$file")"
    [[ "$file_mtime" -ge "$ref_mtime" ]]
}

ensure_generated() {
    local output="$1"
    local script="$2"
    local ref_mtime="$3"
    if file_is_fresh "$output" "$ref_mtime"; then
        return 0
    fi
    local script_path="${SCRIPT_DIR}/${script}"
    if [[ -x "$script_path" ]]; then
        echo "[pywal-sync] regen ${script} (missing/outdated)"
        run_with_timeout "${PYWAL_SYNC_REFRESH_TIMEOUT:-20}" "$script_path" >/dev/null 2>&1 || failures+=("${script} (refresh)")
    fi
}

FAST_SYNC=0
case "${PYWAL_SYNC_FAST:-0}" in
    1|true|yes|on) FAST_SYNC=1 ;;
esac

if [ "$FAST_SYNC" -eq 1 ]; then
    TASKS=(
        # L'île en premier : appelée avec un délai global de 15 s
        # (wallpaper-manager.sh), elle était en dernier et souvent coupée
        # avant d'être atteinte → couleurs de l'île bloquées sur l'ancien fond.
        "generate-dynamique-island-colors.sh"
        "update-pywalfox.sh"
        "generate-mpv-colors.sh"
        "generate-kitty-colors.sh"
        "generate-hyprland-colors.sh"
        "generate-hyprlock-colors.sh"
        "generate-material-apps.sh"
        "generate-ui-style-files.sh"
        "walcord-sync.sh"
    )
else
    TASKS=(
        # L'île en premier : appelée avec un délai global de 15 s
        # (wallpaper-manager.sh), elle était en dernier et souvent coupée
        # avant d'être atteinte → couleurs de l'île bloquées sur l'ancien fond.
        "generate-dynamique-island-colors.sh"
        "update-pywalfox.sh"
        "generate-mpv-colors.sh"
        "walcord-sync.sh"
        "generate-kitty-colors.sh"
        "generate-hyprland-colors.sh"
        "generate-hyprlock-colors.sh"
        "generate-material-apps.sh"
        "generate-ui-style-files.sh"
    )
fi

failures=()
TASK_TIMEOUT="${PYWAL_SYNC_TASK_TIMEOUT:-35}"
if [ "$FAST_SYNC" -eq 1 ]; then
    TASK_TIMEOUT="${PYWAL_SYNC_TASK_TIMEOUT_FAST:-15}"
fi

for task in "${TASKS[@]}"; do
    task_path="${SCRIPT_DIR}/${task}"
    if [[ ! -x "$task_path" ]]; then
        pywal_warn "script ${task} introuvable ou non exécutable."
        failures+=("${task} (absent)")
        continue
    fi
    echo "[pywal-sync] ${task}"
    if ! run_with_timeout "$TASK_TIMEOUT" "$task_path"; then
        failures+=("${task}")
    fi
done

# Relancer les applis dépendantes des nouvelles couleurs
colors_ref="$(resolve_colors_ref 2>/dev/null || true)"
ref_mtime=0
if [[ -n "$colors_ref" ]]; then
    ref_mtime="$(get_mtime "$colors_ref")"
fi

ensure_generated "$HOME/.config/mpv/mpv-pywal.conf" "generate-mpv-colors.sh" "$ref_mtime"
ensure_generated "$HOME/.config/hypr/configs/runtime/pywal-colors.lua" "generate-hyprland-colors.sh" "$ref_mtime"
ensure_generated "$HOME/.config/hypr/colors/hyprlock-colors.conf" "generate-hyprlock-colors.sh" "$ref_mtime"
ensure_generated "$HOME/.config/kitty/colors.conf" "generate-kitty-colors.sh" "$ref_mtime"
ensure_generated "$HOME/.cache/dynamique-island/colors.json" "generate-dynamique-island-colors.sh" "$ref_mtime"


if (( ${#failures[@]} > 0 )); then
    echo "[pywal-sync] Attention : certains modules ont échoué :" >&2
    for item in "${failures[@]}"; do
        echo "  - ${item}" >&2
    done
    exit 1
fi
