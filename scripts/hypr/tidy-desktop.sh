#!/usr/bin/env bash
# Recentre toutes les fenetres flottantes du bureau courant, en cascade
# legere pour ne pas les empiler exactement les unes sur les autres —
# pratique apres plusieurs Super+V / deplacements manuels qui les laissent
# eparpillees n'importe ou.
set -euo pipefail

command -v jq >/dev/null 2>&1 || exit 0

ws_id="$(hyprctl -j activeworkspace 2>/dev/null | jq -r '.id // empty')"
[[ -n "$ws_id" ]] || exit 0

mon="$(hyprctl -j monitors 2>/dev/null | jq -c '.[] | select(.focused)')"
[[ -n "$mon" ]] || exit 0
mw="$(jq -r '.width' <<<"$mon")"
mh="$(jq -r '.height' <<<"$mon")"
mx="$(jq -r '.x' <<<"$mon")"
my="$(jq -r '.y' <<<"$mon")"

mapfile -t addrs < <(hyprctl -j clients 2>/dev/null \
  | jq -r --argjson ws "$ws_id" '.[] | select(.workspace.id == $ws and .floating == true) | .address')

[[ ${#addrs[@]} -gt 0 ]] || exit 0

step=28
i=0
for addr in "${addrs[@]}"; do
  size="$(hyprctl -j clients 2>/dev/null | jq -r --arg a "$addr" '.[] | select(.address == $a) | "\(.size[0]) \(.size[1])"')"
  read -r w h <<<"$size"
  [[ -n "$w" && -n "$h" ]] || continue
  offset=$((i * step))
  x=$(( mx + (mw - w) / 2 + offset ))
  y=$(( my + (mh - h) / 2 + offset ))
  hyprctl eval "hl.dispatch(hl.dsp.window.move({ window = 'address:${addr}', x = ${x}, y = ${y} }))" >/dev/null 2>&1 || true
  i=$((i + 1))
done
