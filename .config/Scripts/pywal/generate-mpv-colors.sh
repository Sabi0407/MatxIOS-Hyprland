#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pywal-common.sh
. "$SCRIPT_DIR/pywal-common.sh"

OUT_FILE="$HOME/.config/mpv/mpv-pywal.conf"
OSC_FILE="$HOME/.config/mpv/script-opts/osc.conf"
mkdir -p "$(dirname "$OUT_FILE")"
mkdir -p "$(dirname "$OSC_FILE")"

if ! pywal_source_colors; then
    pywal_warn "palette introuvable, utilisation des couleurs de secours pour mpv."
fi

ACCENT="$(get_accent_primary)"
FOREGROUND="$(get_color foreground)"
BACKGROUND="$(get_color background)"
ACCENT_ALT="$(get_accent_secondary "$ACCENT")"
SURFACE="$BACKGROUND"
SOURCE="pywal"

# Palette matugen de l'île (même accent que l'île, GTK, Qt, Thunar) : écrite
# par wallcolors.py juste avant ce script (wallpaper.sh palette_update).
# Repli sur pywal si elle est absente ou illisible.
PILL="$HOME/.cache/dynamique-island/colors.json"
if command -v jq >/dev/null 2>&1 && [[ -s "$PILL" ]]; then
    m_acc="$(jq -r '.primary // empty' "$PILL" 2>/dev/null)"
    m_fg="$(jq -r '.cream // empty' "$PILL" 2>/dev/null)"
    m_bg="$(jq -r '.surface_container // empty' "$PILL" 2>/dev/null)"
    m_surf="$(jq -r '.surface // empty' "$PILL" 2>/dev/null)"
    m_alt="$(jq -r '.on_primary_container // empty' "$PILL" 2>/dev/null)"
    if [[ "$m_acc" =~ ^#[0-9a-fA-F]{6}$ && "$m_fg" =~ ^#[0-9a-fA-F]{6}$ && "$m_bg" =~ ^#[0-9a-fA-F]{6}$ ]]; then
        ACCENT="$m_acc"; FOREGROUND="$m_fg"; BACKGROUND="$m_bg"
        [[ "$m_surf" =~ ^#[0-9a-fA-F]{6}$ ]] && SURFACE="$m_surf" || SURFACE="$m_bg"
        [[ "$m_alt" =~ ^#[0-9a-fA-F]{6}$ ]] && ACCENT_ALT="$m_alt"
        SOURCE="matugen"
    fi
fi

# Colors must be quoted in mpv.conf because # starts comments.
{
    echo "# MPV colors generated from $SOURCE ($(date))"
    printf "# source: %s\n" "$([ "$SOURCE" = matugen ] && echo "$PILL" || pywal_locate_file "colors.sh" 2>/dev/null || echo "fallback")"
    # Messages (volume, vitesse, page d'infos « i »…) : texte clair flottant,
    # sans boîte noire, détaché de la vidéo par un contour fin et une ombre
    # douce teintés de la surface de l'île (osd-border-style=outline-and-shadow
    # dans mpv.conf). mpv lit #AARRGGBB.
    printf "osd-color='%s'\n" "$FOREGROUND"
    printf "osd-border-color='#C0%s'\n" "${SURFACE#\#}"
    printf "osd-shadow-color='#90%s'\n" "${SURFACE#\#}"
    printf "osd-back-color='#00%s'\n" "${SURFACE#\#}"
    # Sous-titres : contour fin + ombre douce, teinte du fond pywal
    printf "sub-color='%s'\n" "$FOREGROUND"
    printf "sub-border-color='#F0%s'\n" "${BACKGROUND#\#}"
    printf "sub-shadow-color='#90%s'\n" "${BACKGROUND#\#}"
} > "$OUT_FILE"

echo "[mpv-colors] Fichier mis à jour: $OUT_FILE"

set_osc_opt() {
    local key="$1"
    local value="$2"
    local file="$3"
    if grep -qE "^[[:space:]]*${key}=" "$file" 2>/dev/null; then
        sed -i -E "s|^[[:space:]]*${key}=.*$|${key}=${value}|g" "$file"
    else
        printf '%s=%s\n' "$key" "$value" >> "$file"
    fi
}

if [[ -f "$OSC_FILE" ]]; then
    set_osc_opt "background_color" "$BACKGROUND" "$OSC_FILE"
    set_osc_opt "timecode_color" "$ACCENT" "$OSC_FILE"
    set_osc_opt "title_color" "$FOREGROUND" "$OSC_FILE"
    set_osc_opt "buttons_color" "$FOREGROUND" "$OSC_FILE"
    set_osc_opt "top_buttons_color" "$FOREGROUND" "$OSC_FILE"
    set_osc_opt "small_buttonsL_color" "$FOREGROUND" "$OSC_FILE"
    set_osc_opt "small_buttonsR_color" "$FOREGROUND" "$OSC_FILE"
    set_osc_opt "held_element_color" "$ACCENT_ALT" "$OSC_FILE"
    set_osc_opt "time_pos_color" "$ACCENT" "$OSC_FILE"
    set_osc_opt "time_pos_outline_color" "$BACKGROUND" "$OSC_FILE"
    echo "[mpv-colors] OSC colorisée via $SOURCE: $OSC_FILE"
fi

# uosc (interface de mpv) : couleurs en hexa sans « # ».
UOSC_FILE="$HOME/.config/mpv/script-opts/uosc.conf"
if [[ -f "$UOSC_FILE" ]]; then
    # Material 3 : l'indicateur actif d'un curseur (barre de temps, volume) est la couleur PRIMARY, vive, et le texte posé dessus
    # est sombre (surface) ; la piste inactive est la surface de l'île. (Avant : primary_container, un bleu foncé presque
    # invisible sur le fond sombre, donc pas du tout « Material ».) Sans Material : l'accent clair.
    FILL="$ACCENT"; FILL_TEXT="$BACKGROUND"
    if [[ "$(jq -r '.uiStyle // "material"' "${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json" 2>/dev/null)" == "material" && -s "$PILL" ]]; then
        pr="$(jq -r '.primary // empty' "$PILL" 2>/dev/null)"; sf="$(jq -r '.surface_container_low // .surface // empty' "$PILL" 2>/dev/null)"
        [[ "$pr" =~ ^#[0-9a-fA-F]{6}$ && "$sf" =~ ^#[0-9a-fA-F]{6}$ ]] && { FILL="$pr"; FILL_TEXT="$sf"; }
    fi
    set_osc_opt "color" "foreground=${FILL#\#},foreground_text=${FILL_TEXT#\#},background=${BACKGROUND#\#},background_text=${FOREGROUND#\#},curtain=${BACKGROUND#\#}" "$UOSC_FILE"
    # Repères intro / générique sur la barre de lecture : accent translucide.
    set_osc_opt "chapter_ranges" "openings:${ACCENT#\#}66,endings:${ACCENT#\#}66,ads:c54e4e80" "$UOSC_FILE"
    echo "[mpv-colors] uosc colorisée via $SOURCE: $UOSC_FILE"
fi
