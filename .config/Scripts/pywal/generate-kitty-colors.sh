#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pywal-common.sh
. "$SCRIPT_DIR/pywal-common.sh"

TARGET="$HOME/.config/kitty/colors.conf"

hex_to_luma() {
    local hex="${1#\#}"
    if [[ ${#hex} -ne 6 ]]; then
        echo 0
        return
    fi
    local r=$((16#${hex:0:2}))
    local g=$((16#${hex:2:2}))
    local b=$((16#${hex:4:2}))
    echo $(( (r * 299 + g * 587 + b * 114) / 1000 ))
}

# Une palette pywal issue d'un fond sombre donne des couleurs ANSI (1-6, 9-14)
# quasi identiques au fond : la coloration syntaxique du shell (commandes en
# "vert", erreurs en "rouge"...) devenait invisible. On garde la teinte pywal
# et on la rapproche du foreground par pas de 5 % jusqu'a un contraste de
# luminance minimal contre le fond.
hex_mix() {
    local a="${1#\#}" b="${2#\#}" p="$3"
    local ar=$((16#${a:0:2})) ag=$((16#${a:2:2})) ab=$((16#${a:4:2}))
    local br=$((16#${b:0:2})) bg=$((16#${b:2:2})) bb=$((16#${b:4:2}))
    printf '#%02x%02x%02x\n' \
        $(( (ar * (100 - p) + br * p) / 100 )) \
        $(( (ag * (100 - p) + bg * p) / 100 )) \
        $(( (ab * (100 - p) + bb * p) / 100 ))
}

ensure_contrast() {
    local color="$1" min_diff="$2" bg_l fg_l cur p diff
    [[ "$color" =~ ^#[0-9a-fA-F]{6}$ ]] || { printf '%s\n' "$color"; return; }
    bg_l="$(hex_to_luma "$background")"
    for p in $(seq 0 5 100); do
        cur="$(hex_mix "$color" "$foreground" "$p")"
        diff=$(( $(hex_to_luma "$cur") - bg_l ))
        (( diff < 0 )) && diff=$(( -diff ))
        if (( diff >= min_diff )); then
            printf '%s\n' "$cur"
            return
        fi
    done
    printf '%s\n' "$foreground"
}

pick_accent() {
    local value
    for value in "${color10:-}" "${color9:-}" "${color2:-}" "${color14:-}" "${color13:-}" "${color11:-}" "${color4:-}"; do
        if [[ -n "$value" ]]; then
            printf '%s\n' "$value"
            return
        fi
    done
    printf '#ffffff\n'
}

pywal_source_colors || true
if [[ "${PYWAL_COLORS_STATUS:-1}" -ne 0 ]]; then
    echo "[generate-kitty-colors] Palette pywal introuvable." >&2
    exit 1
fi

accent_hex="$(pick_accent)"
cursor_hex="${cursor:-$accent_hex}"
# Curseur et sélection sur l'accent matugen de l'île (même que GTK/Qt/mpv,
# bordures) ; les 16 couleurs ANSI restent pywal (un terminal en a besoin).
if m="$(matugen_color primary)" && [[ -n "$m" ]]; then
    accent_hex="$m"; cursor_hex="$m"
fi
# Contraste minimal (sur 255) : 105 pour les couleurs de texte, 70 pour
# color8 (gris des suggestions, volontairement discret mais lisible).
for _n in 1 2 3 4 5 6 9 10 11 12 13 14; do
    _v="color$_n"
    printf -v "$_v" '%s' "$(ensure_contrast "${!_v}" 105)"
done
color8="$(ensure_contrast "$color8" 70)"
accent_hex="$(ensure_contrast "$accent_hex" 105)"
cursor_hex="$(ensure_contrast "$cursor_hex" 105)"
# Surfaces Material (matugen) : fond, texte et onglets ; les 16 ANSI restent pywal.
tab_active_bg="$accent_hex"; tab_active_fg="${background}"
tab_inactive_bg="${background}"; tab_inactive_fg="${foreground}"
_pill="$HOME/.cache/dynamique-island/colors.json"
if command -v jq >/dev/null 2>&1 && [[ -s "$_pill" ]]; then
    _s="$(jq -r '.surface // empty' "$_pill")"; _c="$(jq -r '.cream // empty' "$_pill")"
    _h="$(jq -r '.surface_container_high // empty' "$_pill")"; _d="$(jq -r '.subtle // empty' "$_pill")"
    if [[ "$_s" =~ ^#[0-9a-fA-F]{6}$ && "$_c" =~ ^#[0-9a-fA-F]{6}$ ]]; then
        background="$_s"; foreground="$_c"
        tab_active_bg="$accent_hex"; tab_active_fg="$_s"
        [[ "$_h" =~ ^#[0-9a-fA-F]{6}$ ]] && tab_inactive_bg="$_h" || tab_inactive_bg="$_s"
        [[ "$_d" =~ ^#[0-9a-fA-F]{6}$ ]] && tab_inactive_fg="$_d" || tab_inactive_fg="$_c"
    fi
fi
bg_hex="${background:-#000000}"
bg_luma="$(hex_to_luma "$bg_hex")"
# Lisibilité prioritaire : on garde une légère transparence, sans voile excessif.
opacity_min="${KITTY_OPACITY_MIN:-0.95}"
opacity_max="${KITTY_OPACITY_MAX:-0.99}"
ui_style="$(jq -r '.uiStyle // "material"' "${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json" 2>/dev/null || echo material)"
[[ "$ui_style" == "classic" ]] || { opacity_min=1; opacity_max=1; }
opacity="$(awk -v l="$bg_luma" -v min="$opacity_min" -v max="$opacity_max" 'BEGIN { o=min + (l/255)*(max-min); if (o < min) o=min; if (o > max) o=max; printf "%.2f", o }')"

# Fond de kitty = fond de l'île (même couleur, même opacité que les fenêtres de l'île) : voir island-surface.py.
isl_need=0.5
if read -r isl_bg isl_a isl_need < <(python3 "$SCRIPT_DIR/island-surface.py" 2>/dev/null); then
    background="$isl_bg"
    opacity="$isl_a"
fi
# Style « verre » (terminal-glass.sh) : fond translucide flouté par Hyprland et marge plus large ; coupé : opacité d'origine.
if [[ -e "${XDG_STATE_HOME:-$HOME/.local/state}/terminal-glass.disabled" ]]; then
    : >"$HOME/.config/kitty/glass.conf"
    # Material : le terminal reste translucide (le flou de Hyprland fait le reste) au lieu d'être un aplat opaque.
    [[ "$ui_style" == "classic" ]] || opacity="${KITTY_MATERIAL_OPACITY:-0.85}"
else
    # Jamais sous le seuil de lisibilité du fond d'écran (island-surface.py : need) : sur un fond clair, 72 % laissait le texte
    # secondaire à ~2:1. Fond sombre : 0,72 comme avant.
    opacity="$(awk -v a="${KITTY_GLASS_OPACITY:-0.72}" -v n="${isl_need:-0.5}" 'BEGIN { printf "%.2f", (n > a) ? n : a }')"
    printf 'window_padding_width 22\n' >"$HOME/.config/kitty/glass.conf"
fi
cat >"$TARGET" <<EOF
foreground         ${foreground}
background         ${background}
background_opacity ${opacity}
cursor             ${cursor_hex}

active_tab_foreground     ${tab_active_fg}
active_tab_background     ${tab_active_bg}
inactive_tab_foreground   ${tab_inactive_fg}
inactive_tab_background   ${tab_inactive_bg}
tab_bar_background        ${background}

active_border_color   ${accent_hex}
inactive_border_color ${tab_inactive_bg}
bell_border_color     ${color1}

color0       ${color0}
color8       ${color8}
color1       ${color1}
color9       ${color9}
color2       ${color2}
color10      ${color10}
color3       ${color3}
color11      ${color11}
color4       ${color4}
color12      ${color12}
color5       ${color5}
color13      ${color13}
color6       ${color6}
color14      ${color14}
color7       ${color7}
color15      ${color15}

# Surcharges ajoutées par generate-kitty-colors.sh
selection_background ${accent_hex}
selection_foreground ${background}
cursor ${accent_hex}
EOF

if command -v kitty >/dev/null 2>&1; then
    # Chaque fenêtre kitty écoute sur son propre socket (/tmp/kitty-<pid>,
    # via listen_on dans kitty.conf) : ce script tourne hors de tout
    # terminal kitty, donc `kitty @` sans --to ne trouve rien (pas de TTY
    # à lire, pas de KITTY_LISTEN_ON dans son propre environnement).
    #
    # load-config plutôt que set-colors : set-colors ne pousse que la
    # palette de texte (color0-15, foreground/background/cursor/selection),
    # jamais active_border_color/inactive_border_color/bell_border_color —
    # limitation connue de kitty (issue kovidgoyal/kitty#1957), donc les
    # bordures restaient figées à l'ancienne couleur tant qu'on ne relançait
    # pas kitty à la main. load-config relit kitty.conf comme au démarrage
    # (qui inclut colors.conf PUIS theme-override.conf, cf. kitty.conf) :
    # bordures, opacité et overrides suivent tous d'un coup, sans dupliquer
    # ici la logique de priorité de l'override.
    shopt -s nullglob
    for sock in /tmp/kitty-*; do
        [[ -S "$sock" ]] || continue
        kitty @ --to "unix:$sock" load-config >/dev/null 2>&1 || true
    done
    shopt -u nullglob
fi
