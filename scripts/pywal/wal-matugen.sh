#!/bin/bash
# Moteur de palette « matugen » pour pywal : au lieu d'extraire les couleurs
# de l'image (haishoku, colorthief…), prend le schéma Material de matugen (même
# source que l'accent de l'île, GTK et Qt) et le fait appliquer par
# `wal --theme`. Les couleurs ANSI sont des rouge/vert/jaune/bleu/magenta/cyan
# « harmonisés » par matugen sur la couleur du fond d'écran. Terminal, pywalfox,
# spicetify… suivent alors matugen, comme le reste.
#
#   wal-matugen.sh IMAGE [OUT_DIR]     (OUT_DIR par défaut : ~/.config/wal/cache)

set -euo pipefail

IMAGE="${1:-}"
OUT_DIR="${2:-${PYWAL_CACHE_DIR:-$HOME/.config/wal/cache}}"
THEME="${XDG_CACHE_HOME:-$HOME/.cache}/pywal/matugen-theme.json"

[[ -f "$IMAGE" ]] || { echo "wal-matugen: image introuvable : $IMAGE" >&2; exit 1; }
command -v matugen >/dev/null 2>&1 || { echo "wal-matugen: matugen introuvable" >&2; exit 1; }
command -v wal >/dev/null 2>&1 || { echo "wal-matugen: wal introuvable" >&2; exit 1; }

mkdir -p "$(dirname "$THEME")" "$OUT_DIR"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Couleurs sémantiques à harmoniser (matugen les rapproche de la couleur source).
cat >"$WORK/matugen.toml" <<'TOML'
[config]
[config.custom_colors]
red = "#e5484d"
green = "#46a758"
yellow = "#e0b03a"
blue = "#3e63dd"
magenta = "#ab4aba"
cyan = "#05a2c2"

[templates]
TOML

# Style choisi dans Réglages › Apparence › Matugen (MATUGEN_SCHEME pour forcer).
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
SCHEME="${MATUGEN_SCHEME:-$(jq -r '.matugenScheme // empty' "$FLAGS" 2>/dev/null || true)}"
[[ "$SCHEME" =~ ^scheme-[a-z-]+$ ]] || SCHEME="scheme-tonal-spot"

# Surfaces, texte et accent : style choisi. --source-color-index 0 = même
# couleur source que wallcolors.py (accent de l'île).
matugen image "$IMAGE" -m dark --source-color-index 0 -t "$SCHEME" \
  -j hex --dry-run >"$WORK/scheme.json" 2>/dev/null \
  || { echo "wal-matugen: matugen a échoué" >&2; exit 1; }

# Couleurs ANSI : toujours en tonal-spot, sinon un style comme expressive ou
# monochrome fait tourner les teintes (le « rouge » devient bleu, ou tout blanc).
matugen -c "$WORK/matugen.toml" image "$IMAGE" -m dark --source-color-index 0 -t scheme-tonal-spot \
  -j hex --dry-run >"$WORK/hues.json" 2>/dev/null \
  || { echo "wal-matugen: matugen a échoué (teintes ANSI)" >&2; exit 1; }

python3 -I - "$WORK/scheme.json" "$WORK/hues.json" "$IMAGE" "$THEME.tmp" <<'PY'
import json, sys

scheme, hues_file, image, out = sys.argv[1:5]
c = json.load(open(scheme))["colors"]
h = json.load(open(hues_file))["colors"]
col = lambda k: c[k]["dark"]["color"]

def lighten(h, t=0.18):
    r, g, b = (int(h[i:i + 2], 16) for i in (1, 3, 5))
    r, g, b = (round(v + (255 - v) * t) for v in (r, g, b))
    return "#%02x%02x%02x" % (r, g, b)

hues = [h[k]["dark"]["color"] for k in ("red", "green", "yellow", "blue", "magenta", "cyan")]
colors = (
    [col("surface_container"), *hues, col("on_surface_variant")]
    + [col("outline"), *[lighten(h) for h in hues], col("on_surface")]
)
theme = {
    "wallpaper": image,
    "alpha": "100",
    "special": {"background": col("surface"), "foreground": col("on_surface"),
                "cursor": col("primary")},
    "colors": {"color%d" % i: v for i, v in enumerate(colors)},
}
json.dump(theme, open(out, "w"), indent=4)
PY

mv -f "$THEME.tmp" "$THEME"

# -n pas de fond d'écran, -q silencieux, -e/-s/-t : pas de rechargement ni de séquences terminal.
wal --theme "$THEME" --out-dir "$OUT_DIR" -n -q -e -s -t
