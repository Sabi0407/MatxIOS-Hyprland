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
# Verre liquide : contour et lueur discrets, pour ne pas cerner les fenêtres d'un trait vif.
BORDER_A="ff"; GLOW_A="55"
[[ "$ui_style" == "classic" ]] && { BORDER_A="80"; GLOW_A="22"; }
ACTIVE_COLOR1="$(hypr_rgba "$ACCENT1_HEX" "$BORDER_A")"
ACTIVE_COLOR2="$(hypr_rgba "$ACCENT2_HEX" "$BORDER_A")"
# Fenêtre sans focus : ni bordure ni lueur colorée (alpha 00) ; seule la fenêtre active porte la couleur d'accent.
INACTIVE_COLOR="$(hypr_rgba "$INACTIVE_HEX" "00")"
ACTIVE_BORDER="$ACTIVE_COLOR1 $ACTIVE_COLOR2 45deg"
# Lueur : la même couleur, très atténuée (la bordure reste le seul trait franc de la fenêtre active).
GLOW_COLOR1="$(hypr_rgba "$ACCENT1_HEX" "$GLOW_A")"
GLOW_COLOR2="$(hypr_rgba "$ACCENT2_HEX" "$GLOW_A")"
# Rôles Material 3 de matugen (22/12/2026), comme sur Android : flottantes = secondaire, groupes et épinglées = tertiaire,
# urgence = erreur. Absents (palette de secours) : anciennes teintes décalées et couleur tirée du fond.
M3_SECONDARY="$(matugen_color secondary || true)"
M3_TERTIARY="$(matugen_color tertiary || true)"
M3_ON_TERTIARY="$(matugen_color on_tertiary || true)"
M3_ERROR="$(matugen_color error || true)"
M3_TAB_OFF="$(matugen_color surface_container_high || true)"
M3_ON_SURFACE_VARIANT="$(matugen_color on_surface_variant || true)"
# Fenêtres groupées : une autre teinte du fond d'écran, pour reconnaître un groupe d'un coup d'œil.
WALL="$(head -n 1 "${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper" 2>/dev/null || true)"
case "${WALL##*.}" in mp4|MP4|webm|WEBM|mkv|MKV|mov|MOV) WALL="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper-still.png" ;; esac
if [[ -n "$M3_TERTIARY" ]]; then
    GROUP_HEX="$M3_TERTIARY"
else
    GROUP_HEX="$(python3 "$SCRIPT_DIR/group-color.py" "$ACCENT1_HEX" "$WALL" 2>/dev/null || echo '#e8a0bf')"
fi
GROUP_ON="$(hypr_rgba "$GROUP_HEX" "ff")"
GROUP_BORDER_OFF="$(hypr_rgba "$GROUP_HEX" "66")"
GROUP_TAB_OFF="rgba(1c1c1df0)"      # onglets inactifs : fond sombre plein, titre clair
[[ -n "$M3_TAB_OFF" ]] && GROUP_TAB_OFF="$(hypr_rgba "$M3_TAB_OFF" "f0")"
# Titres des onglets : « on_tertiary » sur l'onglet actif, « on_surface_variant » sur les autres (rôles M3).
GROUP_TEXT=""
[[ -n "$M3_ON_TERTIARY" ]] && GROUP_TEXT+=", text_color = '$(hypr_rgba "$M3_ON_TERTIARY" "ff")'"
[[ -n "$M3_ON_SURFACE_VARIANT" ]] && GROUP_TEXT+=", text_color_inactive = '$(hypr_rgba "$M3_ON_SURFACE_VARIANT" "ff")'"
GROUP_LUA="hl.config({ group = { col = { border_active = '${GROUP_ON}', border_inactive = '${GROUP_BORDER_OFF}', border_locked_active = '${GROUP_ON}', border_locked_inactive = '${GROUP_BORDER_OFF}' }, groupbar = { col = { active = '${GROUP_ON}', inactive = '${GROUP_TAB_OFF}', locked_active = '${GROUP_ON}', locked_inactive = '${GROUP_TAB_OFF}' }${GROUP_TEXT} } } })"

