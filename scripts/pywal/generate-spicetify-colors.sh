#!/usr/bin/env bash
# generate-spicetify-colors.sh — habille Spotify avec l'extraction pywal d'origine du fond d'écran (moteur « wal », jamais matugen,
# quel que soit le moteur du terminal) : thème « Pywal » = color.ini + un user.css léger qui suit le style de l'île (police, rayons, barre de lecture
# flottante, en-têtes aux couleurs de la palette, recherche et bouton Lecture, titres, survols, promos et pied de page masqués), sans extension ni
# application ajoutée. Lancé à chaque changement de fond ; Spotify n'est jamais redémarré, les nouvelles couleurs apparaissent à sa prochaine
# ouverture (ou Ctrl+Maj+R dans Spotify, mode développeur).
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
    # Bouton Lecture en carré arrondi, comme un bouton d'Android (16 px pour 56 px ≈ 30 %) ; en verre liquide il reste rond.
    LECTURE_CSS='.main-playButton-PlayButton, [data-testid="control-button-playpause"] { --encore-button-corner-radius: 30% !important; }'
else
    POLICE="Inter Display"; R_PANNEAU=20; R_CARTE=18; R_IMAGE=14; R_PETIT=6; R_BASE=10; R_GRAND=14
    LECTURE_CSS=""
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

/* 6. Barre de lecture flottante, comme le dock de l'île : panneau arrondi détaché des bords */
.main-nowPlayingBar-nowPlayingBar {
  background-color: var(--spice-player) !important;
  border-radius: ${R_PANNEAU}px !important;
  padding-inline: 12px !important;
}

/* 7. En-têtes aux couleurs de la palette. Spotify y met une couleur tirée de la pochette (dégradé d'en-tête, barre d'actions,
   barre du haut au défilement, rangée de filtres de l'accueil) : remplacée par un voile de l'accent. Les cartes qui portent
   leur propre jeu de couleurs (texte compris) ne sont pas touchées, leur texte resterait sinon illisible. */
:root {
  --ile-entete: color-mix(in srgb, var(--spice-accent) 24%, var(--spice-main));
  --ile-entete-bas: color-mix(in srgb, var(--spice-accent) 10%, var(--spice-main));
}
.main-entityHeader-backgroundColor:not(.main-entityHeader-overlay) { background-color: var(--ile-entete) !important; }
[style*="--background-base-min-contrast"]:not([data-testid="pip-hover-element"]) {
  --background-base: var(--ile-entete-bas) !important;
  --background-base-min-contrast: var(--ile-entete) !important;
}
[style*="--background-base-20"] { --background-base-20: rgba(var(--spice-rgb-accent), 0.16) !important; }
[style*="--background-base-70"] { --background-base-70: rgba(var(--spice-rgb-accent), 0.40) !important; }
.main-topBar-background[style*="--background-base"] { --background-base: var(--ile-entete) !important; }
[data-testid="home-page"] [style*="--background-base"]:not([style*="--background-highlight"]):not([style*="transparent"]) {
  --background-base: var(--ile-entete) !important;
}

/* 8. Recherche alignée sur la pilule de Thunar : surface tonale, contour d'accent pendant la saisie */
.main-globalNav-searchInputContainer .main-topBar-searchBar {
  background: color-mix(in srgb, var(--spice-text) 6%, var(--spice-main)) !important;
}
.main-globalNav-searchInputContainer:hover .main-topBar-searchBar {
  background: color-mix(in srgb, var(--spice-text) 10%, var(--spice-main)) !important;
  box-shadow: none !important;
}
.main-globalNav-searchInputContainer .main-topBar-searchBar:focus {
  background: color-mix(in srgb, var(--spice-accent) 12%, var(--spice-main)) !important;
  box-shadow: inset 0 0 0 2px var(--spice-accent) !important;
}

/* 9. Bouton Lecture : carré arrondi en Material (comme les tuiles de l'île), rond d'origine en verre liquide */
${LECTURE_CSS}

/* 10. Titres de page à taille Material (Spotify les grossit jusqu'à ~6rem) */
[data-testid="entityTitle"], [data-testid="entityTitle"] .main-entityHeader-titleInner,
[data-testid="adaptiveEntityTitle"], [data-testid="adaptiveEntityTitle"] * {
  font-size: clamp(2rem, 1rem + 2.5vw, 3rem) !important;
  font-weight: 700 !important;
  letter-spacing: -0.01em !important;
  line-height: 1.12 !important;
}

/* 11. Panneau « En cours de lecture » sans promos : En tournée, merch, vidéos associées. Noms internes de Spotify 1.3.12 : si une
   mise à jour les renomme, ces sections réapparaissent simplement (les vidéos restent masquées par leur variable propre). */
