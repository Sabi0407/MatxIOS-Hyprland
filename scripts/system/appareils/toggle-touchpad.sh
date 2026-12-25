#!/bin/bash
set -euo pipefail

DEVICE_NAME="asup1204:00-093a:2005-touchpad"
# État dans XDG_RUNTIME_DIR (vidé à chaque démarrage) : le pavé tactile est toujours actif après un redémarrage.
# hypr/configs/input.lua relit ce fichier à chaque rechargement pour garder le pavé coupé.
STATE_FILE="${XDG_RUNTIME_DIR:-/tmp}/touchpad-state"
USER_ICON_DIRS=(
    "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/symbolic/status"
    "${XDG_DATA_HOME:-$HOME/.local/share}/icons/hicolor/scalable/status"
)
CUSTOM_ICON_ON="trackpad-on-symbolic"
CUSTOM_ICON_OFF="trackpad-off-symbolic"

ICON_ON_DEFAULT="input-touchpad-symbolic"
ICON_OFF_DEFAULT="touchpad-disabled-symbolic"

icon_exists() {
    local name=$1
    for dir in "${USER_ICON_DIRS[@]}"; do
        if [ -f "$dir/${name}.svg" ]; then
            return 0
        fi
    done
    return 1
}

if icon_exists "$CUSTOM_ICON_ON"; then
    ICON_ON_DEFAULT="$CUSTOM_ICON_ON"
fi

if icon_exists "$CUSTOM_ICON_OFF"; then
    ICON_OFF_DEFAULT="$CUSTOM_ICON_OFF"
fi

ICON_ON="${TOUCHPAD_ICON_ON:-$ICON_ON_DEFAULT}"
ICON_OFF="${TOUCHPAD_ICON_OFF:-$ICON_OFF_DEFAULT}"
ICON_ERR="${TOUCHPAD_ICON_ERROR:-dialog-error}"

# Retour dans l'OSD de l'île (icône vectorielle « touchpad » / « touchpad-off », 23/12/2026) ; notification en secours si
# l'île ne répond pas, et toujours pour les erreurs.
osd() {
    local state_text=$1
    local icon=$2
    local glyph=$3
    if [ -n "$glyph" ] && timeout 3 qs -p "$HOME/.config/quickshell/dynamique-island" ipc call dynamique-island osdMsg "" "$glyph" "Pavé tactile $state_text" >/dev/null 2>&1; then
        return 0
    fi
    notify-send -a "Pavé tactile" -i "$icon" "Pavé tactile $state_text" >/dev/null 2>&1 || printf 'Pavé tactile %s\n' "$state_text"
}

mkdir -p "$(dirname "$STATE_FILE")"
state=$(cat "$STATE_FILE" 2>/dev/null || echo 1)

# Hyprland est configuré en Lua : « hyprctl keyword » n'existe plus (il répond « unknown request » avec le code 0).
# On passe par « hyprctl eval » et on vérifie la réponse « ok ».
regler() {
    [ "$(hyprctl eval "hl.device({ name = '${DEVICE_NAME}', enabled = $1 })" 2>/dev/null)" = "ok" ]
}

if [ "$state" -eq 1 ]; then
    if regler false; then
        echo 0 > "$STATE_FILE"
        osd "désactivé" "$ICON_OFF" touchpad-off
    else
        osd "erreur (désactivation)" "$ICON_ERR" ""
    fi
else
    if regler true; then
        echo 1 > "$STATE_FILE"
        osd "activé" "$ICON_ON" touchpad
    else
        osd "erreur (activation)" "$ICON_ERR" ""
    fi
fi