# Fenêtres flottantes : bordure d'une autre teinte (accent décalé de 40° sur le cercle chromatique), pour distinguer d'un coup
# d'œil ce qui flotte de ce qui est tuilé. Le groupe garde sa propre couleur (GROUP_HEX), tirée du fond d'écran.
# Teinte décalée de $2 degrés sur le cercle chromatique (même luminosité et saturation que l'accent $1).
decaler_teinte() {
    python3 - "$1" "$2" <<'PY' 2>/dev/null || echo "$1"
import colorsys, sys
h = sys.argv[1].lstrip("#")
r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
hh, l, s = colorsys.rgb_to_hls(r, g, b)
r, g, b = colorsys.hls_to_rgb((hh + float(sys.argv[2]) / 360) % 1.0, l, s)
print("#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255)))
PY
}
FLOAT_HEX="${M3_SECONDARY:-$(decaler_teinte "$ACCENT1_HEX" 40)}"
# Fenêtre épinglée (Super+… pin) : autre teinte encore (-40°). Fenêtre en urgence : à l'opposé de l'accent (+180°).
PIN_HEX="${M3_TERTIARY:-$(decaler_teinte "$ACCENT1_HEX" 320)}"
URGENT_HEX="${M3_ERROR:-$(decaler_teinte "$ACCENT1_HEX" 180)}"
FLOAT_BORDER="$(hypr_rgba "$FLOAT_HEX" "$BORDER_A")"
PIN_BORDER="$(hypr_rgba "$PIN_HEX" "$BORDER_A")"
URGENT_COLOR="$(hypr_rgba "$URGENT_HEX" "ff")"
# Ombre portée de la fenêtre active : l'accent très atténué au lieu du noir (inactive : reste noire, voir look.lua).
SHADOW_COLOR="$(hypr_rgba "$ACCENT1_HEX" "50")"
# Material : ombre noire neutre (rôle « shadow » de M3). La lueur suit Réglages › Fenêtres dans les deux styles.
GLOW_LUA=""
if [[ "$ui_style" != "classic" ]]; then
    # Élévation en plus de la bordure : ombre nette sur la fenêtre active,
    # légère sur les autres.
    SHADOW_COLOR="rgba(00000080)"
    # Lueur gardée (22/12/2026, demande de l'utilisateur : la fenêtre active doit se voir d'un coup d'œil).
    GLOW_LUA="hl.config({ decoration = { shadow = { color_inactive = 'rgba(00000030)' } } })"
fi
# Dégradé tournant (animation borderangle de look.lua) : seulement si la bordure est un vrai dégradé.
if [[ "$ACCENT1_HEX" != "$ACCENT2_HEX" ]]; then BORDER_LOOP="true"; else BORDER_LOOP="false"; fi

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
            color          = { colors = { "${GLOW_COLOR1}", "${GLOW_COLOR2}" }, angle = 45 },
            color_inactive = { colors = { "${INACTIVE_COLOR}" }, angle = 0 },
        },
    },
})
${GROUP_LUA}
-- Ombre (noire en Material, accent en verre liquide), bordures des flottantes (secondaire) et épinglées (tertiaire), dégradé tournant si dégradé.
hl.config({ decoration = { shadow = { color = "${SHADOW_COLOR}" } } })
hl.window_rule({ name = "float-bordure", match = { float = true }, border_color = "${FLOAT_BORDER}" })
hl.window_rule({ name = "pin-bordure", match = { pin = true }, border_color = "${PIN_BORDER}", border_size = 2 })
-- Lu par configs/urgence.lua (clignotement d'une fenêtre qui demande l'attention).
-- secondaire / tertiaire / erreur : rôles M3 (hex sans #), lus par windowrules.lua (repères navigation privée et root).
HYPR_COULEURS = { urgence = "${URGENT_COLOR}", secondaire = "${FLOAT_HEX#\#}", tertiaire = "${PIN_HEX#\#}", erreur = "${URGENT_HEX#\#}" }
${GLOW_LUA}
hl.animation({ leaf = "borderangle", enabled = ${BORDER_LOOP}, speed = 40, bezier = "lineaire", style = "loop" })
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
            hyprctl eval "hl.config({ decoration = { glow = { color = { colors = {'${GLOW_COLOR1}', '${GLOW_COLOR2}'}, angle = 45 } } } })" >/dev/null 2>&1 || true
        XDG_RUNTIME_DIR="$runtime_dir" HYPRLAND_INSTANCE_SIGNATURE="$sig" hyprctl eval "$GROUP_LUA" >/dev/null 2>&1 || true
        XDG_RUNTIME_DIR="$runtime_dir" HYPRLAND_INSTANCE_SIGNATURE="$sig" \
            hyprctl eval "hl.config({ decoration = { shadow = { color = '${SHADOW_COLOR}' } } })" >/dev/null 2>&1 || true
        [[ -n "$GLOW_LUA" ]] && XDG_RUNTIME_DIR="$runtime_dir" HYPRLAND_INSTANCE_SIGNATURE="$sig" hyprctl eval "$GLOW_LUA" >/dev/null 2>&1 || true
        XDG_RUNTIME_DIR="$runtime_dir" HYPRLAND_INSTANCE_SIGNATURE="$sig" \
            hyprctl eval "hl.config({ decoration = { glow = { color_inactive = { colors = {'${INACTIVE_COLOR}'}, angle = 0 } } } })" >/dev/null 2>&1 || true
        echo "Couleurs appliquées à chaud"
    fi
fi

echo ""
echo " Couleurs appliquées :"
echo "   Active border: $ACTIVE_BORDER"
echo "   Inactive border: $INACTIVE_COLOR"
