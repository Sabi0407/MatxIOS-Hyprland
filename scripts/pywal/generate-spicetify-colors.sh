#!/usr/bin/env bash
# generate-spicetify-colors.sh — habille Spotify avec l'extraction pywal d'origine du fond d'écran (moteur « wal », jamais matugen,
# quel que soit le moteur du terminal) : thème « Pywal » = color.ini + un user.css léger qui suit le style de l'île (police, rayons, barre de lecture, survols,
# boutons promotionnels masqués), sans extension ni application ajoutée. Lancé à chaque changement de fond ; Spotify n'est jamais redémarré,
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
STYLE="$(jq -r '.uiStyle // "material"' "$FLAGS" 2>/dev/null || echo material)"
if [[ "$STYLE" == "material" ]]; then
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
# Habillage de la DA : rayons d'Android en Material, plus ronds en verre liquide. Chaque bloc est indépendant ; un élément renommé
# par une mise à jour de Spotify ne fait que perdre son bloc.
if [[ "$STYLE" == "material" ]]; then
    POLICE="Roboto Flex"; R_PANNEAU=16; R_CARTE=16; R_IMAGE=12; R_PETIT=4; R_BASE=8; R_GRAND=12
else
    POLICE="Inter Display"; R_PANNEAU=20; R_CARTE=18; R_IMAGE=14; R_PETIT=6; R_BASE=10; R_GRAND=14
fi
cat >"$THEME/user.css" <<CSS
/* Généré par generate-spicetify-colors.sh (style : $STYLE) : ne pas modifier à la main. */

/* 1. Police de l'île */
:root {
  --encore-body-font-stack: "$POLICE", var(--fallback-fonts, sans-serif) !important;
  --encore-title-font-stack: "$POLICE", var(--fallback-fonts, sans-serif) !important;
  --encore-variable-font-stack: "$POLICE", var(--fallback-fonts, sans-serif) !important;
}
body, button, input, textarea { font-family: "$POLICE", var(--fallback-fonts, sans-serif) !important; }

/* 2. Coins arrondis */
:root {
  --encore-corner-radius-smaller: ${R_PETIT}px !important;
  --encore-corner-radius-base: ${R_BASE}px !important;
  --encore-corner-radius-larger: ${R_GRAND}px !important;
}
.Root__nav-bar, .Root__main-view, .Root__right-sidebar-overlayWrapper, .Root__right-sidebar-peek { border-radius: ${R_PANNEAU}px !important; }
.main-card-card { border-radius: ${R_CARTE}px !important; }
.main-entityHeader-image, .main-entityHeader-imageContainerNew { border-radius: ${R_IMAGE}px !important; }
.main-nowPlayingWidget-coverArtContainer, .main-nowPlayingWidget-coverArtButton,
.main-trackList-rowImagePlayPauseButton { border-radius: ${R_BASE}px !important; }

/* 3. Barre de lecture et volume façon île */
.playback-bar .progress-bar, .volume-bar .progress-bar {
  --progress-bar-height: 6px !important;
  --fg-color: var(--spice-accent) !important;
  --is-active-fg-color: var(--spice-accent) !important;
  --bg-color: rgba(var(--spice-rgb-accent), 0.24) !important;
}
.playback-bar .progress-bar__slider, .volume-bar .progress-bar__slider { background-color: var(--spice-accent) !important; }

/* 4. Moins de bruit */
button[aria-label="Passer à Premium"], button[aria-label="Upgrade to Premium"],
[data-testid="home-dsa-message-banner"], [data-testid="concert-promo"] { display: none !important; }

/* 5. Survols Material, piste en cours, barres de défilement fines */
.main-trackList-trackListRow:hover { background-color: rgba(var(--spice-rgb-text), 0.08) !important; }
.main-trackList-trackListRow:active, .main-trackList-trackListRow.main-trackList-selected { background-color: rgba(var(--spice-rgb-text), 0.12) !important; }
.main-trackList-trackListRow.main-trackList-active { background-color: rgba(var(--spice-rgb-accent), 0.16) !important; }
.main-card-card:hover {
  background-color: var(--spice-player) !important;
  background-image: linear-gradient(rgba(var(--spice-rgb-text), 0.08), rgba(var(--spice-rgb-text), 0.08)) !important;
}
.os-scrollbar {
  --os-size: 8px !important;
  --os-handle-border-radius: 9999px !important;
  --os-handle-bg: rgba(var(--spice-rgb-text), 0.22) !important;
  --os-handle-bg-hover: rgba(var(--spice-rgb-text), 0.34) !important;
  --os-handle-bg-active: rgba(var(--spice-rgb-text), 0.44) !important;
}
CSS

ini() { awk -F'= *' -v k="$1" '/^\[Backup\]/{b=1;next} /^\[/{b=0} b && $1 ~ "^"k" *$" {print $2; exit}' "$CONF/config-xpui.ini" 2>/dev/null; }
spicetify config current_theme Pywal color_scheme pywal inject_css 1 replace_colors 1 overwrite_assets 0 inject_theme_js 0 >/dev/null
# Spotify ou Spicetify mis à jour depuis la dernière application : on repart des fichiers d'origine.
version="$(/opt/spotify/spotify --version 2>/dev/null | sed -n 's/^Spotify version \([^,]*\).*/\1/p')"
if [[ -d /opt/spotify/Apps/xpui && "$(ini version)" == "$version"* && "$(ini with)" == "$(spicetify -v)" ]]; then
    spicetify -q -n refresh
else
    spicetify -q -n backup apply
fi
