#!/usr/bin/env bash
export PATH="$HOME/.local/bin:$PATH"   # enveloppes du mode cours (firefox, brave-origin)
# Lance-ou-focalise : lancer-ou-focus.sh <regex de classe> <commande...>
# Si une fenêtre dont la classe correspond existe, on la focalise (la plus
# récemment utilisée) ; sinon on lance la commande.
set -euo pipefail

pat="$1"; shift

addr="$(hyprctl -j clients 2>/dev/null \
  | jq -r --arg p "$pat" '[.[] | select(.class | test($p; "i"))] | sort_by(.focusHistoryID) | .[0].address // empty')"

if [[ -n "$addr" ]]; then
  hyprctl eval "hl.dispatch(hl.dsp.focus({ window = 'address:${addr}' }))" >/dev/null 2>&1 || true
else
  setsid -f "$@" >/dev/null 2>&1
fi
