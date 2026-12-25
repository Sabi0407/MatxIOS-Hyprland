#!/usr/bin/env bash
# generate-spicetify-colors.sh — habille Spotify avec l'extraction pywal d'origine du fond d'écran (moteur « wal », jamais matugen,
# quel que soit le moteur du terminal) : thème « Pywal » réduit à color.ini, sans CSS, extension ni application ajoutée. Lancé à chaque changement de fond ; Spotify n'est jamais redémarré,
# les nouvelles couleurs apparaissent à sa prochaine ouverture (ou Ctrl+Maj+R dans Spotify, mode développeur).
set -euo pipefail

command -v spicetify >/dev/null 2>&1 || exit 0
JSON="${XDG_CACHE_HOME:-$HOME/.cache}/wal/colors.json"
# Image du fond en cours, telle qu'analysée pour le reste du bureau (image fixe pour une vidéo).
IMG="$(jq -r '.wallpaper // empty' "$JSON" 2>/dev/null)"
[[ -f "$IMG" ]] || { echo "spicetify : fond d'écran introuvable (lu dans $JSON)" >&2; exit 1; }
# Dossier à part : ni le terminal ni la palette commune ne sont touchés.
OUT="${XDG_CACHE_HOME:-$HOME/.cache}/spicetify-pywal"
CONF="$HOME/.config/spicetify"
THEME="$CONF/Themes/Pywal"
mkdir -p "$THEME" "$OUT"   # wal échoue si son dossier de sortie n'existe pas
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/spicetify-pywal.lock"; flock 9
wal -q -n -s -t -e --backend wal --cols16 --out-dir "$OUT" -i "$IMG" >/dev/null

# Material : fond de l'île (noir pur avec « Noir profond ») à la place du fond pywal ; les accents restent ceux de pywal.
FOND=""
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
if [[ "$(jq -r '.uiStyle // "material"' "$FLAGS" 2>/dev/null)" == "material" ]]; then
    read -r FOND _ < <(python3 "$(dirname "${BASH_SOURCE[0]}")/island-surface.py" 2>/dev/null) || FOND=""
fi

python3 -I - "$OUT/colors.json" "$FOND" >"$THEME/color.ini" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
c, s = d["colors"], d["special"]
def rgb(h): return [int(h.lstrip("#")[i:i + 2], 16) for i in (0, 2, 4)]
def mix(a, b, t): return "".join("%02x" % round(x + (y - x) * t) for x, y in zip(rgb(a), rgb(b)))
bg, fg, acc = (sys.argv[2] or s["background"]), s["foreground"], c["color4"]
k = {
    "text": mix(fg, fg, 0), "subtext": mix(fg, bg, 0.30),
    "main": mix(bg, bg, 0), "main-elevated": mix(bg, fg, 0.07),
    "highlight": mix(bg, fg, 0.09), "highlight-elevated": mix(bg, fg, 0.14),
    "sidebar": mix(bg, bg, 0), "player": mix(bg, fg, 0.04), "card": mix(bg, fg, 0.06),
    "shadow": "000000", "selected-row": mix(fg, bg, 0.20),
    "button": mix(acc, acc, 0), "button-active": mix(acc, fg, 0.22), "button-disabled": mix(bg, fg, 0.30),
    "tab-active": mix(bg, acc, 0.22), "notification": mix(c["color6"], bg, 0), "notification-error": mix(c["color1"], bg, 0),
    "misc": mix(bg, fg, 0.45), "accent": mix(acc, acc, 0), "accent-active": mix(acc, fg, 0.22),
    "accent-inactive": mix(bg, acc, 0.35), "banner": mix(acc, acc, 0), "highlight-contrast": mix(bg, fg, 0.20),
}
print("[pywal]")
for n, v in k.items():
    print("%-18s = %s" % (n, v))
PY
printf '/* Couleurs seules : aucune règle CSS ajoutée. */\n' >"$THEME/user.css"

ini() { awk -F'= *' -v k="$1" '/^\[Backup\]/{b=1;next} /^\[/{b=0} b && $1 ~ "^"k" *$" {print $2; exit}' "$CONF/config-xpui.ini" 2>/dev/null; }
spicetify config current_theme Pywal color_scheme pywal inject_css 1 replace_colors 1 overwrite_assets 0 inject_theme_js 0 >/dev/null
# Spotify ou Spicetify mis à jour depuis la dernière application : on repart des fichiers d'origine.
version="$(/opt/spotify/spotify --version 2>/dev/null | sed -n 's/^Spotify version \([^,]*\).*/\1/p')"
if [[ -d /opt/spotify/Apps/xpui && "$(ini version)" == "$version"* && "$(ini with)" == "$(spicetify -v)" ]]; then
    spicetify -q -n refresh
else
    spicetify -q -n backup apply
fi
