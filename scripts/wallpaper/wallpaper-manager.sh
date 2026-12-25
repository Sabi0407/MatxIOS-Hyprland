#!/bin/bash

# Configuration
PYWAL_CACHE_DIR="${PYWAL_CACHE_DIR:-$HOME/.config/wal/cache}"
export PYWAL_CACHE_DIR
mkdir -p "$PYWAL_CACHE_DIR"
PYWAL_BACKEND_STATE_FILE="${PYWAL_BACKEND_STATE_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/pywal/backend}"

WALLPAPER_DIR="$HOME/Images/wallpapers"
LAST_WALLPAPER_FILE="$HOME/.config/dernier_wallpaper.txt"
SCRIPTS_DIR="$HOME/.config/Scripts"
PYWAL_WRAPPERS_DIR="$SCRIPTS_DIR/wrappers/pywal"
PYWAL_SCRIPTS_DIR="$SCRIPTS_DIR/pywal"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/wallpaper-manager"
WALLPAPER_CACHE_FILE="$CACHE_DIR/wallpapers.list"
WALLPAPER_HASH_MAP_FILE="$CACHE_DIR/wallpapers.map"
WALLPAPER_CACHE_TTL="${WALLPAPER_CACHE_TTL:-600}"
LOCK_WALLPAPER_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/hyprlock"
LOCK_WALLPAPER_LINK="$LOCK_WALLPAPER_DIR/current-wallpaper"
LOCK_WALLPAPER_HINT_FILE="$LOCK_WALLPAPER_DIR/current-wallpaper.path"
NORMALIZED_DIR="$CACHE_DIR/normalized"
THEME_UPDATE_LOCK="$CACHE_DIR/theme-update.run.lock"
THEME_UPDATE_LATEST="$CACHE_DIR/theme-update.latest"
THEME_UPDATE_DEBOUNCE="${THEME_UPDATE_DEBOUNCE:-0.05}"
THEME_UPDATE_LOG="$CACHE_DIR/theme-update.log"
THEME_APPLIED_WALLPAPER_FILE="$CACHE_DIR/theme-applied-wallpaper"
SCRIPT_SELF="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/$(basename "${BASH_SOURCE[0]}")"
WALLPAPER_NOTIFY="${WALLPAPER_NOTIFY:-0}"   # 1 = notifier chaque changement
case "${WALLPAPER_ASYNC:-0}" in
    1|true|yes|on) ASYNC_UPDATES=1 ;;
    *) ASYNC_UPDATES=0 ;;
esac
ASYNC_OVERRIDE=0
if [[ -n "${WALLPAPER_ASYNC+x}" ]]; then
    ASYNC_OVERRIDE=1
fi
case "${WALLPAPER_FAST_TRANSITION:-0}" in
    1|true|yes|on) FAST_TRANSITION=1 ;;
    *) FAST_TRANSITION=0 ;;
esac
FAST_TRANSITION_OVERRIDE=0
if [[ -n "${WALLPAPER_FAST_TRANSITION+x}" ]]; then
    FAST_TRANSITION_OVERRIDE=1
fi
FAST_THEME_MINIMAL_OVERRIDE=0
if [[ -n "${WALLPAPER_FAST_THEME_MINIMAL+x}" ]]; then
    FAST_THEME_MINIMAL_OVERRIDE=1
fi
case "${WALLPAPER_FAST_THEME_MINIMAL:-}" in
    1|true|yes|on) FAST_THEME_MINIMAL=1 ;;
    0|false|no|off) FAST_THEME_MINIMAL=0 ;;
    *) FAST_THEME_MINIMAL=0 ;;
esac

flag_enabled() {
    case "${1:-0}" in
        1|true|yes|on|enable|enabled) return 0 ;;
        *) return 1 ;;
    esac
}

WAL_BACKEND_PRIORITY=(haishoku wal colorthief)
declare -A WALLPAPER_HASH_MAP=()
declare -A BACKEND_AVAILABLE_CACHE=()
declare -a WAL_LISTED_BACKENDS=()
WALLPAPER_HASH_MAP_LOADED=0
WAL_LISTED_BACKENDS_LOADED=0
WAL_BIN="${WAL_BIN:-}"
DEFAULT_STABLE_BACKEND="${WAL_DEFAULT_BACKEND:-haishoku}"
WAL_FAST_BACKEND="${WAL_FAST_BACKEND:-$DEFAULT_STABLE_BACKEND}"
WAL_FAST_ARGS="${WAL_FAST_ARGS:--q -e -s -t}"
WAL_SAMPLE_SIZE="${WAL_SAMPLE_SIZE:-512}"
PYWAL_EFFECTIVE_BACKEND=""
WALLPAPER_CMD=""
WALLPAPER_DAEMON=""


    

expand_path() {
    python - "$1" <<'PY'
import os
import sys

raw = sys.argv[1]
expanded = os.path.expandvars(os.path.expanduser(raw))
print(expanded)
PY
}

use_wal_sample() {
    local mode="${WAL_SAMPLE_MODE:-auto}"
    case "$mode" in
        1|true|yes|on|always) return 0 ;;
        0|false|no|off|never) return 1 ;;
    esac
    if [ "${FAST_TRANSITION:-0}" -eq 1 ] || [ "${ASYNC_UPDATES:-0}" -eq 1 ] || [ "${FAST_THEME_MINIMAL:-0}" -eq 1 ]; then
        return 0
    fi
    return 1
}

