#!/bin/bash
# glass-preset.sh liquid|default [quiet] [lisible|equilibre|vitre] — transparence et flou du style par défaut.
#   default : réglages d'origine du dépôt GitHub (île opaque, fenêtres à 65 %, flou 14 / 2 passes…)
#   liquid  : « verre liquide » façon iOS 26 (île à 45 %, applis à 78 % pour rester lisibles, flou 14/3 lumineux : vibrance 0,75, luminosité 1,0 ; avant 12/12/2026 : 18/3, vibrance 0,38, luminosité 0,82)
set -uo pipefail
mode="${1:-default}"
H="$HOME/.config/Scripts/quickshell/hypr-look-set.py"
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
if [[ "$mode" == "liquid" ]]; then
    op="0.78 0.78"; size=6; passes=2; noise=0.012; con=1.02
    # Variante du flou (24/12/2026) : choisie avec Super+Ctrl+B (Scripts/hypr/flou-variante.sh, clé glassBlurVariant), givre par défaut.
    variant="$(jq -r '.glassBlurVariant // "frost"' "$FLAGS" 2>/dev/null)"
    case "$variant" in frost|haze|prism|ripple|water|aurora|drops|heat_shimmer|fluid_jar|kawase) ;; *) variant=frost ;; esac
    # Clarté (Réglages › Apparence) : opacité de l'île (kitty et Thunar la suivent) et luminosité du flou, ensemble.
    clarte="${3:-$(jq -r '.glassClarity // "equilibre"' "$FLAGS" 2>/dev/null)}"
    case "$clarte" in
        lisible) po=0.70; vib=0.45; bri=0.80; size=14; passes=3; variant=kawase ;;
        vitre)   po=0.32; vib=0.85; bri=1.05 ;;
        *)       po=0.45; vib=0.75; bri=1.0 ;;
    esac
else
    po=1;   op="0.65 0.65"; size=14; passes=2; variant=kawase; vib=0.1696; noise=0.0117; con=0.8916; bri=0.8172
fi
set_look() { python3 "$H" set "$1" "$2" >/dev/null 2>&1; }
set_look op_apps "$op"
# Type de flou : givre en verre liquide (avant l'écriture suivante, qui recharge Hyprland).
sed -i -E "s|^( +variant +)= \"[a-z_]+\",|\1= \"$variant\",|" "$HOME/.config/hypr/configs/look.lua"
# En une seule écriture : un rechargement d'Hyprland au lieu de sept.
python3 "$H" set-many blur=true "blur_size=$size" "blur_passes=$passes" "blur_vibrancy=$vib" "blur_noise=$noise" \
    "blur_contrast=$con" "blur_brightness=$bri" >/dev/null 2>&1
# Opacité de l'île (Flags.pillOpacity)
if [[ -f "$FLAGS" ]] && command -v jq >/dev/null; then
    tmp="$(mktemp)"; jq --argjson o "$po" '.pillOpacity=$o' "$FLAGS" >"$tmp" && cat "$tmp" >"$FLAGS"; rm -f "$tmp"
fi
# kitty et Thunar : transparence propre à l'appli en verre liquide (texte net), opacité Hyprland à 1.
RULES="$HOME/.config/hypr/configs/windowrules.lua"
if [[ "$mode" == "liquid" ]]; then
    sed -i -E 's|^local TERMOP = .*|local TERMOP = "1.0 1.0"|; s|^local THUNOP = .*|local THUNOP = "1.0 1.0"|' "$RULES"
else
    sed -i -E 's|^local TERMOP = .*|local TERMOP = TERM|; s|^local THUNOP = .*|local THUNOP = DIM|' "$RULES"
fi
hyprctl reload >/dev/null 2>&1
# Fonds propres à kitty et GTK/Thunar, selon le style et le verre liquide
"$HOME/.config/Scripts/pywal/generate-kitty-colors.sh" >/dev/null 2>&1
"$HOME/.config/Scripts/pywal/generate-ui-style-files.sh" >/dev/null 2>&1
if [[ "${2:-}" != "quiet" ]]; then
    if [[ "$mode" == "liquid" ]]; then
        notify-send -a "Style" -i preferences-desktop-theme-symbolic "Verre liquide activé"
    else
        notify-send -a "Style" -i preferences-desktop-theme-symbolic "Verre liquide désactivé"
    fi
fi
echo "[glass] $mode : île $po, fenêtres $op, flou $size/$passes"
