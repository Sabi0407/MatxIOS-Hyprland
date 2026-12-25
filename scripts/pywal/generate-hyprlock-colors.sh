#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pywal-common.sh
. "$SCRIPT_DIR/pywal-common.sh"

OUT_DIR="$HOME/.config/hypr/colors"
OUT_FILE="$OUT_DIR/hyprlock-colors.conf"
mkdir -p "$OUT_DIR"

fallback_hour="#ffb86c"
fallback_minute="#8be9fd"
fallback_second="#f8f8f2"
fallback_label="#ff79c6"

pick_accent() {
    local value
    for value in "${color10:-}" "${color9:-}" "${color2:-}" "${color14:-}" "${color13:-}" "${color11:-}" "${color4:-}"; do
        if [[ -n "$value" ]]; then
            printf '%s\n' "$value"
            return
        fi
    done
    printf '%s\n' "$fallback_hour"
}

if m="$(matugen_color primary)" && [[ -n "$m" ]]; then
    # Accent matugen de l'île (même que GTK/Qt/mpv/bordures).
    pywal_source_colors || true
    accent_hex="$m"
    hour_hex="$accent_hex"
    minute_hex="$accent_hex"
    second_hex="$accent_hex"
    label_hex="$accent_hex"
elif pywal_source_colors; then
    accent_hex="$(pick_accent)"
    hour_hex="$accent_hex"
    minute_hex="$accent_hex"
    second_hex="$accent_hex"
    label_hex="$accent_hex"
else
    pywal_warn "palette introuvable, utilisation des couleurs de secours."
    hour_hex="$fallback_hour"
    minute_hex="$fallback_minute"
    second_hex="$fallback_second"
    label_hex="$fallback_label"
fi

hour_rgba="$(pywal_hex_to_rgba "$hour_hex" "1.0")"
minute_rgba="$(pywal_hex_to_rgba "$minute_hex" "1.0")"
second_rgba="$(pywal_hex_to_rgba "$second_hex" "1.0")"
label_rgba="$(pywal_hex_to_rgba "$label_hex" "1.0")"

# Palette de l'île (matugen) pour TOUT l'écran de verrouillage : texte, fond, accent, état. Sans palette de l'île :
# repli sur pywal (couleurs 15 / 7 / 0 / 10), comme avant.
lock_pick() { local v; v="$(matugen_color "$1" || true)"; [[ -n "$v" ]] && printf '%s' "$v" || printf '%s' "${2:-}"; }
text_hex="$(lock_pick cream "${color15:-#e6e1e9}")"
subtle_hex="$(lock_pick subtle "${color7:-#a7a3aa}")"
bg_hex="$(lock_pick surface "${color0:-#0a0a0a}")"
surf_hex="$(lock_pick surface_container_high "${color0:-#1c1c1d}")"
accent2_hex="$(lock_pick primary "$hour_hex")"
{
    echo "# Couleurs de l'écran de verrouillage (nom historique « hyprlock ») générées automatiquement ($(date))"
    printf '$lock_text = %s\n' "$(pywal_hex_to_rgba "$text_hex" "1.0")"
    printf '$lock_subtle = %s\n' "$(pywal_hex_to_rgba "$subtle_hex" "1.0")"
    printf '$lock_bg = %s\n' "$(pywal_hex_to_rgba "$bg_hex" "1.0")"
    printf '$lock_surface = %s\n' "$(pywal_hex_to_rgba "$surf_hex" "1.0")"
    printf '$lock_accent = %s\n' "$(pywal_hex_to_rgba "$accent2_hex" "1.0")"
    # Heure / date / secondes en Glass : exactement l'accent de l'île (celui des tuiles de la carte Wi-Fi).
    printf '$glass_hour = %s\n' "$(pywal_hex_to_rgba "$hour_hex" "1.0")"
    printf '$glass_minute = %s\n' "$(pywal_hex_to_rgba "$minute_hex" "1.0")"
    printf '$glass_second = %s\n' "$(pywal_hex_to_rgba "$second_hex" "1.0")"
    printf '$hyprlock_hour = %s\n' "$hour_rgba"
    printf '$hyprlock_minute = %s\n' "$minute_rgba"
    printf '$hyprlock_second = %s\n' "$second_rgba"
    printf '$hyprlock_label = %s\n' "$label_rgba"
} > "$OUT_FILE"

echo "[hyprlock-colors] Fichier mis à jour : $OUT_FILE"

# Écran de connexion greetd (25/12/2026) : mêmes couleurs, même fond, copiés dans /var/lib/connexion (lisible par l'utilisateur
# « greeter »), en arrière-plan ; seulement ce qui a changé est recopié. Rien tant que ce dossier n'existe pas.
if [ -w /var/lib/connexion ] && [ -x "$HOME/.config/quickshell/connexion/outils/synchro.sh" ]; then
    ( "$HOME/.config/quickshell/connexion/outils/synchro.sh" /var/lib/connexion >/dev/null 2>&1 & )
fi