.jAlDVPTEcBryr8T14L7G, ._vsDd0PuiyYwvua_cj6h, .wZK06wNDjv7uw4aR5xjk,
.Root__right-sidebar [style*="--carousel-shelf-element-width"] { display: none !important; }

/* 12. Pied de page des pages (Société, liens utiles, réseaux sociaux, liens légaux, langue) */
.main-view-container__mh-footer-container, [data-testid="left-sidebar-footer"] { display: none !important; }

/* 13. Cloche « Nouveautés » de la barre du haut. Son identifiant est retiré par Spotify et sa classe est partagée avec
   « Activité des amis » (gardée) : seul son libellé la distingue. */
.Root__globalNav button[aria-label="Nouveautés"], .Root__globalNav button[aria-label="What's New"] { display: none !important; }

/* 14. Boutons rares de la barre de lecture (l'île a les commandes) : mini-lecteur, plein écran, minuterie de veille */
[data-testid="pip-toggle-button"], [data-testid="fullscreen-mode-button"], [data-testid="control-button-sleep-timer"] { display: none !important; }

/* 15. Bouton animé du fil de vidéos verticales */
[data-testid="watch-feed-entity-button"] { display: none !important; }

/* 16. Concerts et merch hors du panneau de droite : « En tournée » et merch des pages d'artiste, choix de l'artiste quand c'est
   un concert ou du merch, carrousel « Concerts » des playlists This Is (classes internes de Spotify 1.3.12 + repères de secours). */
[data-testid="artist-page"] div:has(> ul a[href^="/concert/"]),
[data-testid="artist-page"] [data-testid^="artist-pick"]:has(a[href^="/concert/"]),
[data-testid="artist-pick-merch-container"], .dPNq9YcHE7uJV_TMJuN8,
.GqLzGBDHrQXOSqBm64hS, [data-testid="playlist-page"] div:has(> h1 ~ * [data-testid="on-tour-card"]) { display: none !important; }

/* 17. « Recommandés » sous les playlists (titres, et livres audio pour les listes de livres) */
[data-testid="recommended-track"], [data-testid="recommended-books"] { display: none !important; }
CSS

# Lit une clé de config-xpui.ini : cle SECTION CLÉ.
cle() { awk -F'= *' -v s="[$1]" -v k="$2" '$0 == s {b=1; next} /^\[/ {b=0} b && $1 ~ "^"k" *$" {print $2; exit}' "$CONF/config-xpui.ini" 2>/dev/null; }
# Hors thème (25/12/2026) : pas de vérification de mise à jour (Spicetify vient de l'AUR, et ce contrôle interrogeait GitHub sans délai
# maximal à chaque changement de fond) ; « Configurer l'accueil » et « Fonctions expérimentales » retirés (jamais utilisés, moins de code
# injecté dans Spotify). Ces deux outils ne partent qu'avec « apply » (un « refresh » ne les retire pas) : fait une fois, s'ils sont encore actifs.
# Le JavaScript de Spotify n'est plus modifié (expose_apis 0) : sans extension rien ne s'en sert, et c'est la partie fragile aux mises à jour
# de Spotify. Le thème n'en dépend pas (noms de classes lisibles, couleurs, CSS et télémétrie coupée sont faits sans lui). Ce réglage est
# appliqué au moment de la sauvegarde de Spicetify : il faut repartir des fichiers d'origine (restore backup apply), une seule fois.
appliquer=0 refaire=0
[[ "$(cle AdditionalOptions home_config)" == 0 && "$(cle AdditionalOptions experimental_features)" == 0 ]] || appliquer=1
[[ "$(cle Preprocesses expose_apis)" == 0 ]] || refaire=1
spicetify config current_theme Pywal color_scheme pywal inject_css 1 replace_colors 1 overwrite_assets 0 inject_theme_js 0 \
    check_spicetify_update 0 home_config 0 experimental_features 0 expose_apis 0 >/dev/null
# Spotify ou Spicetify mis à jour depuis la dernière application : on repart des fichiers d'origine.
version="$(/opt/spotify/spotify --version 2>/dev/null | sed -n 's/^Spotify version \([^,]*\).*/\1/p')"
if [[ -d /opt/spotify/Apps/xpui && "$(cle Backup version)" == "$version"* && "$(cle Backup with)" == "$(spicetify -v)" ]]; then
    if (( refaire )); then spicetify -q -n restore backup apply
    elif (( appliquer )); then spicetify -q -n apply
    else spicetify -q -n refresh; fi
else
    spicetify -q -n backup apply
fi
