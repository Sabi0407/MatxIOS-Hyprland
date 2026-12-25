#!/usr/bin/env bash
set -uo pipefail

# Optional sourced config (shell syntax).
YUBI_CONFIG_FILE="${YUBI_CONFIG_FILE:-$HOME/.config/Scripts/system/verrouillage/yubikey-lock-watch.conf}"
if [[ -f "$YUBI_CONFIG_FILE" ]]; then
    # shellcheck source=/dev/null
    source "$YUBI_CONFIG_FILE"
fi

YUBI_VENDOR_ID="${YUBI_VENDOR_ID:-1050}"
YUBI_PRODUCT_IDS="${YUBI_PRODUCT_IDS:-}"
YUBI_SERIAL="${YUBI_SERIAL:-}"

POLL_INTERVAL="${YUBI_POLL_INTERVAL:-1}"
ABSENCE_CONFIRM="${YUBI_ABSENCE_CONFIRM:-2}"
LOCK_GRACE="${YUBI_LOCK_GRACE:-6}"
LOCK_COOLDOWN="${YUBI_LOCK_COOLDOWN:-15}"
LOCK_CMD="${YUBI_LOCK_CMD:-$HOME/.config/Scripts/system/verrouillage/lock-start.sh}"

LOG_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/yubikey-lock-watch.log"
LOG_MAX_KB="${YUBI_LOG_MAX_KB:-256}"
LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/yubikey-lock-watch.lock"
BYPASS_FILE="${YUBI_BYPASS_FILE:-${XDG_RUNTIME_DIR:-/tmp}/yubikey-lock-watch.bypass}"
USB_MONITOR_FD=""
USB_MONITOR_PID=""

last_lock_epoch=0

to_lower() {
    printf '%s' "${1:-}" | tr '[:upper:]' '[:lower:]'
}

trim_spaces() {
    printf '%s' "${1:-}" | sed -E 's/^[[:space:]]+//; s/[[:space:]]+$//'
}

is_positive_int() {
    [[ "${1:-}" =~ ^[0-9]+$ ]] && [[ "${1:-0}" -gt 0 ]]
}

