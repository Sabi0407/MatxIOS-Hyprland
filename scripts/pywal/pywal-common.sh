#!/bin/bash

set -euo pipefail

declare -A COLOR_CACHE

pywal_warn() {
    printf '[pywal] %s\n' "$*" >&2
}

pywal_cache_candidates() {
    if [[ -n "${PYWAL_CACHE_DIR:-}" ]]; then
        printf '%s\n' "$PYWAL_CACHE_DIR"
    fi
    printf '%s\n' "$HOME/.config/wal/cache"
    printf '%s\n' "$HOME/.cache/wal"
}

pywal_locate_file() {
    local name="${1:-}"
    local directory=""
    [[ -n "$name" ]] || return 1

    if [[ "$name" = /* ]]; then
        [[ -f "$name" ]] && printf '%s\n' "$name"
        [[ -f "$name" ]]
        return
    fi

    while IFS= read -r directory; do
        [[ -n "$directory" ]] || continue
        if [[ -f "$directory/$name" ]]; then
            printf '%s\n' "$directory/$name"
            return 0
        fi
    done < <(pywal_cache_candidates)

    return 1
}

pywal_sync_cache_dirs() {
    local preferred="${PYWAL_CACHE_DIR:-$HOME/.config/wal/cache}"
    local -A seen=()
    local -a dirs=()
    local d=""
    local file=""
    local src=""

    for d in "$preferred" "$HOME/.config/wal/cache" "$HOME/.cache/wal"; do
        [[ -n "$d" ]] || continue
        if [[ -z "${seen[$d]+x}" ]]; then
            seen["$d"]=1
            dirs+=("$d")
            mkdir -p "$d"
        fi
    done

    for file in colors.sh colors.json colors.css colors.qml colors-hyprland.conf; do
        src=""
        for d in "${dirs[@]}"; do
            if [[ -f "$d/$file" ]]; then
                src="$d/$file"
                break
            fi
        done
        [[ -n "$src" ]] || continue
        for d in "${dirs[@]}"; do
            [[ "$src" == "$d/$file" ]] && continue
            cp -f "$src" "$d/$file" 2>/dev/null || true
        done
    done
}

pywal_source_colors() {
    local wal_cache=""
    local had_nounset=0

    wal_cache="$(pywal_locate_file "colors.sh" 2>/dev/null || true)"
    if [[ -z "$wal_cache" ]]; then
        PYWAL_COLORS_STATUS=1
        return 1
    fi

    if shopt -qo nounset; then
        had_nounset=1
        set +u
    fi

    FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS-}"
    LS_COLORS="${LS_COLORS-}"

    # shellcheck source=/dev/null
    if ! source "$wal_cache"; then
        (( had_nounset == 1 )) && set -u
        PYWAL_COLORS_STATUS=1
        return 1
    fi

    (( had_nounset == 1 )) && set -u
    PYWAL_COLORS_STATUS=0
    return 0
}

pywal_normalize_hex() {
    local hex="${1:-}"
    hex="${hex#\#}"
    if [[ ${#hex} -eq 3 ]]; then
        hex="${hex:0:1}${hex:0:1}${hex:1:1}${hex:1:1}${hex:2:1}${hex:2:1}"
    fi
    if [[ ${#hex} -ne 6 || "$hex" =~ [^0-9a-fA-F] ]]; then
        return 1
    fi
    printf '#%s\n' "${hex,,}"
}

pywal_hex_to_rgb() {
    local normalized=""
    normalized="$(pywal_normalize_hex "${1:-}" 2>/dev/null || true)"
    if [[ -z "$normalized" ]]; then
        printf '255,255,255\n'
        return 0
    fi
    local hex="${normalized#\#}"
    local r=$((16#${hex:0:2}))
    local g=$((16#${hex:2:2}))
    local b=$((16#${hex:4:2}))
    printf '%d,%d,%d\n' "$r" "$g" "$b"
}

pywal_hex_to_rgba() {
    local normalized=""
    local alpha="${2:-1.0}"
    normalized="$(pywal_normalize_hex "${1:-}" 2>/dev/null || true)"
    if [[ -z "$normalized" ]]; then
        printf 'rgba(255,255,255,%s)\n' "$alpha"
        return 0
    fi
    local hex="${normalized#\#}"
    local r=$((16#${hex:0:2}))
    local g=$((16#${hex:2:2}))
    local b=$((16#${hex:4:2}))
    printf 'rgba(%d,%d,%d,%s)\n' "$r" "$g" "$b" "$alpha"
}

get_color() {
    local key="${1:-}"
    local value=""

    if [[ -n "$key" && "${PYWAL_COLORS_STATUS:-1}" -eq 0 ]]; then
        # Déréférencement indirect natif de Bash. Remplace un
        # eval "printf '%s' \"\${$key:-}\"" qui faisait la même chose
        # en passant par un sous-shell et un parseur supplémentaire.
        value="${!key:-}"
    fi

    if [[ -z "$value" ]]; then
        case "$key" in
            background) value="#22223b" ;;
            foreground) value="#e0e0e0" ;;
            color0) value="#22223b" ;;
            color1) value="#ef4444" ;;
            color2) value="#4ade80" ;;
            color3) value="#f97316" ;;
            color4) value="#2563eb" ;;
            color5) value="#a21caf" ;;
            color6) value="#0891b2" ;;
            color7) value="#a1a1aa" ;;
            color8) value="#27272a" ;;
            color9) value="#f43f5e" ;;
            color10) value="#22d3ee" ;;
            color11) value="#fde68a" ;;
            color12) value="#818cf8" ;;
            color13) value="#f472b6" ;;
            color14) value="#34d399" ;;
            color15) value="#f1f5f9" ;;
            *) value="#ffffff" ;;
        esac
    fi
    printf '%s' "$value"
}

get_accent_primary() {
    local accent=""
    local key=""
    for key in color10 color9 color2 color14 color13 color11 color4; do
        accent="$(get_color "$key")"
        if [[ -n "$accent" ]]; then
            printf '%s' "$accent"
            return
        fi
    done
    printf '%s' "$(get_color foreground)"
}

get_accent_secondary() {
    local primary="${1:-$(get_accent_primary)}"
    local key=""
    local candidate=""
    for key in color4 color2 color14 color13 color11 color10 color9; do
        candidate="$(get_color "$key")"
        if [[ -n "$candidate" && "$candidate" != "$primary" ]]; then
            printf '%s' "$candidate"
            return
        fi
    done
    printf '%s' "$primary"
}

build_gradient_markup() {
    local text="$1"
    shift
    local palette=("$@")
    local output=""
    local idx=0
    local text_length=${#text}
    local palette_count=0
    local char=""
    local color_index=0
    local color=""

    if [[ ${#palette[@]} -eq 0 ]]; then
        palette=("#f5c2e7" "#b4befe")
    fi

    (( text_length < 1 )) && text_length=1
    palette_count=${#palette[@]}
    (( palette_count < 1 )) && palette_count=1

    for (( i=0; i<${#text}; i++ )); do
        char="${text:i:1}"
        [[ -z "$char" ]] && continue

        if (( text_length <= 1 || palette_count <= 1 )); then
            color_index=0
        else
            color_index=$(( (palette_count - 1) * idx / (text_length - 1) ))
        fi

        (( color_index < 0 )) && color_index=0
        (( color_index >= palette_count )) && color_index=$((palette_count - 1))

        color="${palette[color_index]}"
        output+="<span foreground='${color}'>${char}</span>"
        ((idx++))
    done

    printf '%s' "$output"
}

generate_gradient_steps() {
    local start="$1"
    local end="$2"
    local steps="${3:-12}"

    python3 - "$start" "$end" "$steps" <<'PY'
import sys

def to_rgb(hex_color):
    hex_color = hex_color.lstrip('#')
    if len(hex_color) == 3:
        hex_color = ''.join([c * 2 for c in hex_color])
    if len(hex_color) != 6:
        return (255, 255, 255)
    return tuple(int(hex_color[i:i + 2], 16) for i in (0, 2, 4))

def lerp(a, b, t):
    return tuple(round(a[i] * (1 - t) + b[i] * t) for i in range(3))

def fmt(rgb):
    return "#{:02x}{:02x}{:02x}".format(*rgb)

try:
    start = to_rgb(sys.argv[1])
    end = to_rgb(sys.argv[2])
    steps = max(int(sys.argv[3]), 2)
    for i in range(steps):
        t = i / (steps - 1)
        print(fmt(lerp(start, end, t)))
except Exception:
    for _ in range(int(sys.argv[3])):
        print("#ffffff")
PY
}

apply_gradient() {
    local text="$1"
    local steps="${2:-12}"
    local p=""
    local s=""
    local -a palette=()

    pywal_source_colors || true
    p="$(get_accent_primary)"
    s="$(get_accent_secondary "$p")"

    mapfile -t palette < <(generate_gradient_steps "$p" "$s" "$steps")
    build_gradient_markup "$text" "${palette[@]}"
}

# ─────────────────────────────────────────────────────────────────────
# Alias historiques
#
# Ces trois noms étaient redéfinis à l'identique dans 10 scripts (≈470
# lignes dupliquées, en 4 variantes qui avaient divergé : protection de
# $1 et couleur de secours finale différentes selon les copies).
# Ils délèguent désormais aux implémentations canoniques ci-dessus.
# Conservés sous leurs anciens noms pour ne pas toucher aux ~60 points
# d'appel — d'autant que « fallback » apparaît aussi dans des chaînes
# de log ailleurs dans le dépôt.
# ─────────────────────────────────────────────────────────────────────
fallback()                { get_color "$@"; }

# Couleur de la palette matugen de l'île (~/.cache/dynamique-island/colors.json,
# écrite par wallcolors.py) : primary, on_primary_container, surface_container…
# Vide si absente ; les générateurs retombent alors sur pywal. Sert à garder
# bordures, hyprlock et mpv sur le même accent que l'île, GTK et Qt.
matugen_color() {
    local f="$HOME/.cache/dynamique-island/colors.json" v=""
    command -v jq >/dev/null 2>&1 && [[ -s "$f" ]] && v="$(jq -r --arg k "$1" '.[$k] // empty' "$f" 2>/dev/null)"
    [[ "$v" =~ ^#[0-9a-fA-F]{6}$ ]] && printf '%s' "$v"
}
