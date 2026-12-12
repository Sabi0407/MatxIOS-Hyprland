#!/usr/bin/env bash
set -euo pipefail

STATE="${1:-}"
MONITOR="${2:-}"

case "$STATE" in
    on|off) ;;
    *) exit 2 ;;
esac

if [[ -n "$MONITOR" ]]; then
    hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = \"${STATE}\", monitor = \"${MONITOR}\" }))"
else
    hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = \"${STATE}\" }))"
fi

