#!/usr/bin/env bash
# Code 0 si un écran de verrouillage est actif : hyprlock (secours) ou l'écran Quickshell (~/.config/quickshell/lock, lancé par lock-start.sh qui y écrit son PID).
pgrep -x hyprlock >/dev/null 2>&1 && exit 0   # relais hyprlock (secours)
pidf="${XDG_RUNTIME_DIR:-/tmp}/qs-lock.pid"
[[ -f "$pidf" ]] || exit 1
pid="$(cat "$pidf" 2>/dev/null)"
[[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null