wal_sample_source() {
    local path="$1"
    local size="${WAL_SAMPLE_SIZE:-512}"
    if ! command -v magick >/dev/null 2>&1; then
        printf '%s\n' "$path"
        return 0
    fi
    case "$size" in
        ''|*[!0-9]*) size=512 ;;
    esac
    if [ "$size" -le 0 ]; then
        printf '%s\n' "$path"
        return 0
    fi
    ensure_cache_dir
    local mtime key out
    mtime=$(stat -c %Y "$path" 2>/dev/null || echo 0)
    key=$(printf '%s|%s|%s' "$path" "$mtime" "$size" | cksum | awk '{print $1}')
    out="$CACHE_DIR/pywal-samples/${key}.png"
    if [ -f "$out" ]; then
        printf '%s\n' "$out"
        return 0
    fi
    mkdir -p "$CACHE_DIR/pywal-samples"
    if magick "$path" -auto-orient -strip -resize "${size}x${size}>" -colorspace sRGB "$out" 2>/dev/null; then
        printf '%s\n' "$out"
        return 0
    fi
    printf '%s\n' "$path"
    return 0
}

ensure_hyprland_env() {
    if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
        return 0
    fi
    local runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    local sig=""
    if [[ -d "$runtime_dir/hypr" ]]; then
        sig="$(ls -1 "$runtime_dir/hypr" 2>/dev/null | head -n 1 || true)"
    fi
    if [[ -n "$sig" ]]; then
        export HYPRLAND_INSTANCE_SIGNATURE="$sig"
        export XDG_RUNTIME_DIR="$runtime_dir"
    fi
}

ensure_hyprland_env

detect_wallpaper_engine() {
    if command -v swww >/dev/null 2>&1 && command -v swww-daemon >/dev/null 2>&1; then
        WALLPAPER_CMD="swww"
        WALLPAPER_DAEMON="swww-daemon"
        return 0
    fi
    if command -v awww >/dev/null 2>&1 && command -v awww-daemon >/dev/null 2>&1; then
        WALLPAPER_CMD="awww"
        WALLPAPER_DAEMON="awww-daemon"
        return 0
    fi
    WALLPAPER_CMD=""
    WALLPAPER_DAEMON=""
    return 1
}

ensure_cache_dir() {
    mkdir -p "$CACHE_DIR"
}

sync_hyprlock_wallpaper() {
    local path="$1"
    [ -f "$path" ] || return 0
    mkdir -p "$LOCK_WALLPAPER_DIR"
    ln -sfn "$path" "$LOCK_WALLPAPER_LINK" 2>/dev/null || true
    printf '%s\n' "$path" > "$LOCK_WALLPAPER_HINT_FILE"
}

pywal_source_marker_field() {
    local file="$1"
    local key="$2"
    awk -F= -v wanted="$key" '$1 == wanted { sub(/^[^=]*=/, ""); print; exit }' "$file" 2>/dev/null
}

record_pywal_source() {
    local mode="${1:-}"
    local source="${2:-}"
    local derived="${3:-}"
    [[ -n "$mode" && -n "$source" ]] || return 1

    local -A seen=()
    local dir marker
    for dir in "$PYWAL_CACHE_DIR" "$HOME/.config/wal/cache" "$HOME/.cache/wal"; do
        [[ -n "$dir" ]] || continue
        if [[ -n "${seen[$dir]+x}" ]]; then
            continue
        fi
        seen["$dir"]=1
        mkdir -p "$dir"
        marker="$dir/wallpaper-source"
        {
            printf 'mode=%s\n' "$mode"
            printf 'source=%s\n' "$source"
            if [[ -n "$derived" ]]; then
                printf 'derived=%s\n' "$derived"
            fi
        } > "$marker"
    done
}

pywal_source_matches() {
    local expected_mode="${1:-}"
    local expected_source="${2:-}"
    [[ -n "$expected_mode" && -n "$expected_source" ]] || return 1

    local -A seen=()
    local dir marker mode source
    for dir in "$PYWAL_CACHE_DIR" "$HOME/.config/wal/cache" "$HOME/.cache/wal"; do
        [[ -n "$dir" ]] || continue
        if [[ -n "${seen[$dir]+x}" ]]; then
            continue
        fi
        seen["$dir"]=1
        marker="$dir/wallpaper-source"
        [[ -f "$marker" ]] || continue
        mode="$(pywal_source_marker_field "$marker" "mode")"
        source="$(pywal_source_marker_field "$marker" "source")"
        if [[ "$mode" == "$expected_mode" && "$source" == "$expected_source" ]]; then
            return 0
        fi
    done
    return 1
}

normalize_backend_choice() {
    local backend="${1:-}"
    case "$backend" in
        average) printf 'haishoku\n' ;;
        default|'') printf '%s\n' "$DEFAULT_STABLE_BACKEND" ;;
        *) printf '%s\n' "$backend" ;;
    esac
}

DEFAULT_STABLE_BACKEND="$(normalize_backend_choice "$DEFAULT_STABLE_BACKEND")"
WAL_FAST_BACKEND="$(normalize_backend_choice "$WAL_FAST_BACKEND")"

run_pywal_task() {
    local task="$1"
    shift || true
    local task_path=""
    task_path="$(locate_pywal_task "$task" 2>/dev/null || true)"
    if [[ -z "$task_path" ]]; then
        return 127
    fi
    "$task_path" "$@"
}

has_pywal_task() {
    local task="$1"
    locate_pywal_task "$task" >/dev/null 2>&1
}

