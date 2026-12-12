#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pywal-common.sh
. "$SCRIPT_DIR/pywal-common.sh"
MARKER_START='/* >>> PYWAL-GRADIENT-START >>> */'
MARKER_END='/* <<< PYWAL-GRADIENT-END <<< */'
THEME_FILE="${WALCORD_THEME_FILE:-$HOME/.config/vesktop/themes/walcord.theme.css}"

if ! command -v walcord >/dev/null 2>&1; then
    echo "[walcord-sync] Commande 'walcord' introuvable." >&2
    exit 0
fi

colors_json="$(pywal_locate_file "colors.json" 2>/dev/null || true)"
if [[ -z "$colors_json" || ! -f "$colors_json" ]]; then
    echo "[walcord-sync] colors.json introuvable." >&2
    exit 0
fi

if ! pywal_source_colors; then
    pywal_warn "Palette pywal introuvable; fallback utilisé."
fi

remove_existing_block() {
    local file="$1"
    local tmp
    tmp="$(mktemp)"
    awk -v start="$MARKER_START" -v end="$MARKER_END" '
        $0 == start { skip = 1; next }
        $0 == end   { skip = 0; next }
        skip != 1   { print }
    ' "$file" > "$tmp"
    mv "$tmp" "$file"
}

append_gradient_overrides() {
    local theme_file="$1"
    local accent="$2"
    local accent_secondary="$3"
    local background="$4"
    local foreground="$5"
    local accent_rgb accent_secondary_rgb bg_rgb fg_rgb

    accent_rgb="$(pywal_hex_to_rgb "$accent")"
    accent_secondary_rgb="$(pywal_hex_to_rgb "$accent_secondary")"
    bg_rgb="$(pywal_hex_to_rgb "$background")"
    fg_rgb="$(pywal_hex_to_rgb "$foreground")"

    remove_existing_block "$theme_file"
    cat >> "$theme_file" <<EOF

$MARKER_START
.theme-dark,
.theme-light {
    --accentcolor: ${accent_rgb};
    --accentcolor2: ${accent_secondary_rgb};
    --linkcolor: ${accent_rgb};
    --mentioncolor: ${accent_rgb};
    --textbrightest: ${fg_rgb};
    --textbrighter: ${fg_rgb};
    --backgroundprimary: ${bg_rgb};
    --backgroundsecondary: ${bg_rgb};
    --backgroundsecondaryalt: ${bg_rgb};
    --backgroundtertiary: ${bg_rgb};
    --backgroundfloating: ${bg_rgb};
    --brand-500: rgb(${accent_rgb});
    --brand-560: rgb(${accent_secondary_rgb});
    --button-filled-brand-background: linear-gradient(
        90deg,
        rgba(${accent_rgb}, 0.92),
        rgba(${accent_secondary_rgb}, 0.88)
    );
    --button-filled-brand-background-hover: linear-gradient(
        90deg,
        rgba(${accent_rgb}, 1),
        rgba(${accent_secondary_rgb}, 0.94)
    );
    --button-filled-brand-background-active: linear-gradient(
        90deg,
        rgba(${accent_rgb}, 0.82),
        rgba(${accent_secondary_rgb}, 0.78)
    );
    --background-modifier-selected: rgba(${accent_rgb}, 0.20);
    --background-modifier-active: rgba(${accent_rgb}, 0.16);
    --background-modifier-hover: rgba(${accent_rgb}, 0.12);
}

.theme-dark button[data-button-look="filled"][data-button-color="brand"],
.theme-light button[data-button-look="filled"][data-button-color="brand"],
.theme-dark button[class*="lookFilled"][class*="colorBrand"],
.theme-light button[class*="lookFilled"][class*="colorBrand"],
.theme-dark [class*="modeSelected"] [class*="link"],
.theme-light [class*="modeSelected"] [class*="link"] {
    background: linear-gradient(
        90deg,
        rgba(${accent_rgb}, 0.92),
        rgba(${accent_secondary_rgb}, 0.88)
    ) !important;
    color: rgb(${bg_rgb}) !important;
}

.theme-dark [aria-current="page"],
.theme-light [aria-current="page"],
.theme-dark [aria-selected="true"],
.theme-light [aria-selected="true"],
.theme-dark [aria-selected="true"][class*="item"],
.theme-light [aria-selected="true"][class*="item"],
.theme-dark [class*="selected"] [class*="layout"],
.theme-light [class*="selected"] [class*="layout"],
.theme-dark [class*="modeSelected"] [class*="link"],
.theme-light [class*="modeSelected"] [class*="link"] {
    background: linear-gradient(
        90deg,
        rgba(${accent_rgb}, 0.28),
        rgba(${accent_secondary_rgb}, 0.22)
    ) !important;
    border-radius: 8px !important;
}
$MARKER_END
EOF
}

walcord --json "$colors_json" >/dev/null 2>&1 || true

if [[ -f "$THEME_FILE" ]]; then
    append_gradient_overrides \
        "$THEME_FILE" \
        "$(get_accent_primary)" \
        "$(get_accent_secondary)" \
        "$(fallback background)" \
        "$(fallback foreground)"
fi
