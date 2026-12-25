#!/bin/sh

set -eu

state_base="${XDG_RUNTIME_DIR:-$HOME/.cache}"
state_dir="$state_base/hypr-audio"
volume_file="$state_dir/output-volume"
last_toggle_file="$state_dir/output-mute-last-toggle"
lock_dir="$state_dir/output-mute.lock"
min_interval_ms=250
muted_volume_threshold=1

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

get_mute() {
    pactl get-sink-mute @DEFAULT_SINK@ 2>/dev/null | awk '{print $2}'
}

get_volume_percent() {
    pactl get-sink-volume @DEFAULT_SINK@ 2>/dev/null \
        | awk 'match($0, /[0-9]+%/) { print substr($0, RSTART, RLENGTH - 1); exit }'
}

mute_state="$(get_mute || printf '')"
current_volume="$(get_volume_percent || printf '')"
case "$current_volume" in
    ''|*[!0-9]*) current_volume=0 ;;
esac

if [ "$mute_state" = "yes" ] || [ "$current_volume" -le "$muted_volume_threshold" ]; then
    pactl set-sink-mute @DEFAULT_SINK@ 0 >/dev/null 2>&1 || true

    saved_volume="$(cat "$volume_file" 2>/dev/null || printf '')"
    case "$saved_volume" in
        ''|*[!0-9]*) saved_volume=0 ;;
    esac
    if [ "$saved_volume" -le "$muted_volume_threshold" ]; then
        saved_volume=30
    fi

    pactl set-sink-volume @DEFAULT_SINK@ "${saved_volume}%"
    current_volume="$saved_volume"

    current_volume="$(get_volume_percent || printf "$current_volume")"
    # Pas de notification : l'OSD Quickshell (Osd.qml) affiche déjà l'état.
else
    if [ "$current_volume" -gt 0 ]; then
        printf '%s\n' "$current_volume" > "$volume_file"
    fi

    pactl set-sink-mute @DEFAULT_SINK@ 0 >/dev/null 2>&1 || true
    pactl set-sink-volume @DEFAULT_SINK@ 0%
fi