locate_pywal_task() {
    local task="$1"
    local candidate=""
    local base=""
    for base in "$PYWAL_WRAPPERS_DIR" "$PYWAL_SCRIPTS_DIR" "$SCRIPTS_DIR"; do
        candidate="$base/$task.sh"
        if [[ -x "$candidate" ]]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

run_command_with_timeout() {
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

run_pywal_task_with_timeout() {
    local task="$1"
    local timeout_s="${2:-0}"
    shift 2 || true
    local task_path=""
    task_path="$(locate_pywal_task "$task" 2>/dev/null || true)"
    if [[ -z "$task_path" ]]; then
        return 127
    fi
    run_command_with_timeout "$timeout_s" "$task_path" "$@"
}

pywal_colors_hash() {
    local file=""
    if [ -f "$PYWAL_CACHE_DIR/colors.json" ]; then
        file="$PYWAL_CACHE_DIR/colors.json"
    elif [ -f "$PYWAL_CACHE_DIR/colors.sh" ]; then
        file="$PYWAL_CACHE_DIR/colors.sh"
    elif [ -f "$HOME/.cache/wal/colors.json" ]; then
        file="$HOME/.cache/wal/colors.json"
    elif [ -f "$HOME/.cache/wal/colors.sh" ]; then
        file="$HOME/.cache/wal/colors.sh"
    fi
    if [ -n "$file" ]; then
        sha256sum "$file" | awk '{print $1}'
    fi
}

resolve_wal_binary() {
    if [ -n "$WAL_BIN" ] && [ -x "$WAL_BIN" ]; then
        return 0
    fi
    if command -v wal >/dev/null 2>&1; then
        WAL_BIN=$(command -v wal)
        return 0
    fi
    local candidate
    for candidate in "$HOME/.local/bin/wal" /usr/local/bin/wal /usr/bin/wal /usr/sbin/wal; do
        if [ -x "$candidate" ]; then
            WAL_BIN="$candidate"
            return 0
        fi
    done
    WAL_BIN=""
    return 1
}

load_wal_backends() {
    if [ "$WAL_LISTED_BACKENDS_LOADED" -eq 1 ]; then
        return 0
    fi
    WAL_LISTED_BACKENDS_LOADED=1
    WAL_LISTED_BACKENDS=()
    if ! resolve_wal_binary; then
        return 1
    fi
    local backend=""
    while IFS= read -r backend; do
        [ -n "$backend" ] || continue
        WAL_LISTED_BACKENDS+=("$backend")
    done < <("$WAL_BIN" --backend 2>/dev/null | sed -n 's/^ - //p')
    return 0
}

build_wallpaper_hash_map() {
    local src_file="${1:-$WALLPAPER_CACHE_FILE}"
    if [ ! -s "$src_file" ]; then
        return 1
    fi
    local tmp
    tmp=$(mktemp "$CACHE_DIR/wallpapers.map.XXXXXX") || return 1
    if ! python - "$src_file" >"$tmp" <<'PY'
import hashlib
import os
import sys

src = sys.argv[1]
seen = set()
with open(src, "r", encoding="utf-8") as handle:
    for line in handle:
        path = line.strip()
        if not path:
            continue
        real = os.path.realpath(path)
        digest = hashlib.md5(real.encode("utf-8"), usedforsecurity=False).hexdigest()
        if digest in seen:
            continue
        seen.add(digest)
        print(f"{digest}\t{path}")
PY
    then
        rm -f "$tmp"
        return 1
    fi
    mv "$tmp" "$WALLPAPER_HASH_MAP_FILE"
}

load_wallpaper_hash_map() {
    if [ "$WALLPAPER_HASH_MAP_LOADED" -eq 1 ]; then
        return 0
    fi
    WALLPAPER_HASH_MAP_LOADED=1
    if [ ! -s "$WALLPAPER_HASH_MAP_FILE" ] && [ -s "$WALLPAPER_CACHE_FILE" ]; then
        build_wallpaper_hash_map "$WALLPAPER_CACHE_FILE" >/dev/null 2>&1 || true
    fi
    if [ ! -s "$WALLPAPER_HASH_MAP_FILE" ]; then
        return 0
    fi
    while IFS=$'\t' read -r digest path; do
        if [ -n "$digest" ] && [ -n "$path" ]; then
            WALLPAPER_HASH_MAP["$digest"]="$path"
        fi
    done < "$WALLPAPER_HASH_MAP_FILE"
}

lookup_wallpaper_hash() {
    local digest="$1"
    load_wallpaper_hash_map
    if [[ -n "${WALLPAPER_HASH_MAP[$digest]:-}" ]]; then
        printf '%s\n' "${WALLPAPER_HASH_MAP[$digest]}"
        return 0
    fi
    return 1
}

needs_baseline_jpeg() {
    local path="$1"
    local lower="${path##*.}"
    lower="${lower,,}"
    if [[ "$lower" != "jpg" && "$lower" != "jpeg" ]]; then
        return 1
    fi
    if ! command -v magick >/dev/null 2>&1; then
        return 1
    fi
    local interlace
    interlace=$(magick identify -format '%[interlace]' "$path" 2>/dev/null || true)
    [[ "$interlace" == "JPEG" ]]
}

normalize_wallpaper_for_swww() {
    local path="$1"
    if ! needs_baseline_jpeg "$path"; then
        printf '%s\n' "$path"
        return
    fi
    mkdir -p "$NORMALIZED_DIR"
    local hash
    hash=$(printf '%s' "$path" | cksum | awk '{print $1}')
    local out="$NORMALIZED_DIR/${hash}.jpg"
    if [ -f "$out" ] && [ "$out" -nt "$path" ]; then
        printf '%s\n' "$out"
        return
    fi
    if magick "$path" -strip -interlace none -quality 95 "$out" 2>/dev/null; then
        printf '%s\n' "$out"
        return
    fi
    printf '%s\n' "$path"
}

wallpaper_cache_is_outdated() {
    if [ ! -s "$WALLPAPER_CACHE_FILE" ]; then
        return 0
    fi
    local ttl="$WALLPAPER_CACHE_TTL"
    case "$ttl" in
        ''|*[!0-9]*) ttl=0 ;;
    esac
    if [ "$ttl" -le 0 ]; then
        return 0
    fi
    local last_update
    last_update=$(stat -c %Y "$WALLPAPER_CACHE_FILE" 2>/dev/null || echo 0)
    local now
    now=$(date +%s)
    if [ "$last_update" -eq 0 ]; then
        return 0
    fi
    (( now - last_update >= ttl ))
}

build_wallpaper_cache() {
    ensure_cache_dir
    if [ ! -d "$WALLPAPER_DIR" ]; then
        echo "[wallpaper-manager] Dossier wallpapers introuvable: $WALLPAPER_DIR" >&2
        return 1
    fi
    local tmp
    tmp=$(mktemp "$CACHE_DIR/wallpapers.XXXXXX") || return 1
    if ! find "$WALLPAPER_DIR" -type f \
        \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
        -printf '%T@|%p\n' 2>/dev/null | sort -nr -t'|' -k1,1 | cut -d'|' -f2- >"$tmp"; then
        rm -f "$tmp"
        return 1
    fi
    mv "$tmp" "$WALLPAPER_CACHE_FILE"
    build_wallpaper_hash_map "$WALLPAPER_CACHE_FILE" >/dev/null 2>&1 || true
}

ensure_wallpaper_cache_ready() {
    ensure_cache_dir
    if [ ! -s "$WALLPAPER_CACHE_FILE" ]; then
        build_wallpaper_cache
        return
    fi
    if wallpaper_cache_is_outdated; then
        (build_wallpaper_cache >/dev/null 2>&1) &
    fi
    return 0
}

load_saved_backend() {
    local backend=""
    if [ -f "$PYWAL_BACKEND_STATE_FILE" ]; then
        backend=$(head -n 1 "$PYWAL_BACKEND_STATE_FILE" 2>/dev/null || true)
    fi
    if [[ -z "$backend" ]]; then
        return 1
    fi
    backend="$(normalize_backend_choice "$backend")"
    if [[ -n "$backend" ]]; then
        printf '%s\n' "$backend"
        return 0
    fi
    return 1
}

backend_available() {
    local backend="$1"
    [[ "$backend" == "default" ]] && return 0
    [[ "$backend" == "average" ]] && backend="haishoku"
    if [[ -n "${BACKEND_AVAILABLE_CACHE[$backend]+x}" ]]; then
        [[ "${BACKEND_AVAILABLE_CACHE[$backend]}" -eq 1 ]]
        return
    fi
    if load_wal_backends; then
        local listed=""
        for listed in "${WAL_LISTED_BACKENDS[@]:-}"; do
            if [[ "$listed" == "$backend" ]]; then
                BACKEND_AVAILABLE_CACHE["$backend"]=1
                return 0
            fi
        done
    fi
    BACKEND_AVAILABLE_CACHE["$backend"]=0
    return 1
}

generate_palette_with_backend() {
    local backend="$1"
    local wallpaper="$2"
    if ! resolve_wal_binary; then
        echo "[wallpaper-manager] wal introuvable (PATH incomplet ?)." >&2
        return 1
    fi
    local wal_input="$wallpaper"
    if use_wal_sample; then
        wal_input="$(wal_sample_source "$wallpaper")"
    fi
    local cmd=("$WAL_BIN" --out-dir "$PYWAL_CACHE_DIR" --cols16 -i "$wal_input" -n)
    if [ "$FAST_TRANSITION" -eq 1 ] || [ "$ASYNC_UPDATES" -eq 1 ]; then
        local extra=()
        # shellcheck disable=SC2206
        extra=($WAL_FAST_ARGS)
        if [ ${#extra[@]} -gt 0 ]; then
            cmd+=("${extra[@]}")
        fi
    fi
    if [[ "$backend" != "default" ]]; then
        cmd+=(--backend "$backend")
    fi
    local wal_timeout="${WAL_GENERATE_TIMEOUT:-}"
    if [[ -z "$wal_timeout" ]]; then
        if [ "$FAST_TRANSITION" -eq 1 ] || [ "$ASYNC_UPDATES" -eq 1 ]; then
            wal_timeout="${WAL_GENERATE_TIMEOUT_FAST:-12}"
        else
            wal_timeout="${WAL_GENERATE_TIMEOUT_NORMAL:-30}"
        fi
    fi
    run_command_with_timeout "$wal_timeout" "${cmd[@]}"
}
generate_dynamic_palette() {
    local wallpaper="$1"
    local backend
    local forced_backend="${WAL_FORCE_BACKEND:-}"
    local ignore_saved="${WAL_IGNORE_SAVED_BACKEND:-0}"
    local strict_backend="${WAL_STRICT_BACKEND:-0}"
    case "$ignore_saved" in
        1|true|yes|on) ignore_saved=1 ;;
        *) ignore_saved=0 ;;
    esac
    case "$strict_backend" in
        1|true|yes|on) strict_backend=1 ;;
        *) strict_backend=0 ;;
    esac
    if [[ -n "$forced_backend" ]]; then
        forced_backend="$(normalize_backend_choice "$forced_backend")"
    fi
    if [[ "$forced_backend" == "average" ]]; then
        forced_backend="haishoku"
    fi
    if [[ -z "$forced_backend" && "$ignore_saved" -eq 0 ]]; then
        forced_backend="$(load_saved_backend 2>/dev/null || true)"
    fi
    if [[ "$forced_backend" == "average" ]]; then
        forced_backend="haishoku"
    fi
    if [[ -z "$forced_backend" ]] && [[ -n "$WAL_FAST_BACKEND" ]] && { [ "$FAST_TRANSITION" -eq 1 ] || [ "$ASYNC_UPDATES" -eq 1 ]; }; then
        if backend_available "$WAL_FAST_BACKEND"; then
            if generate_palette_with_backend "$WAL_FAST_BACKEND" "$wallpaper"; then
                PYWAL_EFFECTIVE_BACKEND="$WAL_FAST_BACKEND"
                echo "[wallpaper-manager] Palette générée avec backend rapide ${WAL_FAST_BACKEND}" >&2
                return 0
            fi
        fi
    fi
    if [[ -z "$forced_backend" ]]; then
        forced_backend="$DEFAULT_STABLE_BACKEND"
    fi
    if [[ -n "$forced_backend" ]]; then
        if backend_available "$forced_backend"; then
            if generate_palette_with_backend "$forced_backend" "$wallpaper"; then
                PYWAL_EFFECTIVE_BACKEND="$forced_backend"
                echo "[wallpaper-manager] Palette générée avec backend forcé ${forced_backend}" >&2
                return 0
            fi
            echo "[wallpaper-manager] Échec du backend forcé ${forced_backend}." >&2
        else
            echo "[wallpaper-manager] Backend forcé ${forced_backend} indisponible." >&2
        fi
        if [ "$strict_backend" -eq 1 ]; then
            return 1
        fi
        echo "[wallpaper-manager] Retour à la priorité." >&2
    fi
    for backend in "${WAL_BACKEND_PRIORITY[@]}"; do
        if ! backend_available "$backend"; then
            continue
        fi
        if generate_palette_with_backend "$backend" "$wallpaper"; then
            PYWAL_EFFECTIVE_BACKEND="$backend"
            echo "[wallpaper-manager] Palette générée avec backend ${backend}" >&2
            return 0
        fi
    done
    echo "[wallpaper-manager] Aucun backend Pywal n'a fonctionné." >&2
    return 1
}

