#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-toggle}"

RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
STATE_FILE="$RUNTIME_DIR/sleep-inhibit.disabled"
PID_FILE="$RUNTIME_DIR/sleep-inhibit.guard.pid"
LOCK_FILE="$RUNTIME_DIR/sleep-inhibit.toggle.lock"

INHIBIT_WHO="${USER:-$(id -un)}"
INHIBIT_WHY="Mise en veille désactivée via raccourci clavier"
INHIBIT_WHAT="${SLEEP_INHIBIT_WHAT:-sleep:idle}"
NOTIFY_TITLE="Veille"
NOTIFY_TIMEOUT_MS="2200"

YUBI_CONFIG_FILE="${YUBI_CONFIG_FILE:-$HOME/.config/Scripts/system/verrouillage/yubikey-lock-watch.conf}"
if [[ -f "$YUBI_CONFIG_FILE" ]]; then
    # shellcheck source=/dev/null
    source "$YUBI_CONFIG_FILE"
fi

YUBI_VENDOR_ID="${YUBI_VENDOR_ID:-1050}"
YUBI_PRODUCT_IDS="${YUBI_PRODUCT_IDS:-}"
YUBI_SERIAL="${YUBI_SERIAL:-}"
POLL_INTERVAL="${YUBI_POLL_INTERVAL:-1}"

notify_msg() {
    local summary="${1:-}"
    local body="${2:-}"
    local icon="${3:-}"
    command -v notify-send >/dev/null 2>&1 || return 0
    notify-send -a "$NOTIFY_TITLE" -i "$icon" "$summary" "$body" -t "$NOTIFY_TIMEOUT_MS" >/dev/null 2>&1 || true
}

to_lower() {
    printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]'
}

trim_spaces() {
    printf '%s' "${1:-}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'
}

csv_contains_ci() {
    local list_raw="$1"
    local needle
    needle="$(to_lower "$(trim_spaces "$2")")"
    local part
    local old_ifs="$IFS"
    IFS=','
    read -r -a _parts <<< "$list_raw"
    IFS="$old_ifs"
    for part in "${_parts[@]}"; do
        part="$(to_lower "$(trim_spaces "$part")")"
        [[ -n "$part" ]] || continue
        if [[ "$part" == "$needle" ]]; then
            return 0
        fi
    done
    return 1
}

product_matches() {
    local product
    product="$(to_lower "$(trim_spaces "$1")")"
    if [[ -z "$YUBI_PRODUCT_IDS" ]]; then
        return 0
    fi
    csv_contains_ci "$YUBI_PRODUCT_IDS" "$product"
}

serial_matches() {
    local serial
    serial="$(to_lower "$(trim_spaces "$1")")"
    if [[ -z "$YUBI_SERIAL" ]]; then
        return 0
    fi
    [[ -n "$serial" ]] || return 1
    csv_contains_ci "$YUBI_SERIAL" "$serial"
}

