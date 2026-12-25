#!/bin/bash
set -euo pipefail

# Traduit la palette pywal courante vers le schema attendu par le singleton
# Dyn.qml d'Dynamique-island (~/.cache/dynamique-island/colors.json), pour remplacer son
# pipeline matugen par la palette pywal deja utilisee partout ailleurs.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pywal-common.sh
. "$SCRIPT_DIR/pywal-common.sh"

OUT_DIR="$HOME/.cache/dynamique-island"
OUT_FILE="$OUT_DIR/colors.json"
mkdir -p "$OUT_DIR"

if ! pywal_source_colors; then
    pywal_warn "palette introuvable, colors.json Dynamique-island non regenere."
    exit 0
fi

# Mode de palette de l'île (flags.json → paletteMode), lu ici pour que TOUS
# les appelants (pywal-sync, wallpaper.sh, ThemeSurface) fassent la même chose :
#   dark (« Sombre ») : accent pywal + fond noir profond neutre (#0a0a0a) ;
#   dynamic / manual  : colors.json appartient à wallcolors.py (matugen) → on
#                       n'y touche pas ;
#   light / static    : palette pywal brute (comportement historique).
# Options : --dark force Sombre, --pywal force la palette brute,
#           --auto (défaut) suit paletteMode.
# Avant : sans argument, le script écrivait toujours la palette brute, et
# wallpaper.sh ne l'appelait jamais → en mode Sombre, colors.json gardait
# l'accent d'un ancien fond d'écran (violet au lieu du rouge du fond actuel).
FLAGS_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
MODE_ARG="${1:---auto}"
PALETTE_MODE="$(jq -r '.paletteMode // "static"' "$FLAGS_FILE" 2>/dev/null || echo static)"
FORCE_DARK=0
case "$MODE_ARG" in
    --dark)  FORCE_DARK=1 ;;
    --light) FORCE_DARK=1 ;;   # plus de thème clair : l'ancien argument donne le thème sombre
    --pywal) FORCE_DARK=0 ;;
    *)
        case "$PALETTE_MODE" in
            dark) FORCE_DARK=1 ;;
            light) FORCE_DARK=1 ;;
            dynamic|manual)
                echo "[generate-dynamique-island-colors] mode $PALETTE_MODE : colors.json géré par wallcolors.py, inchangé"
                exit 0 ;;
        esac ;;
esac

# Fond actuel (image fixe ; une vidéo passe par sa capture) : sert à matugen.
STATE_PIC="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper"
pic="$(cat "$STATE_PIC" 2>/dev/null || true)"
case "$pic" in
    *.[Mm][Pp]4|*.[Ww][Ee][Bb][Mm]|*.[Mm][Kk][Vv]|*.[Mm][Oo][Vv])
        pic="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper-still.png" ;;
esac

# Sombre : l'accent vient désormais de matugen (wallcolors.py --black), le
# même que Thunar/GTK/Qt, sur fond noir — au lieu de la couleur 13 de pywal,
# qui ne correspondait pas aux apps. Ce script reste le point d'entrée de
# tous les appelants (wal en arrière-plan, bouton « Sombre » des réglages).
if [ "$FORCE_DARK" = 1 ]; then
    if [ -f "$pic" ]; then
        python3 "$HOME/.config/quickshell/dynamique-island/scripts/wallcolors.py" "$pic" --black
        echo "[generate-dynamique-island-colors] sombre (matugen) : accent $(jq -r .primary "$OUT_FILE" 2>/dev/null) ← $pic"
        exit 0
    fi
    pywal_warn "fond introuvable ($STATE_PIC) : repli sur l'accent pywal."
fi

# Un seul générateur à la fois (changements de fond rapprochés) : le dernier
# lancé attend le précédent puis écrit avec la palette la plus récente.
exec 9>"$OUT_DIR/.colors.lock"
flock -w 20 9 || { pywal_warn "verrou colors.json occupé, abandon."; exit 1; }
# Relire la palette APRÈS le verrou : celle lue plus haut a pu changer pendant
# l'attente (wal relancé pour un fond plus récent).
pywal_source_colors || { pywal_warn "palette introuvable après verrou."; exit 0; }

