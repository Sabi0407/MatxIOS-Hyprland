#!/usr/bin/env bash
export PATH="$HOME/.local/bin:$PATH"   # enveloppes du mode cours (firefox, brave-origin)
set -euo pipefail

URL="${1:-}"

if command -v firefox >/dev/null 2>&1; then
  FIREFOX_BIN="firefox"
elif [[ -x "/usr/lib/firefox/firefox" ]]; then
  FIREFOX_BIN="/usr/lib/firefox/firefox"
else
  exit 1
fi

hyprctl_ready() {
  command -v hyprctl >/dev/null 2>&1 || return 1
  hyprctl -j activeworkspace >/dev/null 2>&1
}

has_regular_firefox_window() {
  local clients_json

  hyprctl_ready || return 1
  clients_json="$(hyprctl -j clients 2>/dev/null || true)"
  [[ -n "$clients_json" ]] || return 1

  if command -v jq >/dev/null 2>&1; then
    if printf '%s\n' "$clients_json" | jq -e '
      any(.[]?;
        ((.class // "") | ascii_downcase) == "firefox"
        and ((.workspace.name // "") | startswith("special:") | not)
      )
    ' >/dev/null 2>&1; then
      return 0
    fi
    return 1
  fi

  if printf '%s\n' "$clients_json" | grep -Eiq '"class"[[:space:]]*:[[:space:]]*"firefox"'; then
    return 0
  fi

  return 1
}

focus_existing_firefox() {
  if hyprctl_ready; then
    hyprctl eval "hl.dispatch(hl.dsp.focus({ window = 'class:^(firefox)$' }))" >/dev/null 2>&1 || true
  fi
}

open_in_existing_firefox() {
  if [[ -n "$URL" ]]; then
    "$FIREFOX_BIN" --new-tab "$URL" >/dev/null 2>&1 &
  else
    "$FIREFOX_BIN" >/dev/null 2>&1 &
  fi
  focus_existing_firefox
}

open_new_firefox_on_workspace_1() {
  if hyprctl_ready; then
    hyprctl eval "hl.dispatch(hl.dsp.focus({ workspace = '1' }))" >/dev/null 2>&1 || true
  fi

  if [[ -n "$URL" ]]; then
    "$FIREFOX_BIN" "$URL" >/dev/null 2>&1 &
  else
    "$FIREFOX_BIN" >/dev/null 2>&1 &
  fi
}

if has_regular_firefox_window; then
  open_in_existing_firefox
else
  open_new_firefox_on_workspace_1
fi
