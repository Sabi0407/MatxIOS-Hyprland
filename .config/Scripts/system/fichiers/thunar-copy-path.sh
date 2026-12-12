#!/usr/bin/env sh
set -eu

# Args from Thunar UCA:
#   $1 = current directory (%d)
#   $2.. = selected paths (%F)
dir="${1:-}"
if [ "$#" -gt 0 ]; then
  shift
fi

if [ "$#" -gt 0 ]; then
  target="$1"
else
  target="$dir"
fi

[ -n "$target" ] || target="$(pwd)"

# Avoid any trailing newline / formatting artifacts in clipboard content.
if wl-copy -n -- "$target" 2>/dev/null; then
  :
else
  printf '%s' "$target" | wl-copy
fi
