#!/bin/bash

# Script amélioré pour notifier l'utilisateur des niveaux de batterie
# Auteur: your-user
# Version: 2.0

# Configuration par défaut
DEFAULT_WARNING_LEVELS=()
DEFAULT_CRITICAL_LEVELS=(15 10 5)
DEFAULT_STRONG_LEVELS=(15 10 5)
WARNING_LEVELS=("${DEFAULT_WARNING_LEVELS[@]}")
CRITICAL_LEVELS=("${DEFAULT_CRITICAL_LEVELS[@]}")
STRONG_LEVELS=("${DEFAULT_STRONG_LEVELS[@]}")
NOTIFY_SEND_ENABLED=1
NOTIFICATION_COOLDOWN=300  # 5 minutes en secondes
CHECK_INTERVAL=60          # Vérification batterie (seuils)
CONFIG_FILE="$HOME/.config/Scripts/system/alimentation/battery_notify.conf"
# Notif chargeur retiree (branche/debranche) : remplacee par l'alerte de
# seuil de charge ci-dessous, plus utile avec un blocage de charge materiel/
# logiciel a CHARGE_LIMIT_PCT (la batterie ne montera jamais a 100%, donc
# l'ancienne notif "Batterie pleine" ne se declenchait jamais).
CHARGE_LIMIT_NOTIFY_ENABLED=1
CHARGE_LIMIT_PCT=85
CHARGE_LIMIT_ICON="battery-level-90-charged-symbolic"
DEFAULT_ICON_BATTERY_LOW="battery-low-symbolic"
ICON_BATTERY_LOW="$DEFAULT_ICON_BATTERY_LOW"
LOCK_FILE="${XDG_RUNTIME_DIR:-/tmp}/battery_notify.lock"
PID_FILE="${XDG_RUNTIME_DIR:-/tmp}/battery_notify.pid"
SCRIPT_START_TS=$(date +%s)

BATTERY_GLOB="/sys/class/power_supply/BAT*"

# Détection des alimentations secteur les plus courantes
is_ac_power_online() {
    for ac_path in /sys/class/power_supply/AC /sys/class/power_supply/AC0 \
        /sys/class/power_supply/AC1 /sys/class/power_supply/AC* \
        /sys/class/power_supply/ACAD /sys/class/power_supply/ADP* \
        /sys/class/power_supply/Mains*; do
        [ -e "$ac_path/online" ] || continue
        local online
        online=$(cat "$ac_path/online" 2>/dev/null)
        if [ "$online" = "1" ]; then
            return 0
        fi
    done
    return 1
}

format_duration_minutes() {
    local total_minutes=$1

    if [ -z "$total_minutes" ] || [ "$total_minutes" -le 0 ]; then
        echo ""
        return
    fi

    local hours=$((total_minutes / 60))
    local minutes=$((total_minutes % 60))

    if [ "$hours" -gt 0 ]; then
        printf "%dh %02dm" "$hours" "$minutes"
    else
        printf "%dmin" "$minutes"
    fi
}

format_duration_seconds() {
    local seconds=$1
    if [ -z "$seconds" ] || [ "$seconds" -le 0 ]; then
        echo ""
        return
    fi
    # Arrondit à la minute supérieure pour éviter d'afficher 0 min
    local minutes=$(((seconds + 59) / 60))
    format_duration_minutes "$minutes"
}

build_notification_message() {
    local capacity=$1
    local time_remaining=$2

    local message="${capacity}%"
    if [ -n "$time_remaining" ]; then
        message+=" - ${time_remaining}"
    fi
    echo "$message"
}

[ -f "$CONFIG_FILE" ] && . "$CONFIG_FILE"
ICON_BATTERY_LOW="${ICON_BATTERY_LOW:-$DEFAULT_ICON_BATTERY_LOW}"
CHARGE_LIMIT_PCT="${CHARGE_LIMIT_PCT:-85}"

acquire_lock() {
    if command -v flock >/dev/null 2>&1; then
        exec 9>"$LOCK_FILE"
        if ! flock -n 9; then
            exit 0
        fi
        return 0
    fi
    if [ -f "$PID_FILE" ]; then
        local existing_pid
        existing_pid=$(cat "$PID_FILE" 2>/dev/null || true)
        if [ -n "$existing_pid" ] && kill -0 "$existing_pid" 2>/dev/null; then
            exit 0
        fi
    fi
    echo $$ > "$PID_FILE"
    trap 'rm -f "$PID_FILE"; exit 0' EXIT INT TERM
}

acquire_lock