refresh_stale_palette() {
    local wallpaper_path="$1"
    local before_hash="$2"
    local current_hash="$3"

    if [[ -z "$before_hash" || -z "$current_hash" || "$before_hash" != "$current_hash" ]]; then
        return 0
    fi

    local backend="${PYWAL_EFFECTIVE_BACKEND:-$DEFAULT_STABLE_BACKEND}"
    if [[ -z "$backend" || "$backend" == "default" ]]; then
        backend="$DEFAULT_STABLE_BACKEND"
    fi

    echo "[wallpaper-manager] Palette inchangée: tentative sans sample (backend ${backend})." >&2
    WAL_SAMPLE_MODE=never WAL_FORCE_BACKEND="$backend" WAL_IGNORE_SAVED_BACKEND=1 WAL_STRICT_BACKEND=1 \
        generate_dynamic_palette "$wallpaper_path" >/dev/null 2>&1 || true

    local retry_hash
    retry_hash="$(pywal_colors_hash || true)"
    if [[ -n "$retry_hash" && "$retry_hash" != "$before_hash" ]]; then
        return 0
    fi

    if [[ "$backend" != "haishoku" ]] && backend_available haishoku; then
        echo "[wallpaper-manager] Palette toujours inchangée: fallback haishoku." >&2
        WAL_SAMPLE_MODE=never WAL_FORCE_BACKEND=haishoku WAL_IGNORE_SAVED_BACKEND=1 WAL_STRICT_BACKEND=0 \
            generate_dynamic_palette "$wallpaper_path" >/dev/null 2>&1 || true
    fi
}

