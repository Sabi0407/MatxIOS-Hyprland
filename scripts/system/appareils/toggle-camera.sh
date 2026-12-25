#!/bin/sh

set -eu

state_base="${XDG_RUNTIME_DIR:-$HOME/.cache}"
state_dir="$state_base/hypr-camera"
last_toggle_file="$state_dir/toggle-last"
lock_dir="$state_dir/toggle.lock"
err_file="$state_dir/modprobe-err"
min_interval_ms=250
module="uvcvideo"

mkdir -p "$state_dir"

if ! mkdir "$lock_dir" 2>/dev/null; then
    exit 0
fi
trap 'rmdir "$lock_dir" 2>/dev/null || true' EXIT HUP INT TERM

now_ms="$(date +%s%3N 2>/dev/null || printf '%s000' "$(date +%s)")"
last_ms="$(cat "$last_toggle_file" 2>/dev/null || printf '0')"
case "$now_ms$last_ms" in
    *[!0-9]*) last_ms=0 ;;
esac
if [ $((now_ms - last_ms)) -lt "$min_interval_ms" ]; then
    exit 0
fi
printf '%s\n' "$now_ms" > "$last_toggle_file"

if lsmod | grep -q "^${module} "; then
    if sudo -n /usr/sbin/modprobe -r "$module" 2>"$err_file"; then
        :
    else
        notify-send -a "Camera" "Échec de la désactivation" "$(tail -1 "$err_file" 2>/dev/null)" -i dialog-error-symbolic \
            -h string:x-canonical-private-synchronous:camera-toggle >/dev/null 2>&1 || true
    fi
else
    if sudo -n /usr/sbin/modprobe "$module" 2>"$err_file"; then
        :
    else
        notify-send -a "Camera" "Échec de l’activation" "$(tail -1 "$err_file" 2>/dev/null)" -i dialog-error-symbolic \
            -h string:x-canonical-private-synchronous:camera-toggle >/dev/null 2>&1 || true
    fi
fi