if ! compgen -G "$BATTERY_GLOB" >/dev/null; then
    if is_ac_power_online; then
        echo "Aucune batterie détectée (alimentation secteur active) - arrêt du moniteur"
        exit 0
    fi
    echo "Impossible de trouver /sys/class/power_supply/BAT* sur ce système"
    exit 1
fi

# Fonction pour vérifier si une notification a été envoyée récemment
check_cooldown() {
    local battery_id=$1
    local cooldown_window=${2:-$NOTIFICATION_COOLDOWN}
    local cooldown_file="${XDG_RUNTIME_DIR:-/tmp}/battery_notify_${battery_id}_cooldown"

    if ! [[ "$cooldown_window" =~ ^[0-9]+$ ]]; then
        cooldown_window="$NOTIFICATION_COOLDOWN"
    fi
    if ! [[ "$cooldown_window" =~ ^[0-9]+$ ]]; then
        cooldown_window=300
    fi
    
    if [ -f "$cooldown_file" ]; then
        local last_notification
        last_notification=$(cat "$cooldown_file" 2>/dev/null || echo "")
        if ! [[ "$last_notification" =~ ^[0-9]+$ ]]; then
            rm -f "$cooldown_file"
            return 0
        fi
        local current_time=$(date +%s)
        local time_diff=$((current_time - last_notification))
        
        if [ "$time_diff" -lt "$cooldown_window" ]; then
            return 1  # Temporisation active
        fi
    fi
    return 0  # Pas de temporisation
}

# Fonction pour mettre à jour la temporisation
update_cooldown() {
    local battery_id=$1
    local cooldown_file="${XDG_RUNTIME_DIR:-/tmp}/battery_notify_${battery_id}_cooldown"
    echo $(date +%s) > "$cooldown_file"
}

# Vérifie si un niveau doit être remonté en urgence "critical" (notification
# de l'île qui ne s'efface jamais derrière autre chose et passe outre le DND,
# cf Notifs.qml toastCritical) même s'il vient de la liste WARNING_LEVELS.
should_show_strong_alert() {
    local level=$1
    for strong_level in "${STRONG_LEVELS[@]}"; do
        if [ "$strong_level" -eq "$level" ] 2>/dev/null; then
            return 0
        fi
    done
    return 1
}