ensure_swww_daemon() {
    if ! detect_wallpaper_engine; then
        echo "[wallpaper-manager] Aucun moteur wallpaper trouvé (swww/awww)." >&2
        return 1
    fi
    if pgrep -x "$WALLPAPER_DAEMON" >/dev/null 2>&1; then
        return
    fi
    "$WALLPAPER_DAEMON" >/dev/null 2>&1 &
    for _ in {1..20}; do
        if "$WALLPAPER_CMD" query >/dev/null 2>&1; then
            return 0
        fi
        sleep 0.1
    done
    echo "[wallpaper-manager] Daemon ${WALLPAPER_DAEMON} démarré mais non joignable." >&2
    return 1
}

notify_wallpaper_static() {
    local path="$1"
    case "${WALLPAPER_NOTIFY,,}" in
        0|false|no|off|disable|disabled)
            return
            ;;
    esac
    if ! command -v notify-send >/dev/null 2>&1; then
        return
    fi
    local title="Wallpaper"
    local body="Le wallpaper statique a bien été appliqué."
    local icon=""
    if [[ -n "$path" && -f "$path" ]]; then
        icon="$path"
    fi
    if [[ -n "$icon" ]]; then
        notify-send -a "Wallpaper" "$title" "$body" -i "$icon" -h "string:image-path:$icon" || true
    else
        notify-send -a "Wallpaper" "$title" "$body" -i preferences-desktop-theme || true
    fi
}

