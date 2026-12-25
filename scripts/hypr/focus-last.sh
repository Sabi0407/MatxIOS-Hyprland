#!/usr/bin/env bash
# Bascule simple vers la fenetre precedemment focus (comme un Alt-Tab a 2
# elements) : focusHistoryID vaut 0 pour la fenetre active, 1 pour la
# derniere avant elle.
set -euo pipefail

command -v jq >/dev/null 2>&1 || exit 0

addr="$(hyprctl -j clients 2>/dev/null | jq -r '.[] | select(.focusHistoryID == 1) | .address' | head -1)"
[[ -n "$addr" ]] || exit 0

hyprctl eval "hl.dispatch(hl.dsp.focus({ window = 'address:${addr}' }))" >/dev/null 2>&1 || true
