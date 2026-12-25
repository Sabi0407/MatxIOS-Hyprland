#!/bin/bash

# Script simple pour piloter le rétroéclairage clavier Asus/brightnessctl
# Usage :
#   auto-backlight.sh on|off|restore|cycle|up|down|idle
#   auto-backlight.sh override-on|override-off|override-status (empêche l'extinction auto)

KBD_DEVICE="asus::kbd_backlight"
STATE_FILE="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/auto-backlight-state"
OVERRIDE_FILE="$HOME/.cache/auto-backlight.force"

load_state() {
    LAST_LEVEL=0
    MANUAL_OFF=0
    if [[ -f "$STATE_FILE" ]]; then
        read -r LAST_LEVEL MANUAL_OFF <"$STATE_FILE" 2>/dev/null || true
        [[ "$LAST_LEVEL" =~ ^[0-9]+$ ]] || LAST_LEVEL=0
        [[ "$MANUAL_OFF" =~ ^[0-9]+$ ]] || MANUAL_OFF=0
    fi
}

save_state() {
    printf '%s %s\n' "$LAST_LEVEL" "$MANUAL_OFF" >"$STATE_FILE"
}

get_current() {
    brightnessctl -d "$KBD_DEVICE" get 2>/dev/null || echo "0"
}

get_max() {
    brightnessctl -d "$KBD_DEVICE" max 2>/dev/null || echo "3"
}

# L'OSD retro-eclairage clavier est natif dans la dynamic island
# (Singletons/KbdBacklight.qml), mais le noyau n'emet aucun uevent udev sur
# une ecriture de luminosite pour la classe "leds" (contrairement a
# "backlight" pour l'ecran) : verifie via `udevadm monitor`, rien ne sort.
# Ce script est le seul a toucher ce device, donc il pousse directement la
# valeur a l'ile par IPC plutot que de dependre d'un watcher qui ne se
# declenchera jamais.
ISLAND_PATH="$HOME/.config/quickshell/dynamique-island"
report_osd() {
    local level="$1"
    command -v qs >/dev/null 2>&1 || return 0
    qs -p "$ISLAND_PATH" ipc call dynamique-island kbd "" "$level" "$(get_max)" >/dev/null 2>&1 &
}

update_state_after_set() {
    local level="$1"
    load_state
    if (( level > 0 )); then
        LAST_LEVEL=$level
        MANUAL_OFF=0
    else
        MANUAL_OFF=1
    fi
    save_state
}

step_brightness() {
    local delta="$1"
    local current
    local max_level
    local next_level

    current=$(get_current)
    max_level=$(get_max)
    [[ "$current" =~ ^[0-9]+$ ]] || current=0
    [[ "$max_level" =~ ^[0-9]+$ ]] || max_level=3

    next_level=$(( current + delta ))
    (( next_level < 0 )) && next_level=0
    (( next_level > max_level )) && next_level=max_level

    brightnessctl -d "$KBD_DEVICE" set "$next_level" >/dev/null 2>&1
    echo "Rétroéclairage réglé sur $next_level"
    update_state_after_set "$next_level"
    report_osd "$next_level"
}

cycle_brightness() {
    local current=$(get_current)
    local max_level=$(get_max)
    local next_level
    # Tous les niveaux du clavier (0 → 1 → … → max → 0) : le cycle
    # s'arrêtait à 2 alors que le clavier en a 3.
    if [[ "$current" =~ ^[0-9]+$ ]] && (( current < max_level )); then
        next_level=$((current + 1))
    else
        next_level=0
    fi
    brightnessctl -d "$KBD_DEVICE" set "$next_level" >/dev/null 2>&1
    echo "Rétroéclairage réglé sur $next_level"
    update_state_after_set "$next_level"
    report_osd "$next_level"
}

# Commandes utilisateur -------------------------------------------------------
case "${1:-status}" in
    off|lock)
        brightnessctl -d "$KBD_DEVICE" set 0 >/dev/null 2>&1
        echo "Rétroéclairage éteint (off)"
        load_state
        MANUAL_OFF=1
        save_state
        report_osd 0
        ;;
    on|wake|unlock)
        load_state
        current=$(get_current)
        if [[ "${AUTO_BACKLIGHT_FORCE:-0}" == "1" ]]; then
            LAST_LEVEL=${LAST_LEVEL:-1}
            (( LAST_LEVEL == 0 )) && LAST_LEVEL=1
            MANUAL_OFF=0
            save_state
            brightnessctl -d "$KBD_DEVICE" set "$LAST_LEVEL" >/dev/null 2>&1
            echo "Rétroéclairage activé ($LAST_LEVEL)"
            report_osd "$LAST_LEVEL"
        elif (( MANUAL_OFF == 1 )); then
            echo "Rétroéclairage laissé éteint"
            report_osd 0
        elif (( current == 0 )) && (( LAST_LEVEL > 0 )); then
            brightnessctl -d "$KBD_DEVICE" set "$LAST_LEVEL" >/dev/null 2>&1
            echo "Rétroéclairage restauré ($LAST_LEVEL)"
            report_osd "$LAST_LEVEL"
        fi
        ;;
    maybe_off)
        brightnessctl -d "$KBD_DEVICE" set 0 >/dev/null 2>&1
        echo "Extinction automatique (maybe_off)"
        load_state
        MANUAL_OFF=0
        save_state
        ;;
    idle)
        if [ -f "$OVERRIDE_FILE" ]; then
            exit 0
        fi
        hour=$(date +%H)
        if [ "$hour" -ge 18 ] || [ "$hour" -lt 6 ]; then
            "$0" maybe_off
        fi
        ;;
    cycle)
        cycle_brightness
        ;;
    up|increase)
        step_brightness 1
        ;;
    down|decrease)
        step_brightness -1
        ;;
    restore)
        load_state
        if (( MANUAL_OFF == 0 )) && (( LAST_LEVEL > 0 )); then
            brightnessctl -d "$KBD_DEVICE" set "$LAST_LEVEL" >/dev/null 2>&1
            echo "Rétroéclairage restauré ($LAST_LEVEL)"
        fi
        ;;
    status)
        current=$(get_current)
        if (( current > 0 )); then
            echo "ON ($current)"
        else
            echo "OFF"
        fi
        ;;
    override-on)
        mkdir -p "$(dirname "$OVERRIDE_FILE")"
        touch "$OVERRIDE_FILE"
        echo "Override nocturne activé"
        ;;
    override-off)
        rm -f "$OVERRIDE_FILE"
        echo "Override nocturne désactivé"
        ;;
    override-status)
        if [ -f "$OVERRIDE_FILE" ]; then
            echo "Override actif"
        else
            echo "Override inactif"
        fi
        ;;
    *)
        cycle_brightness
        ;;
esac