build_wallpaper_transition_args() {
    WALLPAPER_TRANSITION_ARGS=()

    local transition=""
    local transition_duration=""
    if [ "$FAST_TRANSITION" -eq 1 ]; then
        transition="none"
        transition_duration="0"
    else
        transition_duration="${WALLPAPER_TRANSITION_DURATION:-2}"
        if [[ -n "${WALLPAPER_TRANSITION_TYPE:-}" ]]; then
            transition="${WALLPAPER_TRANSITION_TYPE}"
        elif [[ "$WALLPAPER_CMD" == "awww" ]]; then
            # Avec awww, on laisse le daemon tirer un effet différent à chaque
            # changement de wallpaper statique.
            transition="random"
        elif [[ "$WALLPAPER_CMD" == "swww" ]]; then
            transition="simple"
        fi
    fi

    if [[ -n "$transition" ]]; then
        WALLPAPER_TRANSITION_ARGS+=(--transition-type "$transition")
    fi
    if [[ -n "$transition_duration" ]]; then
        WALLPAPER_TRANSITION_ARGS+=(--transition-duration "$transition_duration")
    fi
}

update_fastfetch_logo() {
    local path="$1"
    local script="$HOME/.config/Scripts/system/ile/fastfetch-wallpaper-logo.sh"
    if [ -x "$script" ]; then
        "$script" "$path" >/dev/null 2>&1 || true
    fi
}

mark_theme_applied() {
    local wallpaper_path="$1"
    ensure_cache_dir
    printf '%s\n' "$wallpaper_path" > "$THEME_APPLIED_WALLPAPER_FILE" || true
    record_pywal_source static "$wallpaper_path" || true
}

update_theme_components() {
    local wallpaper_path="$1"
    PYWAL_EFFECTIVE_BACKEND=""
    local previous_applied=""
    if [[ -f "$THEME_APPLIED_WALLPAPER_FILE" ]]; then
        previous_applied="$(cat "$THEME_APPLIED_WALLPAPER_FILE" 2>/dev/null || true)"
    fi
    local before_hash
    before_hash="$(pywal_colors_hash || true)"
    if ! generate_dynamic_palette "$wallpaper_path"; then
        return 1
    fi
    local after_hash
    after_hash="$(pywal_colors_hash || true)"
    if [[ -n "$before_hash" && -n "$after_hash" && "$after_hash" == "$before_hash" && "$previous_applied" != "$wallpaper_path" ]]; then
        refresh_stale_palette "$wallpaper_path" "$before_hash" "$after_hash"
    fi

    # Applique Spicetify tôt pour refléter rapidement le nouveau wallpaper.
    # Le pywal-sync repassera ensuite pour harmoniser le reste.
    if has_pywal_task "generate-spicetify-colors"; then
        run_pywal_task_with_timeout "generate-spicetify-colors" "${PYWAL_TASK_TIMEOUT_SPOTIFY:-20}" >/dev/null 2>&1 || true
    fi

    if [ "$FAST_THEME_MINIMAL" -eq 1 ]; then
        if has_pywal_task "pywal-sync"; then
            PYWAL_SYNC_FAST=1 run_pywal_task_with_timeout "pywal-sync" "${PYWAL_TASK_TIMEOUT_FAST:-15}" >/dev/null 2>&1 || true
        else
            run_pywal_task_with_timeout "generate-kitty-colors" "${PYWAL_TASK_TIMEOUT_FAST:-15}" >/dev/null 2>&1 || true
            run_pywal_task_with_timeout "generate-hyprland-colors" "${PYWAL_TASK_TIMEOUT_FAST:-15}" >/dev/null 2>&1 || true
            run_pywal_task_with_timeout "generate-spicetify-colors" "${PYWAL_TASK_TIMEOUT_FAST:-15}" >/dev/null 2>&1 || true
            sleep 0.1
        fi
        mark_theme_applied "$wallpaper_path"
        return 0
    fi

    local sync_success=1
    local sync_fast=0
    if [ "$FAST_TRANSITION" -eq 1 ] || [ "$ASYNC_UPDATES" -eq 1 ]; then
        sync_fast=1
    fi
    if [ "$sync_fast" -eq 1 ]; then
        if PYWAL_SYNC_FAST=1 run_pywal_task_with_timeout "pywal-sync" "${PYWAL_TASK_TIMEOUT_FAST:-15}" >/dev/null 2>&1; then
            sync_success=0
        fi
    elif run_pywal_task_with_timeout "pywal-sync" "${PYWAL_TASK_TIMEOUT_NORMAL:-35}" >/dev/null 2>&1; then
        sync_success=0
    fi
    if [ "$sync_success" -ne 0 ]; then
        local fallback_timeout="${PYWAL_TASK_TIMEOUT_FAST:-15}"
        if [ "$sync_fast" -eq 0 ]; then
            fallback_timeout="${PYWAL_TASK_TIMEOUT_NORMAL:-35}"
        fi
        for script in generate-kitty-colors generate-hyprland-colors generate-hyprlock-colors generate-spicetify-colors update-pywalfox; do
            run_pywal_task_with_timeout "$script" "$fallback_timeout" >/dev/null 2>&1 || true
        done
    fi

    sleep 0.15
    mark_theme_applied "$wallpaper_path"
    return 0
}

