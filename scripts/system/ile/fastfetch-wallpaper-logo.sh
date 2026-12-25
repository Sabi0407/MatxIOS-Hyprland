#!/bin/bash
set -euo pipefail

WALLPAPER_PATH="${1:-}"
FASTFETCH_CONFIG="$HOME/.config/fastfetch/config.jsonc"
BERSERK_LIST="$HOME/.config/fastfetch/berserk-wallpapers.list"
BERSERK_LOGO="$HOME/.config/fastfetch/logo/logoberserk.png"
DEFAULT_LOGO="$HOME/.config/fastfetch/logo/akatsuki_translucent.png"

matches_berk=0

if [ -n "$WALLPAPER_PATH" ] && [ -f "$BERSERK_LIST" ]; then
  base="$(basename "$WALLPAPER_PATH")"
  while IFS= read -r line; do
    line="${line%%#*}"
    line="${line%$'\r'}"
    [ -n "$line" ] || continue
    if [[ "$line" == */* ]]; then
      if [[ "$WALLPAPER_PATH" == $line ]]; then
        matches_berk=1
        break
      fi
    else
      if [[ "$base" == $line ]]; then
        matches_berk=1
        break
      fi
    fi
  done < "$BERSERK_LIST"
fi

if [ ! -f "$FASTFETCH_CONFIG" ]; then
  exit 0
fi

new_logo="$DEFAULT_LOGO"
if [ "$matches_berk" -eq 1 ] && [ -f "$BERSERK_LOGO" ]; then
  new_logo="$BERSERK_LOGO"
fi

python3 - <<PY
import re
from pathlib import Path

cfg = Path(r"/home/your-user/.config/fastfetch/config.jsonc")
new_logo = Path(r"""$new_logo""")
text = cfg.read_text()
# Replace first occurrence of "source" under "logo" block
pattern = re.compile(r'("logo"\s*:\s*\{[^\}]*?"source"\s*:\s*")([^"]*)(")', re.S)
match = pattern.search(text)
if not match:
    raise SystemExit(0)
updated = pattern.sub(lambda m: m.group(1) + str(new_logo) + m.group(3), text, count=1)
cfg.write_text(updated)
PY