WAL_FORCE_DARK="$FORCE_DARK" \
WAL_BACKGROUND="$background" \
WAL_FOREGROUND="$foreground" \
WAL_COLOR0="${color0:-}" WAL_COLOR1="${color1:-}" WAL_COLOR2="${color2:-}" WAL_COLOR3="${color3:-}" \
WAL_COLOR4="${color4:-}" WAL_COLOR5="${color5:-}" WAL_COLOR6="${color6:-}" WAL_COLOR7="${color7:-}" \
WAL_COLOR8="${color8:-}" WAL_COLOR9="${color9:-}" WAL_COLOR10="${color10:-}" WAL_COLOR11="${color11:-}" \
WAL_COLOR12="${color12:-}" WAL_COLOR13="${color13:-}" WAL_COLOR14="${color14:-}" WAL_COLOR15="${color15:-}" \
OUT_FILE="$OUT_FILE" \
python3 <<'PYEOF'
import json
import os

def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

def rgb_to_hex(rgb):
    return "#%02x%02x%02x" % tuple(max(0, min(255, round(c))) for c in rgb)

def mix(c1, c2, t):
    a, b = hex_to_rgb(c1), hex_to_rgb(c2)
    return rgb_to_hex(tuple(a[i] + (b[i] - a[i]) * t for i in range(3)))

bg = os.environ.get("WAL_BACKGROUND") or "#111319"
fg = os.environ.get("WAL_FOREGROUND") or "#e6ebf2"
colors = [os.environ.get(f"WAL_COLOR{i}", "") for i in range(16)]

if os.environ.get("WAL_FORCE_DARK") == "1":
    bg = "#0a0a0a"

def pick_accent():
    for i in (13, 14, 4, 6, 10, 2, 9, 11, 12):
        if colors[i]:
            return colors[i]
    return fg

primary = pick_accent()

data = {
    "surface": bg,
    "surface_container": mix(bg, fg, 0.06),
    "surface_container_low": mix(bg, fg, 0.03),
    "surface_container_high": mix(bg, fg, 0.10),
    "surface_container_highest": mix(bg, fg, 0.15),
    "primary": primary,
    "primary_container": mix(primary, "#000000", 0.55),
    "on_primary_container": mix(fg, primary, 0.15),
    "outline": mix(bg, fg, 0.35),
    "outline_variant": mix(bg, fg, 0.20),
    "cream": fg,
    "bright": mix(fg, "#ffffff", 0.3),
    "subtle": mix(fg, bg, 0.25),
    "dim": mix(fg, bg, 0.45),
    "faint": mix(fg, bg, 0.6),
    "icon_dim": mix(fg, bg, 0.3),
    "tick_rest": mix(fg, bg, 0.35),
}

import re, tempfile
bad = [k for k, v in data.items() if not re.fullmatch(r"#[0-9a-fA-F]{6}", v)]
if bad:
    raise SystemExit("couleurs invalides : " + ", ".join(bad))

# Écriture atomique : le FileView de l'île (watchChanges) ne doit jamais lire
# un JSON à moitié écrit.
out = os.environ["OUT_FILE"]
fd, tmp = tempfile.mkstemp(dir=os.path.dirname(out), prefix=".colors.", suffix=".json")
with os.fdopen(fd, "w") as f:
    json.dump(data, f, indent=2)
os.chmod(tmp, 0o644)
os.replace(tmp, out)
print("[generate-dynamique-island-colors] accent", primary, "fond", bg)
PYEOF

echo "[generate-dynamique-island-colors] ecrit -> $OUT_FILE (mode ${PALETTE_MODE}, sombre=${FORCE_DARK})"
