#!/bin/bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=pywal-common.sh
if [[ -f "$SCRIPT_DIR/pywal-common.sh" ]]; then
    . "$SCRIPT_DIR/pywal-common.sh"
elif [[ -f "$HOME/.config/Scripts/pywal/pywal-common.sh" ]]; then
    . "$HOME/.config/Scripts/pywal/pywal-common.sh"
else
    PYWAL_COLORS_STATUS=1
    pywal_source_colors() { return 1; }
fi

usage() {
    cat <<'EOF'
Usage: hyprlock-clock.sh <hour|minute|second|full|welcome>
Outputs formatted time fragments for Hyprlock.
EOF
}

if [[ $# -ne 1 ]]; then
    usage >&2
    exit 1
fi

part="$1"
dynamic_welcome=0
case "${part}" in
    hour)
        format_string='%s'
        date_format='%H'
        color_mode='accent'
        ;;
    minute)
        format_string='%s'
        date_format='%M'
        color_mode='accent'
        ;;
    second)
        format_string='<b>%s</b>'
        date_format='%S'
        color_mode='accent'
        ;;
    welcome)
        format_string='%s'
        date_format=''
        dynamic_welcome=1
        color_mode='accent'
        ;;
    colon)
        format_string='%s'
        date_format=':'
        color_mode='plain'
        ;;
    full)
        format_string='%s'
        date_format='%H:%M'
        color_mode='accent'
        ;;
    *)
        usage >&2
        exit 1
        ;;
esac

if [[ "$dynamic_welcome" -eq 1 ]]; then
    hour_now="$(date +%H 2>/dev/null || echo 12)"
    if ! [[ "$hour_now" =~ ^[0-9]+$ ]]; then
        hour_now=12
    fi
    if (( hour_now >= 5 && hour_now <= 10 )); then
        value="Bonjour, bon matin"
    elif (( hour_now >= 11 && hour_now <= 13 )); then
        value="Bonjour, bon midi"
    elif (( hour_now >= 14 && hour_now <= 17 )); then
        value="Bonjour, bon apres-midi"
    elif (( hour_now >= 18 && hour_now <= 21 )); then
        value="Bonsoir"
    else
        value="Bonne nuit"
    fi
else
    value="$(date +"${date_format}" 2>/dev/null || echo "${date_format}")"
fi

# Horloge « full » animée : pendant les 0,8 premières secondes d'une minute,
# les chiffres qui viennent de changer montent depuis le bas en fondu
# (Pango : rise en 1/1024 pt + alpha). hyprlock rafraîchit ce label souvent
# (update:120) ; le reste du temps le rendu est identique à avant.
ANIM_IDX=""; ANIM_ATTR=""
if [[ "${part}" == "full" ]]; then
    read -r sec ms min <<< "$(date +'%S %N %M')"
    ms=$(( 10#${ms:0:3} ))
    if [[ "$sec" == "00" ]] && (( ms < 800 )); then
        p=$(( ms * 100 / 800 ))                 # 0 → 100 %
        ease=$(( 100 - (100 - p) * (100 - p) / 100 ))   # sortie douce
        rise=$(( -(100 - ease) * 9000 / 100 ))
        alpha=$(( 20 + ease * 80 / 100 ))
        ANIM_ATTR="rise='${rise}' alpha='${alpha}%'"
        ANIM_IDX="4"                              # unité des minutes
        [[ "${min:1:1}" == "0" ]] && ANIM_IDX="3 4"   # dizaine aussi
        [[ "$min" == "00" ]] && ANIM_IDX="0 1 3 4"     # nouvelle heure
    fi
fi

build_gradient_markup() {
    local text="$1"
    shift
    local palette=("$@")

    if [[ ${#palette[@]} -eq 0 ]]; then
        palette=("#f5c2e7" "#b4befe")
    fi

    local output=""
    local idx=0
    local text_length=${#text}
    (( text_length < 1 )) && text_length=1
    local palette_count=${#palette[@]}
    (( palette_count < 1 )) && palette_count=1

    local char
    while IFS= read -r -n1 char; do
        [[ -z "${char}" ]] && continue
        local color_index
        if (( text_length == 1 || palette_count == 1 )); then
            color_index=0
        else
            color_index=$(( (palette_count - 1) * idx / (text_length - 1) ))
        fi
        (( color_index < 0 )) && color_index=0
        (( color_index >= palette_count )) && color_index=$((palette_count - 1))
        local color="${palette[color_index]}"
        local extra=""
        [[ " ${ANIM_IDX:-} " == *" ${idx} "* ]] && extra=" ${ANIM_ATTR:-}"
        output+="<span foreground='${color}'${extra}><b>${char}</b></span>"
        ((idx++))
    done <<< "${text}" || true

    printf "%s" "${output}"
}

generate_linear_gradient() {
    local start="$1"
    local end="$2"
    local steps="${3:-10}"

    python3 - "$start" "$end" "$steps" <<'PY'
import sys

def to_rgb(hex_color):
    hex_color = hex_color.lstrip('#')
    if len(hex_color) != 6:
        raise ValueError("invalid hex color")
    return tuple(int(hex_color[i:i+2], 16) for i in (0, 2, 4))

def lerp(a, b, t):
    return tuple(round(a[i] * (1 - t) + b[i] * t) for i in range(3))

def fmt(rgb):
    return "#{:02x}{:02x}{:02x}".format(*rgb)

start = to_rgb(sys.argv[1])
end = to_rgb(sys.argv[2])
steps = max(int(sys.argv[3]), 2)

for i in range(steps):
    t = i / (steps - 1)
    print(fmt(lerp(start, end, t)))
PY
}

# Le dégradé ne dépend que de (primary, secondary, steps) : tant que les
# couleurs pywal ne changent pas, c'est toujours le même résultat. On le met
# en cache pour éviter de relancer un interpréteur Python à chaque tick
# (ce script tourne toutes les secondes tant que l'écran est verrouillé).
gradient_cache_get_or_build() {
    local start="$1" end="$2" steps="$3"
    local cache_dir cache_file
    cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/hyprlock"
    mkdir -p "$cache_dir" 2>/dev/null || true
    cache_file="${cache_dir}/gradient_${start#\#}_${end#\#}_${steps}"
    if [[ -s "${cache_file}" ]]; then
        cat "${cache_file}"
    else
        generate_linear_gradient "$start" "$end" "$steps" | tee "${cache_file}" 2>/dev/null
    fi
}

if [[ "${color_mode}" == 'accent' ]]; then
    pywal_palette=()
    pywal_source_colors || true
    # Accent de l'île (matugen, comme les tuiles de la carte Wi-Fi), uni ; pywal seulement si la palette de l'île manque.
    primary="$(matugen_color primary 2>/dev/null || true)"
    if [[ -n "$primary" ]]; then
        pywal_palette=("$primary")
    else
        primary="$(get_accent_primary)"
        secondary="$(get_accent_secondary "$primary")"
        mapfile -t pywal_palette < <(gradient_cache_get_or_build "$primary" "$secondary" 12)
    fi
    build_gradient_markup "${value}" "${pywal_palette[@]}"
    printf '\n'
elif [[ "${color_mode}" == 'deep-dark' ]]; then
    deep_palette=( "#0d0d0f" "#111115" "#17171c" "#1d1d22" "#24242b" "#1d1d22" "#17171c" "#111115" )
    build_gradient_markup "${value}" "${deep_palette[@]}"
    printf '\n'
else
    printf "${format_string}\n" "${value}"
fi