run_theme_update_loop() {
    local delay="$THEME_UPDATE_DEBOUNCE"
    case "$delay" in
        ''|*[!0-9.]* ) delay=0 ;;
    esac
    if [ "$delay" != "0" ]; then
        sleep "$delay"
    fi
    while true; do
        local target
        target=$(cat "$THEME_UPDATE_LATEST" 2>/dev/null || true)
        if [ -z "$target" ]; then
            return 0
        fi
        printf '[wallpaper-manager] update start %s target=%s\n' "$(date '+%F %T')" "$target" >>"$THEME_UPDATE_LOG"
        update_theme_components "$target" >>"$THEME_UPDATE_LOG" 2>&1 || true
        printf '[wallpaper-manager] update done  %s target=%s\n' "$(date '+%F %T')" "$target" >>"$THEME_UPDATE_LOG"
        local next
        next=$(cat "$THEME_UPDATE_LATEST" 2>/dev/null || true)
        if [ "$next" = "$target" ]; then
            return 0
        fi
    done
}

run_theme_update_daemon() {
    if command -v flock >/dev/null 2>&1; then
        # -o: ferme le fd de lock avant exec, évite l'héritage du lock
        # par les programmes relancés pendant la synchronisation.
        if ! flock -n -o "$THEME_UPDATE_LOCK" "$SCRIPT_SELF" __theme-update-run; then
            return 0
        fi
        return 0
    fi
    run_theme_update_loop
}

run_theme_update_guard() {
    local expected_wallpaper="$1"
    local delay="${THEME_UPDATE_GUARD_DELAY:-2}"

    case "$delay" in
        ''|*[!0-9.]* ) delay=2 ;;
    esac
    sleep "$delay"

    local latest=""
    latest="$(cat "$THEME_UPDATE_LATEST" 2>/dev/null || true)"
    # Un nouveau changement est déjà en attente : ne pas forcer.
    if [[ -n "$latest" && "$latest" != "$expected_wallpaper" ]]; then
        return 0
    fi

    local applied=""
    applied="$(cat "$THEME_APPLIED_WALLPAPER_FILE" 2>/dev/null || true)"
    if [[ "$applied" == "$expected_wallpaper" ]] && pywal_source_matches static "$expected_wallpaper"; then
        return 0
    fi

    # Sécurité : si le worker asynchrone n'a pas appliqué le thème,
    # on relance la boucle protégée par flock.
    "$SCRIPT_SELF" __theme-update >/dev/null 2>&1 || true
}

schedule_theme_update() {
    local wallpaper_path="$1"
    ensure_cache_dir
    # Regroupe les changements rapides pour ne lancer qu'une seule mise à jour du thème.
    printf '%s\n' "$wallpaper_path" > "$THEME_UPDATE_LATEST"
    if command -v nohup >/dev/null 2>&1; then
        nohup "$SCRIPT_SELF" __theme-update >/dev/null 2>&1 &
        nohup "$SCRIPT_SELF" __theme-update-guard "$wallpaper_path" >/dev/null 2>&1 &
    else
        "$SCRIPT_SELF" __theme-update >/dev/null 2>&1 &
        "$SCRIPT_SELF" __theme-update-guard "$wallpaper_path" >/dev/null 2>&1 &
    fi
}

# Fonction pour appliquer un fond d'écran avec pywal
apply_wallpaper() {
    local wallpaper_path="$1"
    wallpaper_path="$(expand_path "$wallpaper_path")"
    
    # Vérifier si le fichier existe
    if [ ! -f "$wallpaper_path" ]; then
        echo "Erreur: Wallpaper non trouvé - $wallpaper_path"
        return 1
    fi

    echo "Application du wallpaper: $(basename "$wallpaper_path")"
    
    if ! ensure_swww_daemon; then
        return 1
    fi
    
    local wallpaper_source
    wallpaper_source=$(normalize_wallpaper_for_swww "$wallpaper_path")

    # awww garde les transitions aléatoires uniquement pour les wallpapers statiques.
    build_wallpaper_transition_args
    if ! "$WALLPAPER_CMD" img "$wallpaper_source" "${WALLPAPER_TRANSITION_ARGS[@]}"; then
        echo "[wallpaper-manager] Échec ${WALLPAPER_CMD} pour $(basename "$wallpaper_path"), tentative fallback." >&2
        local fallback_ok=0
        if command -v magick >/dev/null 2>&1; then
            mkdir -p "$CACHE_DIR/fallback"
            local fallback_name fallback_path
            fallback_name=$(printf '%s' "$wallpaper_path" | cksum | awk '{print $1}')
            fallback_path="$CACHE_DIR/fallback/${fallback_name}.png"
            if magick "$wallpaper_path" -strip "$fallback_path" 2>/dev/null; then
                if "$WALLPAPER_CMD" img "$fallback_path" --transition-type none --transition-duration 0; then
                    fallback_ok=1
                fi
            fi
        fi
        if [ "$fallback_ok" -ne 1 ]; then
            echo "[wallpaper-manager] Impossible d'appliquer le wallpaper avec ${WALLPAPER_CMD}." >&2
            return 1
        fi
    fi

    # Sauvegarder le fond d'écran utilisé avant la génération des thèmes.
    # Évite qu'un script lise un ancien wallpaper en cas de fallback.
    echo "$wallpaper_path" > "$LAST_WALLPAPER_FILE"
    sync_hyprlock_wallpaper "$wallpaper_path"

    if [ "$ASYNC_UPDATES" -eq 1 ]; then
        schedule_theme_update "$wallpaper_path"
    else
        if ! update_theme_components "$wallpaper_path"; then
            echo "[wallpaper-manager] Impossible de générer une palette Pywal pour ce wallpaper." >&2
            if [ -n "${WAL_FORCE_BACKEND:-}" ] || [ "${WAL_STRICT_BACKEND:-0}" = "1" ]; then
                return 1
            fi
        fi
    fi
    
    echo "Wallpaper appliqué avec succès: $(basename "$wallpaper_path")"
    notify_wallpaper_static "$wallpaper_path"
    update_fastfetch_logo "$wallpaper_path"
}

