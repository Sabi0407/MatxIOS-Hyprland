#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-run}"
RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
LOCK_DIR="$RUNTIME_DIR/hypr-lid-switch-inhibit.lock"
LOG_FILE="${XDG_CACHE_HOME:-$HOME/.cache}/hypr/lid-switch-inhibit.log"
INHIBIT_WHO="${USER:-$(id -un)}"
INHIBIT_WHY="La fermeture du capot est geree par Hyprland"

mkdir -p "$(dirname "$LOG_FILE")"

journaliser() {
    printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$$" "$*" >> "$LOG_FILE"
}

run_hold() {
    trap 'exit 0' INT TERM
    while :; do
        sleep 3600 &
        wait $!
    done
}

main() {
    if [[ "$MODE" == "--hold" ]]; then
        run_hold
        return 0
    fi

    command -v systemd-inhibit >/dev/null 2>&1 || exit 0

    if ! mkdir "$LOCK_DIR" 2>/dev/null; then
        exit 0
    fi
    trap 'rmdir "$LOCK_DIR" >/dev/null 2>&1 || true' EXIT

    journaliser "start"
    systemd-inhibit \
        --what=handle-lid-switch \
        --mode=block \
        --who="$INHIBIT_WHO" \
        --why="$INHIBIT_WHY" \
        "$0" --hold
}

main "$@"