# Fonction utilitaire pour afficher des listes de niveaux
format_levels() {
    local -n levels_ref=$1
    if [ ${#levels_ref[@]} -eq 0 ]; then
        echo "aucun"
        return
    fi
    local IFS=', '
    echo "${levels_ref[*]}"
}

format_levels_with_units() {
    local -n levels_ref=$1
    if [ ${#levels_ref[@]} -eq 0 ]; then
        echo "aucun"
        return
    fi
    local formatted=()
    for level in "${levels_ref[@]}"; do
        formatted+=("${level}%")
    done
    local IFS=', '
    echo "${formatted[*]}"
}

# Analyse une chaîne de niveaux séparés par des virgules et la stocke dans un tableau
parse_levels() {
    local input=$1
    local -n target_ref=$2
    target_ref=()

    IFS=',' read -ra raw_values <<< "$input"
    for value in "${raw_values[@]}"; do
        local cleaned=${value//[[:space:]]/}
        if [ -n "$cleaned" ]; then
            target_ref+=("$cleaned")
        fi
    done
}

# Trie les niveaux de la valeur la plus haute à la plus basse et supprime les doublons
normalize_levels() {
    local -n levels_ref=$1
    local normalized=()

    if [ ${#levels_ref[@]} -gt 0 ]; then
        while IFS= read -r level; do
            normalized+=("$level")
        done < <(printf '%s\n' "${levels_ref[@]}" | awk 'NF' | sort -nr | uniq)
    fi

    levels_ref=("${normalized[@]}")
}

# Valide que chaque niveau est un entier compris entre 1 et 100
validate_levels() {
    local -n levels_ref=$1
    local label=$2

    if [ ${#levels_ref[@]} -eq 0 ]; then
        echo "Erreur: Aucun niveau $label spécifié"
        exit 1
    fi

    for level in "${levels_ref[@]}"; do
        if ! [[ "$level" =~ ^[0-9]+$ ]] || [ "$level" -lt 1 ] || [ "$level" -gt 100 ]; then
            echo "Erreur: Le niveau $label '$level' doit être un nombre entre 1 et 100"
            exit 1
        fi
    done
}

# Vérifie qu'une valeur est un entier strictement positif
validate_positive_integer() {
    local value=$1
    local label=$2

    if ! [[ "$value" =~ ^[0-9]+$ ]] || [ "$value" -le 0 ]; then
        echo "Erreur: $label doit être un entier positif"
        exit 1
    fi
}

# Récupère le niveau le plus haut d'une liste
get_max_level() {
    local -n levels_ref=$1
    if [ ${#levels_ref[@]} -eq 0 ]; then
        echo 0
        return
    fi
    echo "${levels_ref[0]}"
}

# Récupère la dernière capacité connue pour une batterie
get_last_capacity() {
    local battery_name=$1
    local state_file="${XDG_RUNTIME_DIR:-/tmp}/battery_notify_${battery_name}_last_capacity"

    if [ -f "$state_file" ]; then
        local value=$(cat "$state_file" 2>/dev/null)
        if [[ "$value" =~ ^[0-9]+$ ]]; then
            echo "$value"
            return
        fi
    fi

    echo 101
}

# Met à jour la dernière capacité connue pour une batterie
update_last_capacity() {
    local battery_name=$1
    local capacity=$2
    local state_file="${XDG_RUNTIME_DIR:-/tmp}/battery_notify_${battery_name}_last_capacity"
    echo "$capacity" > "$state_file"
}

# Réinitialise la dernière capacité connue (lorsque la batterie est en charge)
reset_last_capacity() {
    local battery_name=$1
    local state_file="${XDG_RUNTIME_DIR:-/tmp}/battery_notify_${battery_name}_last_capacity"
    rm -f "$state_file"
}

# Gestion des rappels de charge
get_last_charge_level() {
    local battery_name=$1
    local state_file="${XDG_RUNTIME_DIR:-/tmp}/battery_notify_${battery_name}_last_charge"

    if [ -f "$state_file" ]; then
        local value
        value=$(cat "$state_file" 2>/dev/null)
        if [[ "$value" =~ ^[0-9]+$ ]]; then
            echo "$value"
            return
        fi
    fi

    echo 0
}

update_last_charge_level() {
    local battery_name=$1
    local level=$2
    local state_file="${XDG_RUNTIME_DIR:-/tmp}/battery_notify_${battery_name}_last_charge"
    echo "$level" > "$state_file"
}

reset_last_charge_level() {
    local battery_name=$1
    local state_file="${XDG_RUNTIME_DIR:-/tmp}/battery_notify_${battery_name}_last_charge"
    rm -f "$state_file"
}

# Détermine si un seuil vient d'être franchi vers le bas
crossed_threshold() {
    local last_capacity=$1
    local current_capacity=$2
    local threshold=$3

    if [ "$current_capacity" -le "$threshold" ] && [ "$last_capacity" -gt "$threshold" ]; then
        return 0
    fi
    return 1
}

# Fonction pour obtenir les informations de batterie
get_battery_info() {
    local battery_path=$1
    local capacity_file="${battery_path}/capacity"
    local status_file="${battery_path}/status"
    local energy_now_file="${battery_path}/energy_now"
    local energy_full_file="${battery_path}/energy_full"
    local power_now_file="${battery_path}/power_now"
    local charge_now_file="${battery_path}/charge_now"
    local charge_full_file="${battery_path}/charge_full"
    local current_now_file="${battery_path}/current_now"
    local time_to_empty_file="${battery_path}/time_to_empty_now"
    local time_to_full_file="${battery_path}/time_to_full_now"
    
    if [ ! -f "$capacity_file" ] || [ ! -f "$status_file" ]; then
        return 1
    fi
    
    local capacity=$(cat "$capacity_file" 2>/dev/null || echo "0")
    local status=$(cat "$status_file" 2>/dev/null || echo "Unknown")
    local energy_now=$(cat "$energy_now_file" 2>/dev/null || echo "0")
    local energy_full=$(cat "$energy_full_file" 2>/dev/null || echo "0")
    local power_now=$(cat "$power_now_file" 2>/dev/null || echo "0")
    local charge_now=$(cat "$charge_now_file" 2>/dev/null || echo "0")
    local charge_full=$(cat "$charge_full_file" 2>/dev/null || echo "0")
    local current_now=$(cat "$current_now_file" 2>/dev/null || echo "0")
    
    # Calculer le temps restant approximatif
    local time_remaining=""
    if [ "$status" = "Discharging" ]; then
        if [ -z "$time_remaining" ] && [ -r "$time_to_empty_file" ]; then
            local raw_seconds=$(cat "$time_to_empty_file" 2>/dev/null || echo "0")
            time_remaining=$(format_duration_seconds "$raw_seconds")
        fi
        if [ -z "$time_remaining" ]; then
            local numerator=0
            local denominator=0
            if [ "$energy_now" -gt 0 ] && [ "$power_now" -gt 0 ]; then
                numerator=$energy_now
                denominator=$power_now
            elif [ "$charge_now" -gt 0 ] && [ "$current_now" -gt 0 ]; then
                numerator=$charge_now
                denominator=$current_now
            fi
            if [ "$denominator" -gt 0 ]; then
                local minutes=$(((numerator * 60) / denominator))
                time_remaining=$(format_duration_minutes "$minutes")
            fi
        fi
    elif [ "$status" = "Charging" ]; then
        if [ -z "$time_remaining" ] && [ -r "$time_to_full_file" ]; then
            local raw_full=$(cat "$time_to_full_file" 2>/dev/null || echo "0")
            time_remaining=$(format_duration_seconds "$raw_full")
        fi
        if [ -z "$time_remaining" ]; then
            local numerator=0
            local denominator=0
            if [ "$energy_full" -gt 0 ] && [ "$energy_now" -ge 0 ] && [ "$power_now" -gt 0 ]; then
                numerator=$((energy_full - energy_now))
                denominator=$power_now
            elif [ "$charge_full" -gt 0 ] && [ "$charge_now" -ge 0 ] && [ "$current_now" -gt 0 ]; then
                numerator=$((charge_full - charge_now))
                denominator=$current_now
            fi
            if [ "$denominator" -gt 0 ] && [ "$numerator" -gt 0 ]; then
                local minutes=$(((numerator * 60) / denominator))
                time_remaining=$(format_duration_minutes "$minutes")
            fi
        fi
    fi
    
    echo "$capacity|$status|$time_remaining"
}

# Fonction pour envoyer une notification
send_notification() {
    if [ "${NOTIFY_SEND_ENABLED:-0}" -ne 1 ]; then
        return 0
    fi
    local urgency=$1
    local title=$2
    local message=$3
    local icon=$4
    local battery_id=${5:-battery_notify}
    local icon_path="$icon"
    local image_hint=()
    local dunst_hint=()

    if [ -n "$icon_path" ] && [ -f "$icon_path" ]; then
        image_hint=(--hint="string:image-path:${icon_path}")
        dunst_hint=(-h "string:image-path:${icon_path}")
    fi

    if command -v notify-send >/dev/null 2>&1; then
        notify-send \
            --app-name "Battery Monitor" \
            --urgency "$urgency" \
            --icon "$icon_path" \
            --expire-time=3000 \
            --hint="string:x-dunst-stack-tag:${battery_id}" \
            "${image_hint[@]}" \
            "$title" "$message" >/dev/null 2>&1 || true
    else
        dunstify \
            -a "Battery Monitor" \
            -u "$urgency" \
            --stack-tag "${battery_id}" \
            -i "$icon_path" \
            "${dunst_hint[@]}" \
            -t 3000 \
            "$title" "$message"
    fi

    update_cooldown "$battery_id"
}

# Fonction principale pour traiter une batterie
process_battery() {
    local battery_path=$1
    local battery_name=$(basename "$battery_path")
    
    # Obtenir les informations de la batterie
    local battery_info=$(get_battery_info "$battery_path")
    if [ $? -ne 0 ]; then
        return 1
    fi
    
    IFS='|' read -r capacity status time_remaining <<< "$battery_info"
    # Mémoriser la dernière capacité pour détecter les franchissements de seuils
    local last_capacity=$(get_last_capacity "$battery_name")
    local last_charge_level=$(get_last_charge_level "$battery_name")
    local notification_message=$(build_notification_message "$capacity" "$time_remaining")

    if [ "$status" = "Discharging" ]; then
        # Les seuils critiques (15/10/5% par defaut) ne passent plus par une
        # notification systeme, qui expire seule : l'ile (Pill.qml,
        # batteryAlertPct) affiche desormais sa propre carte persistante,
        # fermee uniquement par un clic explicite sur OK. On garde juste la
        # trace dans le log.
        for level in "${CRITICAL_LEVELS[@]}"; do
            if crossed_threshold "$last_capacity" "$capacity" "$level"; then
                echo "$(date '+%F %T') | SEUIL CRITIQUE $level% atteint (alerte geree par l'ile)"
            fi
        done

        if [ ${#WARNING_LEVELS[@]} -gt 0 ]; then
            for level in "${WARNING_LEVELS[@]}"; do
                if crossed_threshold "$last_capacity" "$capacity" "$level"; then
                    local cooldown_id="${battery_name}_warning_${level}"
                    if check_cooldown "$cooldown_id"; then
                        local urgency="normal"
                        if [ ${#STRONG_LEVELS[@]} -gt 0 ] && should_show_strong_alert "$level"; then
                            urgency="critical"
                        fi
                        send_notification "$urgency" "Batterie faible" \
                            "$notification_message" \
                            "$ICON_BATTERY_LOW" "$cooldown_id"
                    fi
                fi
            done
        fi

        update_last_capacity "$battery_name" "$capacity"
        reset_last_charge_level "$battery_name"
    else
        reset_last_capacity "$battery_name"

        if [ "$status" = "Unknown" ] && is_ac_power_online; then
            reset_last_charge_level "$battery_name"
            return 0
        fi

        if [ "${CHARGE_LIMIT_NOTIFY_ENABLED:-1}" -eq 1 ]; then
            # Limite choisie dans l'île (tuile « Charge max ») : à 100 %, pas d'alerte.
            local chosen
            chosen=$(cat /etc/battery-charge-limit 2>/dev/null)
            [[ "$chosen" =~ ^[0-9]+$ ]] && CHARGE_LIMIT_PCT=$chosen
            if [ "$CHARGE_LIMIT_PCT" -lt 100 ] 2>/dev/null && [ "$capacity" -ge "$CHARGE_LIMIT_PCT" ] 2>/dev/null; then
                local last_charge_level
                last_charge_level=$(get_last_charge_level "$battery_name")
                if [ "$last_charge_level" -ne "$CHARGE_LIMIT_PCT" ] 2>/dev/null; then
                    local cooldown_id="${battery_name}_chargelimit"
                    if check_cooldown "$cooldown_id"; then
                        send_notification "normal" "Débranchez le chargeur" \
                            "${capacity}% - seuil de charge atteint" \
                            "$CHARGE_LIMIT_ICON" "$cooldown_id"
                    fi
                fi
                update_last_charge_level "$battery_name" "$CHARGE_LIMIT_PCT"
                return 0
            fi
        fi
        reset_last_charge_level "$battery_name"
    fi
}

# Traitement des arguments de ligne de commande
while [[ $# -gt 0 ]]; do
    case $1 in
        -w|--warning)
            parse_levels "$2" WARNING_LEVELS
            normalize_levels WARNING_LEVELS
            shift 2
            ;;
        -c|--critical)
            parse_levels "$2" CRITICAL_LEVELS
            normalize_levels CRITICAL_LEVELS
            shift 2
            ;;
        -i|--interval)
            CHECK_INTERVAL="$2"
            shift 2
            ;;
        -s|--strong)
            if [ "$2" = "none" ]; then
                STRONG_LEVELS=()
            else
                parse_levels "$2" STRONG_LEVELS
                normalize_levels STRONG_LEVELS
            fi
            shift 2
            ;;
        --no-strong)
            STRONG_LEVELS=()
            shift
            ;;
        *)
            shift
            ;;
    esac
done

# Validation des paramètres
if [ ${#WARNING_LEVELS[@]} -gt 0 ]; then
    normalize_levels WARNING_LEVELS
    validate_levels WARNING_LEVELS "d'avertissement"
else
    WARNING_LEVELS=()
fi

normalize_levels CRITICAL_LEVELS
normalize_levels STRONG_LEVELS

validate_levels CRITICAL_LEVELS "critique"
if [ ${#STRONG_LEVELS[@]} -gt 0 ]; then
    validate_levels STRONG_LEVELS "pour l'alerte forcee"
fi

validate_positive_integer "$NOTIFICATION_COOLDOWN" "Le délai entre notifications"
validate_positive_integer "$CHECK_INTERVAL" "L'intervalle de vérification"

local_max_critical=$(get_max_level CRITICAL_LEVELS)

if [ ${#WARNING_LEVELS[@]} -gt 0 ]; then
    local_max_warning=$(get_max_level WARNING_LEVELS)
    if [ "$local_max_warning" -le "$local_max_critical" ]; then
        echo "Erreur: Le niveau d'avertissement le plus élevé doit être supérieur au niveau critique le plus élevé"
        exit 1
    fi
fi

trap 'exit 0' SIGINT SIGTERM

while true; do
    battery_found=false
    for battery_path in /sys/class/power_supply/BAT*; do
        if [ -d "$battery_path" ]; then
            battery_found=true
            process_battery "$battery_path"
        fi
    done

    if [ "$battery_found" = false ]; then
        if is_ac_power_online; then
            echo "Aucune batterie détectée - alimentation secteur active"
            exit 0
        fi
        echo "Aucune batterie trouvée sur ce système"
        exit 1
    fi

    sleep "$CHECK_INTERVAL"
done
