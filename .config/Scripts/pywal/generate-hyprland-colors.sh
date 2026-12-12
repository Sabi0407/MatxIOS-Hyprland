#!/bin/bash
set -euo pipefail

PATH="$HOME/.local/bin:/usr/local/bin:/usr/bin:/usr/sbin:/bin:${PATH:-}"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pywal-common.sh
. "$SCRIPT_DIR/pywal-common.sh"

HYPR_CONFIG="$HOME/.config/hypr/configs/look.lua"

if ! pywal_source_colors; then
    pywal_warn "Pywal n'a pas encore généré de palette, utilisation des couleurs de secours."
fi

hypr_rgba() {
    local hex="${1#\#}"
    local alpha="${2:-ff}"
    printf 'rgba(%s%s)\n' "$hex" "$alpha"
}

ACCENT1_HEX="$(get_accent_primary)"
ACCENT2_HEX="$(get_accent_secondary)"
INACTIVE_HEX="$(fallback background)"
# Accent matugen de l'île (même que GTK/Qt/mpv) s'il existe : dégradé de
# l'accent vers sa variante claire, bordure inactive = surface de l'île.
if m1="$(matugen_color primary)" && [[ -n "$m1" ]]; then
    ACCENT1_HEX="$m1"
    ACCENT2_HEX="$(matugen_color primary_container)"; ACCENT2_HEX="${ACCENT2_HEX:-$m1}"
    INACTIVE_HEX="$(matugen_color surface_container_high)"; INACTIVE_HEX="${INACTIVE_HEX:-$(fallback background)}"
fi
# Style Material : bordure unie (pas de dégradé) ; style classique : dégradé accent -> variante.
ui_style="$(jq -r '.uiStyle // "material"' "${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json" 2>/dev/null || echo material)"
[[ "$ui_style" == "classic" ]] || ACCENT2_HEX="$ACCENT1_HEX"
ACTIVE_COLOR1="$(hypr_rgba "$ACCENT1_HEX" "ff")"
ACTIVE_COLOR2="$(hypr_rgba "$ACCENT2_HEX" "ff")"
# Fenêtre sans focus : ni bordure ni lueur colorée (alpha 00) ; seule la fenêtre active porte la couleur d'accent.
INACTIVE_COLOR="$(hypr_rgba "$INACTIVE_HEX" "00")"
ACTIVE_BORDER="$ACTIVE_COLOR1 $ACTIVE_COLOR2 45deg"

echo " Génération des couleurs Hyprland avec pywal..."
echo "   Accent primaire: $ACCENT1_HEX"
echo "   Accent secondaire: $ACCENT2_HEX"
echo "   Inactive border: $INACTIVE_HEX"

# Fichier Lua chargé par configs/look.lua.
# IMPORTANT : la config Hyprland est en Lua, elle ne peut pas « source » un
# .conf hyprlang. L'ancienne version écrivait un pywal-colors.conf que rien
# ne lisait : les bordures repassaient au violet codé en dur de look.lua à
# chaque « hyprctl reload ». On écrit donc du Lua, chargé au démarrage.
COLORS_LUA="$HOME/.config/hypr/configs/runtime/pywal-colors.lua"

cat > "$COLORS_LUA" <<EOF
-- Généré automatiquement par generate-hyprland-colors.sh — ne pas éditer.
-- Chargé par configs/look.lua. Wallpaper : ${PYWAL_WALLPAPER:-inconnu}
hl.config({
    general = {
        col = {
            active_border   = { colors = { "${ACTIVE_COLOR1}", "${ACTIVE_COLOR2}" }, angle = 45 },
            inactive_border = { colors = { "${INACTIVE_COLOR}" }, angle = 0 },
        },
    },
    decoration = {
        -- Même dégradé que active_border : le glow interne prolonge la
        -- bordure vers l'intérieur de la fenêtre au lieu d'ajouter une
        -- couleur arbitraire.
        glow = {
            color          = { colors = { "${ACTIVE_COLOR1}", "${ACTIVE_COLOR2}" }, angle = 45 },
            color_inactive = { colors = { "${INACTIVE_COLOR}" }, angle = 0 },
        },
    },
})
EOF

echo "Couleurs écrites dans $COLORS_LUA"

# Application immédiate, sans reload : garde les couleurs synchro avec le
# wallpaper dès le changement. Le fichier Lua ci-dessus assure la persistance.
if command -v hyprctl >/dev/null 2>&1; then
    runtime_dir="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
    sig="${HYPRLAND_INSTANCE_SIGNATURE:-}"
    if [[ -z "$sig" ]]; then
        sig="$(ls -1 "$runtime_dir/hypr" 2>/dev/null | head -n 1 || true)"
    fi
    if [[ -n "$sig" ]]; then
        XDG_RUNTIME_DIR="$runtime_dir" HYPRLAND_INSTANCE_SIGNATURE="$sig" \
            hyprctl eval "hl.config({ general = { col = { active_border = { colors = {'${ACTIVE_COLOR1}', '${ACTIVE_COLOR2}'}, angle = 45 } } } })" >/dev/null 2>&1 || true
        XDG_RUNTIME_DIR="$runtime_dir" HYPRLAND_INSTANCE_SIGNATURE="$sig" \
            hyprctl eval "hl.config({ general = { col = { inactive_border = { colors = {'${INACTIVE_COLOR}'}, angle = 0 } } } })" >/dev/null 2>&1 || true
        XDG_RUNTIME_DIR="$runtime_dir" HYPRLAND_INSTANCE_SIGNATURE="$sig" \
            hyprctl eval "hl.config({ decoration = { glow = { color = { colors = {'${ACTIVE_COLOR1}', '${ACTIVE_COLOR2}'}, angle = 45 } } } })" >/dev/null 2>&1 || true
        XDG_RUNTIME_DIR="$runtime_dir" HYPRLAND_INSTANCE_SIGNATURE="$sig" \
            hyprctl eval "hl.config({ decoration = { glow = { color_inactive = { colors = {'${INACTIVE_COLOR}'}, angle = 0 } } } })" >/dev/null 2>&1 || true
        echo "Couleurs appliquées à chaud"
    fi
fi

echo ""
echo " Couleurs appliquées :"
echo "   Active border: $ACTIVE_BORDER"
echo "   Inactive border: $INACTIVE_COLOR"