# Fonction pour choisir un fond d'écran aléatoire
choose_random_wallpaper() {
    if ! ensure_wallpaper_cache_ready; then
        return 1
    fi
    if [ ! -s "$WALLPAPER_CACHE_FILE" ]; then
        return 1
    fi
    local -a wallpapers=()
    mapfile -t wallpapers < "$WALLPAPER_CACHE_FILE"
    local count=${#wallpapers[@]}
    if [ "$count" -eq 0 ]; then
        return 1
    fi
    local index=$((RANDOM % count))
    local selection="${wallpapers[$index]}"
    if [ -n "$selection" ]; then
        printf '%s\n' "$selection"
    fi
}

# Fonction principale
main() {
    case "${1:-}" in
        --fast|--async)
            ASYNC_UPDATES=1
            ASYNC_OVERRIDE=1
            if [ "$FAST_TRANSITION_OVERRIDE" -eq 0 ]; then
                FAST_TRANSITION=1
            fi
            if [ "$FAST_THEME_MINIMAL_OVERRIDE" -eq 0 ]; then
                FAST_THEME_MINIMAL=1
            fi
            shift
            ;;
        --sync)
            ASYNC_UPDATES=0
            ASYNC_OVERRIDE=1
            if [ "$FAST_TRANSITION_OVERRIDE" -eq 0 ]; then
                FAST_TRANSITION=0
            fi
            if [ "$FAST_THEME_MINIMAL_OVERRIDE" -eq 0 ]; then
                FAST_THEME_MINIMAL=0
            fi
            shift
            ;;
    esac
    if [ "$ASYNC_OVERRIDE" -eq 0 ] && [ "${WALLPAPER_FAST_APPLY:-1}" -ne 0 ]; then
        case "${1:-}" in
            apply-path) ASYNC_UPDATES=1 ;;
        esac
    fi
    case "${1:-random}" in
        "__theme-update-run")
            run_theme_update_loop
            return
            ;;
        "__theme-update")
            run_theme_update_daemon
            return
            ;;
        "__theme-update-guard")
            run_theme_update_guard "${2:-}"
            return
            ;;
        "random"|"r"|"")
            wallpaper=$(choose_random_wallpaper)
            if [ -n "$wallpaper" ]; then
                apply_wallpaper "$wallpaper"
            else
                echo "Erreur: Aucun wallpaper trouvé dans $WALLPAPER_DIR"
            fi
            ;;
        "specific"|"s")
            if [ -z "$2" ]; then
                echo "Usage: $0 specific fichier.jpg"
                exit 1
            fi
            apply_wallpaper "$WALLPAPER_DIR/$2"
            ;;
        "apply-path")
            if [ -z "$2" ]; then
                echo "Usage: $0 apply-path /chemin/vers/fichier.jpg"
                exit 1
            fi
            apply_wallpaper "$2"
            ;;
        "restore")
            if [ -f "$LAST_WALLPAPER_FILE" ]; then
                saved_wallpaper=$(cat "$LAST_WALLPAPER_FILE")
                saved_wallpaper="$(expand_path "$saved_wallpaper")"
                if [ -f "$saved_wallpaper" ]; then
                    apply_wallpaper "$saved_wallpaper"
                else
                    echo "Wallpaper sauvegardé introuvable, application d'un wallpaper aléatoire"
                    main random
                fi
            else
                echo "Aucun wallpaper sauvegardé trouvé, application d'un wallpaper aléatoire"
                main random
            fi
            ;;
        "list"|"l")
            echo "Wallpapers disponibles dans $WALLPAPER_DIR:"
            if ensure_wallpaper_cache_ready && [ -s "$WALLPAPER_CACHE_FILE" ]; then
                sed 's#.*/##' "$WALLPAPER_CACHE_FILE" | sort
            else
                find "$WALLPAPER_DIR" -type f \( -iname "*.jpg" -o -iname "*.jpeg" -o -iname "*.png" -o -iname "*.webp" \) -exec basename {} \; | sort
            fi
            ;;
        "help"|"h"|*)
            echo "Script de gestion des wallpapers avec pywal"
            echo ""
            echo "Usage:"
            echo "  $0 [random|r]              - Wallpaper aléatoire"
            echo "  $0 [specific|s] <fichier>  - Wallpaper spécifique"
            echo "  $0 [restore]               - Restaurer le dernier wallpaper"
            echo "  $0 apply-path /chemin.jpg  - Appliquer un fichier précis (absolu)"
            echo "  $0 --async apply-path ...  - Appliquer vite (thème en arrière-plan)"
            echo "  $0 --sync apply-path ...   - Appliquer et attendre le thème"
            echo "  $0 [list|l]                - Lister les wallpapers disponibles"
            echo "  $0 [help|h]                - Afficher cette aide"
            echo ""
            echo "Exemples:"
            echo "  $0                         - Wallpaper aléatoire"
            echo "  $0 specific mountain.jpg   - Wallpaper spécifique"
            echo "  $0 restore                 - Restaurer le dernier"
            echo "  $0 list                    - Voir tous les wallpapers"
            ;;
    esac
}

# Exécuter le script
main "$@"
