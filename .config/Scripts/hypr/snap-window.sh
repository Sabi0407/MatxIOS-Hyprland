#!/bin/bash
set -euo pipefail
DIRECTION="${1:-left}"

read -r W H MX MY < <(hyprctl -j monitors 2>/dev/null | \
  python3 -c "
import sys, json
for m in json.load(sys.stdin):
    if m.get('focused'):
        print(m['width'], m['height'], m['x'], m['y'])
        break
" 2>/dev/null || echo "0 0 0 0")

[[ "$W" -gt 0 ]] || exit 1
HW=$((W / 2))

case "$DIRECTION" in
  left)
    hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on' }))" 2>/dev/null || true
    hyprctl eval "hl.dispatch(hl.dsp.window.resize({ x = $HW, y = $H, relative = false }))" 2>/dev/null || true
    hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = $MX, y = $MY }))" 2>/dev/null || true
    ;;
  right)
    hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on' }))" 2>/dev/null || true
    hyprctl eval "hl.dispatch(hl.dsp.window.resize({ x = $HW, y = $H, relative = false }))" 2>/dev/null || true
    hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = $((MX + HW)), y = $MY }))" 2>/dev/null || true
    ;;
  up)
    hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on' }))" 2>/dev/null || true
    hyprctl eval "hl.dispatch(hl.dsp.window.resize({ x = $W, y = $((H / 2)), relative = false }))" 2>/dev/null || true
    hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = $MX, y = $MY }))" 2>/dev/null || true
    ;;
  down)
    hyprctl eval "hl.dispatch(hl.dsp.window.float({ action = 'on' }))" 2>/dev/null || true
    hyprctl eval "hl.dispatch(hl.dsp.window.resize({ x = $W, y = $((H / 2)), relative = false }))" 2>/dev/null || true
    hyprctl eval "hl.dispatch(hl.dsp.window.move({ x = $MX, y = $((MY + H / 2)) }))" 2>/dev/null || true
    ;;
esac