is_non_negative_int() {
    [[ "${1:-}" =~ ^[0-9]+$ ]]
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

rotate_log_if_needed() {
    if ! is_positive_int "$LOG_MAX_KB"; then
        return 0
    fi
    local max_bytes=$((LOG_MAX_KB * 1024))
    if [[ -f "$LOG_FILE" ]]; then
        local size=0
        size=$(stat -c '%s' "$LOG_FILE" 2>/dev/null || echo 0)
        if [[ "$size" -ge "$max_bytes" ]]; then
            mv -f "$LOG_FILE" "${LOG_FILE}.1" 2>/dev/null || true
        fi
    fi
}

log_line() {
    mkdir -p "$(dirname "$LOG_FILE")" >/dev/null 2>&1 || true
    rotate_log_if_needed
    printf '%s | %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$1" >>"$LOG_FILE"
}

validate_config() {
    YUBI_VENDOR_ID="$(to_lower "$(trim_spaces "$YUBI_VENDOR_ID")")"
    if ! [[ "$YUBI_VENDOR_ID" =~ ^[0-9a-f]{4}$ ]]; then
        log_line "YUBI_VENDOR_ID invalide ($YUBI_VENDOR_ID), fallback=1050"
        YUBI_VENDOR_ID="1050"
    fi

    if ! [[ "$POLL_INTERVAL" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
        log_line "POLL_INTERVAL invalide ($POLL_INTERVAL), fallback=1"
        POLL_INTERVAL=1
    fi
    if ! is_positive_int "$ABSENCE_CONFIRM"; then
        log_line "ABSENCE_CONFIRM invalide ($ABSENCE_CONFIRM), fallback=2"
        ABSENCE_CONFIRM=2
    fi
    if ! is_non_negative_int "$LOCK_GRACE"; then
        log_line "LOCK_GRACE invalide ($LOCK_GRACE), fallback=6"
        LOCK_GRACE=6
    fi
    if ! is_positive_int "$LOCK_COOLDOWN"; then
        log_line "LOCK_COOLDOWN invalide ($LOCK_COOLDOWN), fallback=15"
        LOCK_COOLDOWN=15
    fi
}

ensure_single_instance() {
    if ! command -v flock >/dev/null 2>&1; then
        return 0
    fi
    exec 9>"$LOCK_FILE"
    if ! flock -n 9; then
        log_line "watcher deja actif, sortie"
        exit 0
    fi
}

start_usb_monitor() {
    command -v udevadm >/dev/null 2>&1 || return 1

    coproc UDEV_STREAM { exec udevadm monitor --udev --subsystem-match=usb --property 2>/dev/null; }
    USB_MONITOR_FD="${UDEV_STREAM[0]:-}"
    USB_MONITOR_PID="${UDEV_STREAM_PID:-}"

    [[ -n "$USB_MONITOR_FD" && -n "$USB_MONITOR_PID" ]]
}

stop_usb_monitor() {
    if [[ -n "${USB_MONITOR_PID:-}" ]]; then
        kill "$USB_MONITOR_PID" >/dev/null 2>&1 || true
        wait "$USB_MONITOR_PID" >/dev/null 2>&1 || true
    fi
}

wait_for_next_probe() {
    local line=""

    if [[ -n "${USB_MONITOR_PID:-}" ]] && kill -0 "$USB_MONITOR_PID" >/dev/null 2>&1; then
        if IFS= read -r -u "$USB_MONITOR_FD" -t "$POLL_INTERVAL" line; then
            # Laisse udev/sysfs se stabiliser puis vide l'event courant.
            sleep 0.05
            while IFS= read -r -u "$USB_MONITOR_FD" -t 0.02 line; do
                [[ -z "$line" ]] && break
            done
        fi
        return 0
    fi

    sleep "$POLL_INTERVAL"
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
    # lsusb ne fournit pas un serial fiable sans parsing supplémentaire:
    # on l'utilise uniquement si aucun serial n'est exigé.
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

has_yubikey_ykman() {
    if ! command -v ykman >/dev/null 2>&1; then
        return 1
    fi

    local out
    out="$(ykman list 2>/dev/null || true)"
    [[ -n "$out" ]] || return 1

    if [[ -z "$YUBI_SERIAL" ]]; then
        return 0
    fi

    local serial
    while IFS= read -r serial; do
        serial="$(trim_spaces "$serial")"
        if serial_matches "$serial"; then
            return 0
        fi
    done < <(printf '%s\n' "$out" | awk -F'Serial: ' 'NF>1{print $2}' | awk '{print $1}')

    return 1
}

has_yubikey() {
    if has_yubikey_sysfs; then
        return 0
    fi
    if has_yubikey_lsusb; then
        return 0
    fi
    has_yubikey_ykman
}

is_bypass_active() {
    [[ -f "$BYPASS_FILE" ]]
}

# Détecte et exporte WAYLAND_DISPLAY + HYPRLAND_INSTANCE_SIGNATURE depuis
# le filesystem. Le service démarre avant que Hyprland les exporte vers
# systemd, donc /proc/<pid>/environ ne les contient pas.
refresh_wayland_env() {
    local xrd="${XDG_RUNTIME_DIR:-/run/user/${UID:-$(id -u)}}"

    if [[ -z "${WAYLAND_DISPLAY:-}" ]]; then
        local sock
        for sock in "$xrd"/wayland-[0-9]*; do
            [[ -S "$sock" ]] || continue
            export WAYLAND_DISPLAY="${sock##*/}"
            break
        done
    fi

    local sig
    sig="$(ls -t "$xrd/hypr/" 2>/dev/null | grep -v '_proxy$' | head -1 || true)"
    if [[ -n "$sig" ]]; then
        export HYPRLAND_INSTANCE_SIGNATURE="$sig"
    fi
}

lock_screen() {
    if is_bypass_active; then
        log_line "bypass actif ($BYPASS_FILE), lock ignore"
        return 0
    fi

    local now
    now="$(date +%s)"
    if (( now - last_lock_epoch < LOCK_COOLDOWN )); then
        log_line "cooldown actif, lock ignore"
        return 0
    fi

    if (( LOCK_GRACE > 0 )); then
        log_line "grace ${LOCK_GRACE}s avant verrouillage"
        sleep "$LOCK_GRACE"
        if has_yubikey; then
            log_line "yubikey revenue durant la grace, lock annule"
            return 0
        fi
    fi

    last_lock_epoch="$now"
    refresh_wayland_env

    (
        if "$HOME/.config/Scripts/system/verrouillage/lock-active.sh"; then
            log_line "ecran de verrouillage deja actif, skip"
            exit 0
        fi

        log_line "tentative lock via lock-start (WAYLAND=${WAYLAND_DISPLAY:-?} HYPR=${HYPRLAND_INSTANCE_SIGNATURE:-?})"
        if "$LOCK_CMD" >/dev/null 2>&1; then
            log_line "ecran de verrouillage termine"
            exit 0
        fi

        log_line "echec lock-start, fallback hyprctl exec"
        # Config Lua : « dispatch » attend une expression Lua (l'ancienne forme `dispatch exec …` échouait toujours, code 7).
        if command -v hyprctl >/dev/null 2>&1 && hyprctl dispatch "hl.dsp.exec_cmd('$LOCK_CMD')" >/dev/null 2>&1; then
            log_line "hyprctl exec lance"
            exit 0
        fi

        log_line "echec hyprctl exec, fallback loginctl"
        loginctl lock-session "${XDG_SESSION_ID:-}" >/dev/null 2>&1 || loginctl lock-session >/dev/null 2>&1 || true
    ) &
}

main() {
    validate_config
    ensure_single_instance
    trap stop_usb_monitor EXIT

    if ! command -v lsusb >/dev/null 2>&1 && ! command -v ykman >/dev/null 2>&1 && [[ ! -d /sys/bus/usb/devices ]]; then
        log_line "aucune methode de detection USB disponible, arret du watcher"
        exit 0
    fi

    local confirmed_state=0
    local cur_state=0
    local absence_streak=0

    if has_yubikey; then
        confirmed_state=1
    fi

    local trigger_mode="poll"
    if start_usb_monitor; then
        trigger_mode="udev+poll"
    fi

    log_line "watcher demarre (initial=${confirmed_state}, poll=${POLL_INTERVAL}s, confirm=${ABSENCE_CONFIRM}, grace=${LOCK_GRACE}s, trigger=${trigger_mode})"

    while wait_for_next_probe; do
        if has_yubikey; then
            cur_state=1
        else
            cur_state=0
        fi

        if [[ "$confirmed_state" -eq 1 ]]; then
            if [[ "$cur_state" -eq 0 ]]; then
                absence_streak=$((absence_streak + 1))
                if [[ "$absence_streak" -ge "$ABSENCE_CONFIRM" ]]; then
                    confirmed_state=0
                    absence_streak=0
                    log_line "yubikey retiree (confirmee) -> verrouillage"
                    lock_screen
                fi
            else
                absence_streak=0
            fi
        else
            if [[ "$cur_state" -eq 1 ]]; then
                confirmed_state=1
                absence_streak=0
                log_line "yubikey detectee"
            fi
        fi
    done
}

main "$@"