has_yubikey_sysfs() {
    local dev vendor product serial
    for dev in /sys/bus/usb/devices/*; do
        [[ -d "$dev" ]] || continue
        [[ -f "$dev/idVendor" ]] || continue

        vendor="$(to_lower "$(cat "$dev/idVendor" 2>/dev/null || true)")"
        [[ "$vendor" == "$YUBI_VENDOR_ID" ]] || continue

        product="$(to_lower "$(cat "$dev/idProduct" 2>/dev/null || true)")"
        if ! product_matches "$product"; then
            continue
        fi

        serial=""
        if [[ -f "$dev/serial" ]]; then
            serial="$(trim_spaces "$(cat "$dev/serial" 2>/dev/null || true)")"
        fi

        if serial_matches "$serial"; then
            return 0
        fi
    done
    return 1
}

has_yubikey_lsusb() {
    if ! command -v lsusb >/dev/null 2>&1; then
        return 1
    fi

    if [[ -n "$YUBI_SERIAL" ]]; then
        return 1
    fi

    if [[ -n "$YUBI_PRODUCT_IDS" ]]; then
        local pid
        local old_ifs="$IFS"
        IFS=','
        read -r -a _pids <<< "$YUBI_PRODUCT_IDS"
        IFS="$old_ifs"
        for pid in "${_pids[@]}"; do
            pid="$(to_lower "$(trim_spaces "$pid")")"
            [[ -n "$pid" ]] || continue
            if lsusb -d "${YUBI_VENDOR_ID}:${pid}" >/dev/null 2>&1; then
                return 0
            fi
        done
        return 1
    fi

    lsusb -d "${YUBI_VENDOR_ID}:" >/dev/null 2>&1
}

has_yubikey() {
    if has_yubikey_sysfs; then
        return 0
    fi
    has_yubikey_lsusb
}

acquire_lock() {
    if command -v flock >/dev/null 2>&1; then
        exec 9>"$LOCK_FILE"
        flock -n 9 || exit 0
    fi
}

normalize_config() {
    YUBI_VENDOR_ID="$(to_lower "$(trim_spaces "$YUBI_VENDOR_ID")")"
    if ! [[ "$YUBI_VENDOR_ID" =~ ^[0-9a-f]{4}$ ]]; then
        YUBI_VENDOR_ID="1050"
    fi

    if ! [[ "$POLL_INTERVAL" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
        POLL_INTERVAL="1"
    fi
}

read_guard_pid() {
    [[ -f "$PID_FILE" ]] || return 1
    local pid
    pid="$(cat "$PID_FILE" 2>/dev/null || true)"
    [[ "$pid" =~ ^[0-9]+$ ]] || return 1
    printf '%s\n' "$pid"
}

pid_is_our_guard() {
    local pid="${1:-}"
    [[ "$pid" =~ ^[0-9]+$ ]] || return 1
    kill -0 "$pid" 2>/dev/null || return 1
    local cmdline=""
    cmdline="$(ps -o args= -p "$pid" 2>/dev/null || true)"
    [[ "$cmdline" == *"toggle-sleep-inhibit.sh --guard"* ]]
}

guard_running() {
    local pid
    pid="$(read_guard_pid 2>/dev/null || true)"
    [[ -n "$pid" ]] || return 1
    pid_is_our_guard "$pid"
}

cleanup_stale_state() {
    if [[ -f "$STATE_FILE" ]] && ! guard_running; then
        rm -f "$STATE_FILE" "$PID_FILE"
    fi
}

stop_guard() {
    rm -f "$STATE_FILE"

    local pid
    pid="$(read_guard_pid 2>/dev/null || true)"
    if [[ -n "$pid" ]] && pid_is_our_guard "$pid"; then
        kill "$pid" >/dev/null 2>&1 || true
    fi

    rm -f "$PID_FILE"
}

start_guard() {
    touch "$STATE_FILE"
    nohup "$0" --hold >/dev/null 2>&1 &
}

run_hold() {
    exec systemd-inhibit \
        --what="$INHIBIT_WHAT" \
        --mode=block \
        --who="$INHIBIT_WHO" \
        --why="$INHIBIT_WHY" \
        "$0" --guard
}

run_guard() {
    echo $$ > "$PID_FILE"
    trap 'rm -f "$PID_FILE"' EXIT

    while [[ -f "$STATE_FILE" ]]; do
        if ! has_yubikey; then
            rm -f "$STATE_FILE"
            notify_msg "Mise en veille réactivée" "YubiKey retirée : veille réactivée automatiquement." "changes-prevent-symbolic"
            break
        fi
        sleep "$POLL_INTERVAL"
    done
}

run_force_on() {
    acquire_lock
    normalize_config
    cleanup_stale_state

    if [[ -f "$STATE_FILE" ]] || guard_running; then
        stop_guard
        notify_msg "Mise en veille active" "La mise en veille est de nouveau active." "changes-prevent-symbolic"
        return 0
    fi

    notify_msg "Mise en veille active" "La mise en veille est déjà active." "changes-prevent-symbolic"
}

run_force_off() {
    acquire_lock
    normalize_config
    cleanup_stale_state

    if [[ -f "$STATE_FILE" ]] || guard_running; then
        notify_msg "Mise en veille désactivée" "La veille est déjà désactivée." "weather-clear-night-symbolic"
        return 0
    fi

    if ! has_yubikey; then
        notify_msg "Mise en veille active" "YubiKey absente : impossible de désactiver la veille." "dialog-warning"
        return 0
    fi

    start_guard
    notify_msg "Mise en veille désactivée" "La veille est bloquée jusqu'au retrait de la YubiKey ou redémarrage." "weather-clear-night-symbolic"
}

run_toggle() {
    normalize_config
    cleanup_stale_state

    if [[ -f "$STATE_FILE" ]] || guard_running; then
        run_force_on
        return 0
    fi

    run_force_off
}

case "$MODE" in
    toggle)
        run_toggle
        ;;
    --hold)
        normalize_config
        run_hold
        ;;
    --guard)
        normalize_config
        run_guard
        ;;
    --force-on)
        run_force_on
        ;;
    --force-off)
        run_force_off
        ;;
    *)
        echo "Usage: $0 [toggle|--hold|--guard|--force-on|--force-off]" >&2
        exit 2
        ;;
esac
