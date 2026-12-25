#!/bin/bash

if [[ -n "${_CAPOT_WALLPAPER_COMMON_SOURCED:-}" ]]; then return 0; fi
_CAPOT_WALLPAPER_COMMON_SOURCED=1

CAPOT_DEFAULT_INTERNAL_MONITOR="${CAPOT_DEFAULT_INTERNAL_MONITOR:-eDP-1}"
CAPOT_DEFAULT_EXTERNAL_MONITOR="${CAPOT_DEFAULT_EXTERNAL_MONITOR:-HDMI-A-1}"

capot_flag_enabled() {
    case "${1,,}" in
        1|true|yes|on|enable|enabled) return 0 ;;
        *) return 1 ;;
    esac
}

capot_debug_enabled() { capot_flag_enabled "${CAPOT_DEBUG:-0}"; }

capot_dry_run_enabled() { capot_flag_enabled "${CAPOT_DRY_RUN:-0}"; }

hypr_monitors_json() {
    if [[ -n "${HYPRCTL_MONITORS_JSON:-}" ]]; then
        printf '%s\n' "$HYPRCTL_MONITORS_JSON"
        return 0
    fi
    if command -v hyprctl >/dev/null 2>&1; then
        hyprctl -j monitors all 2>/dev/null
        return $?
    fi
    return 1
}

# Écrans « réels » : ni les écrans virtuels de test (HEADLESS-*) ni la sortie de secours FALLBACK que Hyprland crée quand plus
# aucun écran n'est actif. Sans ce filtre, FALLBACK pouvait être pris pour l'écran externe.
_HYPR_JQ_REEL='(.name | startswith("HEADLESS") | not) and .name != "FALLBACK"'

hypr_external_monitor_names_from_json() {
    local internal="$1"
    jq -r --arg internal "$internal" '.[] | select(.name != $internal and .disabled == false and ('"$_HYPR_JQ_REEL"')) | .name'
}

hypr_all_external_monitor_names_from_json() {
    local internal="$1"
    jq -r --arg internal "$internal" '.[] | select(.name != $internal and ('"$_HYPR_JQ_REEL"')) | .name'
}

hypr_primary_external_monitor_from_json() {
    local internal="$1" preferred="$2" json
    json="$(cat)"

    if [[ -n "$preferred" ]] && jq -e --arg preferred "$preferred" '.[] | select(.name == $preferred and .disabled == false)' >/dev/null 2>&1 <<<"$json"; then
        printf '%s\n' "$preferred"
        return 0
    fi

    local focused
    focused="$(
        jq -r --arg internal "$internal" '
            .[]
            | select(.focused == true and .name != $internal and .disabled == false and ('"$_HYPR_JQ_REEL"'))
            | .name
        ' <<<"$json" | head -n1
    )"
    if [[ -n "$focused" ]]; then
        printf '%s\n' "$focused"
        return 0
    fi

    local active
    active="$(
        jq -r --arg internal "$internal" '
            .[]
            | select(.name != $internal and .disabled == false and ('"$_HYPR_JQ_REEL"'))
            | .name
        ' <<<"$json" | head -n1
    )"
    if [[ -n "$active" ]]; then
        printf '%s\n' "$active"
        return 0
    fi

    local fallback
    fallback="$(
        jq -r --arg internal "$internal" '
            .[]
            | select(.name != $internal and ('"$_HYPR_JQ_REEL"'))
            | .name
        ' <<<"$json" | head -n1
    )"
    if [[ -n "$fallback" ]]; then
        printf '%s\n' "$fallback"
        return 0
    fi

    return 1
}

hypr_monitor_present_from_json() {
    local monitor="$1"
    jq -e --arg monitor "$monitor" '.[] | select(.name == $monitor and .disabled == false)' >/dev/null 2>&1
}

hypr_monitor_geometry_from_json() {
    local monitor="$1"
    jq -r --arg monitor "$monitor" '.[] | select(.name == $monitor and .disabled == false) | "\(.x|floor) \(.y|floor) \(.width|floor) \(.height|floor)"' | head -n1
}

hypr_monitor_width_from_json() {
    local monitor="$1" width mode_text

    width="$(
        jq -r --arg monitor "$monitor" '.[] | select(.name == $monitor) | .width // empty' | head -n1
    )"
    if [[ "$width" =~ ^[0-9]+$ ]] && (( width > 0 )); then
        printf '%s\n' "$width"
        return 0
    fi

    mode_text="$(
        jq -r --arg monitor "$monitor" '.[] | select(.name == $monitor) | .availableModes[0] // empty' | head -n1
    )"
    if [[ "$mode_text" =~ ^([0-9]+)x([0-9]+)@ ]]; then
        printf '%s\n' "${BASH_REMATCH[1]}"
        return 0
    fi

    printf '1920\n'
}

hypr_enabled_outputs_csv_from_json() { jq -r '[ .[] | select(.disabled == false) | .name ] | join(",")'; }

capot_wait_until() {
    local timeout="${1:-1}" interval="${2:-0.1}"
    shift 2

    local deadline=$((SECONDS + timeout))
    while (( SECONDS < deadline )); do
        if "$@"; then return 0; fi
        sleep "$interval"
    done

    "$@"
}

# ══ Règles moniteur (API Lua d'Hyprland 0.57) ═══════════════════════════════════════════════════════════════
# Remplace « hyprctl keyword monitor », incompatible avec la config Lua.
#
# PIÈGES vérifiés sur Hyprland 0.57.2 (chacun a déjà cassé les bascules d'écran) :
#  - le champ du miroir s'appelle `mirror` ; `mirrorOf` est refusé (« unknown field ») ET laisse la règle à moitié appliquée ;
#  - `mirror` et `disabled` sont COLLANTS d'un hl.monitor à l'autre sur la même sortie : une règle qui ne les mentionne pas ne
#    lève ni un miroir ni une extinction. Toute règle émise ici est donc COMPLÈTE (mirror = "" = pas de miroir, disabled = …) ;
#  - `hyprctl eval` répond « ok » ou « error: … » sur la sortie standard avec le code 0 : il faut lire le texte ;
#  - dans le JSON de `hyprctl monitors`, `mirrorOf` contient l'IDENTIFIANT du moniteur source (« 0 »), jamais son nom.
#
# Format des spécifications de hypr_monitor_set :  « SORTIE,MODE,POSITION,ÉCHELLE[,mirror,SOURCE] »  ou  « SORTIE,disable ».

# État des règles appliquées, relu par hyprland.lua à chaque (re)chargement pour qu'un « hyprctl reload » garde la disposition.
# Dans XDG_RUNTIME_DIR (tmpfs) : propre à la session, jamais d'état périmé (miroir, écran éteint…) au démarrage suivant.
_HYPR_MONITOR_RUNTIME_FILE="${XDG_RUNTIME_DIR:-/tmp}/hypr-monitors-state.lua"
# Mode d'écran choisi pendant la session (« etendu | externe-seul | interne-seul  écran  id  epoch »).
_HYPR_MODE_VOULU_FILE="${XDG_RUNTIME_DIR:-/tmp}/hypr-mode-ecrans"

_hypr_journal() {
    if declare -F journaliser >/dev/null 2>&1; then journaliser "$*"; fi
    return 0
}

# Écrans virtuels de test : jamais persistés, sinon le fichier grossit à chaque essai.
_hypr_sortie_virtuelle() {
    case "$1" in HEADLESS-*|TESTMON|FALLBACK|HDMI-A-9) return 0 ;; esac
    return 1
}

# Remplace la ligne d'une sortie dans le fichier d'état, de façon atomique (pas de sed : pas de caractères à échapper).
_hypr_runtime_write() {
    local output="$1" lua_line="$2" file="$_HYPR_MONITOR_RUNTIME_FILE" tmp
    _hypr_sortie_virtuelle "$output" && return 0
    mkdir -p "$(dirname "$file")" 2>/dev/null || return 1
    tmp="$(mktemp "${file}.XXXXXX")" || return 1
    { grep -vF "output = \"${output}\"" "$file" 2>/dev/null || true; printf '%s\n' "$lua_line"; } > "$tmp" \
        && mv -f "$tmp" "$file" || { rm -f "$tmp"; return 1; }
}

# Applique une règle Lua et vérifie la réponse d'Hyprland (avant, les erreurs partaient dans /dev/null).
_hypr_eval() {
    local retour
    retour="$(hyprctl eval "$1" 2>&1)" || true
    [[ "$retour" == "ok" ]] && return 0
    _hypr_journal "regle moniteur refusee: ${retour:-pas de reponse} <= $1"
    return 1
}

# Nom du moniteur que « $1 » reflète (miroir) d'après l'état courant ; vide s'il n'en reflète aucun.
hypr_monitor_mirror_name() {
    local json
    json="$(hypr_monitors_json 2>/dev/null)" || return 0
    printf '%s' "$json" | jq -r --arg o "$1" '
        ([.[] | select(.name == $o)][0].mirrorOf // "none" | tostring) as $m
        | if $m == "none" or $m == "" then ""
          else ([.[] | select((.id | tostring) == $m)][0].name // "") end' 2>/dev/null || true
}

# VRR courant de « $1 » : 0 ou 1 (vide si inconnu).
hypr_monitor_vrr_value() {
    local json
    json="$(hypr_monitors_json 2>/dev/null)" || return 0
    printf '%s' "$json" | jq -r --arg o "$1" '
        [.[] | select(.name == $o)][0].vrr | if . == true then "1" elif . == false then "0" else empty end' 2>/dev/null || true
}

# hypr_monitor_apply SORTIE MODE POSITION ÉCHELLE [MIROIR_DE] [VRR] — règle COMPLÈTE : allume la sortie, lève ou pose le miroir.
# Le VRR n'est envoyé que s'il est donné (il reste sinon celui de l'écran), mais la ligne mémorisée garde toujours le VRR courant.
hypr_monitor_apply() {
    local output="$1" mode="$2" position="$3" scale="${4:-1}" mirror="${5-}" vrr="${6-}" base live persist keep_vrr
    [[ -n "$output" && -n "$mode" && -n "$position" ]] || return 1
    base="hl.monitor({ output = \"${output}\", mode = \"${mode}\", position = \"${position}\", scale = ${scale}, mirror = \"${mirror}\", disabled = false"
    live="${base}${vrr:+, vrr = ${vrr}} })"
    _hypr_eval "$live" || return 1
    keep_vrr="${vrr:-$(hypr_monitor_vrr_value "$output")}"
    persist="${base}${keep_vrr:+, vrr = ${keep_vrr}} })"
    _hypr_runtime_write "$output" "$persist" || true
    return 0
}

hypr_monitor_set() {
    local spec="$1" output tok2 position scale extra_a extra_b
    local internal_output="${ECRAN_PORTABLE:-$CAPOT_DEFAULT_INTERNAL_MONITOR}"
    IFS=',' read -r output tok2 position scale extra_a extra_b <<< "$spec"

    # Trim whitespace
    output="${output#"${output%%[![:space:]]*}"}"; output="${output%"${output##*[![:space:]]}"}"
    tok2="${tok2#"${tok2%%[![:space:]]*}"}";       tok2="${tok2%"${tok2##*[![:space:]]}"}"

    if [[ "$tok2" == "disable" ]]; then
        local off="hl.monitor({ output = \"${output}\", disabled = true })"
        _hypr_eval "$off" || return 1
        # Sécurité : « portable éteint » n'est jamais mémorisé (un rechargement sans écran externe laisserait un écran noir) ;
        # le marqueur « externe seul » de hyprland.lua s'en charge, avec la garde « l'externe est bien branché ».
        if [[ "$output" != "$internal_output" ]]; then _hypr_runtime_write "$output" "$off" || true; fi
        return 0
    fi

    position="${position#"${position%%[![:space:]]*}"}"; position="${position%"${position##*[![:space:]]}"}"
    scale="${scale#"${scale%%[![:space:]]*}"}";           scale="${scale%"${scale##*[![:space:]]}"}"

    local miroir=""
    if [[ "${extra_a:-}" == "mirror" && -n "${extra_b:-}" ]]; then
        miroir="${extra_b#"${extra_b%%[![:space:]]*}"}"; miroir="${miroir%"${miroir##*[![:space:]]}"}"
    fi
    hypr_monitor_apply "$output" "$tok2" "$position" "${scale:-1}" "$miroir"
}

hypr_dpms_on()  { hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = \"on\", monitor = \"$1\" }))" >/dev/null 2>&1; }
hypr_dpms_off() { hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = \"off\", monitor = \"$1\" }))" >/dev/null 2>&1; }

# ── Mode d'affichage réel ─────────────────────────────────────────────────────────────────────────────────────
# Une seule définition (avant : deux copies différentes, dans le script du capot et dans celui du branchement).
# Lit un instantané JSON de `hyprctl monitors all -j` sur l'entrée standard ; $1 = portable, $2 = externe.
# Sortie : etendu | externe-seul | interne-seul | chevauchement | aucun | inconnu
#   - le mode miroir n'existe plus : un miroir résiduel (mirrorOf posé) se lit « inconnu » et « Étendre » le lève ;
#     deux écrans à la même place sans miroir = « chevauchement » (état cassé).
hypr_mode_depuis_json() {
    local portable="$1" externe="$2"
    jq -r --arg p "$portable" --arg e "$externe" '
        def reel: select((.name | startswith("HEADLESS") | not) and .name != "FALLBACK");
        def src($o): ($o.mirrorOf // "none") | tostring;
        ([.[] | reel | select(.name == $p)][0]) as $P
        | ([.[] | reel | select(.name == $e)][0]) as $E
        | (($P != null) and ($P.disabled == false)) as $pon
        | (($E != null) and ($E.disabled == false)) as $eon
        | if ($pon | not) and ($eon | not) then "aucun"
          elif $pon and ($eon | not) then "interne-seul"
          elif ($pon | not) and $eon then "externe-seul"
          elif (src($E) != "none") or (src($P) != "none") then "inconnu"
          elif ($P.x < $E.x + ($E.width / $E.scale)) and ($P.x + ($P.width / $P.scale) > $E.x)
               and ($P.y < $E.y + ($E.height / $E.scale)) and ($P.y + ($P.height / $P.scale) > $E.y) then "chevauchement"
          else "etendu" end' 2>/dev/null || printf 'inconnu\n'
}

hypr_mode_actuel() {   # $1 = écran externe
    local json
    json="$(hypr_monitors_json 2>/dev/null)" || { printf 'inconnu\n'; return 1; }
    printf '%s' "$json" | hypr_mode_depuis_json "${ECRAN_PORTABLE:-$CAPOT_DEFAULT_INTERNAL_MONITOR}" "${1:-}"
}

mode_etendu_actif()       { [[ -n "${1:-}" && "$(hypr_mode_actuel "$1")" == "etendu" ]]; }
mode_externe_seul_actif() { [[ -n "${1:-}" && "$(hypr_mode_actuel "$1")" == "externe-seul" ]]; }
mode_interne_seul_actif() { [[ "$(hypr_mode_actuel "${1:-}")" == "interne-seul" ]]; }

# Combien d'écrans réels sont allumés (0 = écran noir à rattraper tout de suite).
hypr_ecrans_actifs_nombre() {
    local json
    json="$(hypr_monitors_json 2>/dev/null)" || { printf '0\n'; return 0; }
    printf '%s' "$json" | jq -r '[.[] | select(.disabled == false and (.name | startswith("HEADLESS") | not) and .name != "FALLBACK")] | length' 2>/dev/null || printf '0\n'
}

# ── Mémoire de session : mode d'écran choisi ─────────────────────────────────────────────────────────────────
# Écrit par gestion-capot-ecrans.sh AVANT d'appliquer un mode, relu par le script de branchement : sans cette mémoire, celui-ci
# ne connaissait que le défaut de lid.conf et « réparait » (= défaisait) le mode qu'on venait de choisir dès qu'il voyait
# l'événement monitorremoved/monitoradded produit par la bascule elle-même.
# Le mode est lié à l'IDENTIFIANT Hyprland de l'écran : il reste le même quand on l'éteint puis le rallume (bascule), il change
# quand on débranche puis rebranche le câble. Un choix périmé s'invalide donc tout seul.
hypr_mode_voulu_ecrire() {   # $1 = mode, $2 = écran externe (vide : rien à retenir, on retombe sur lid.conf)
    local mode="$1" mon="${2:-}" id tmp="${_HYPR_MODE_VOULU_FILE}.$$"
    if [[ -z "$mon" ]]; then hypr_mode_voulu_effacer; return 0; fi
    id="$(hypr_monitors_json 2>/dev/null | jq -r --arg m "$mon" '[.[] | select(.name == $m)][0].id // empty' 2>/dev/null || true)"
    [[ -n "$id" ]] || { hypr_mode_voulu_effacer; return 0; }
    printf '%s %s %s %s\n' "$mode" "$mon" "$id" "$(date +%s)" > "$tmp" 2>/dev/null && mv -f "$tmp" "$_HYPR_MODE_VOULU_FILE" 2>/dev/null || rm -f "$tmp"
    return 0
}
hypr_mode_voulu_effacer() { rm -f "$_HYPR_MODE_VOULU_FILE" 2>/dev/null || true; }
# Affiche le mode choisi pendant la session s'il vaut toujours (même écran, même identifiant, toujours branché) ; sinon rien :
# on retombe sur le mode par défaut de lid.conf.
hypr_mode_voulu() {
    local mode="" mon="" id="" ts="" json
    [[ -f "$_HYPR_MODE_VOULU_FILE" ]] || return 0
    read -r mode mon id ts < "$_HYPR_MODE_VOULU_FILE" || true
    case "$mode" in etendu|externe-seul|interne-seul) ;; *) return 0 ;; esac
    json="$(hypr_monitors_json 2>/dev/null)" || return 0
    printf '%s' "$json" | jq -e --arg m "$mon" --arg i "$id" '.[] | select(.name == $m and (.id | tostring) == $i)' >/dev/null 2>&1 || return 0
    printf '%s\n' "$mode"
}

# ── Communes à gestion-capot-ecrans.sh et gestion-hotplug-ecrans.sh (qui chargent ce fichier) : elles en avaient chacun
# une copie identique jusqu'au 25/12/2026. Les variables (LOG_FILE, chemins du capot…) sont celles du script appelant.

debug_journaliser() {
  if command -v capot_debug_enabled >/dev/null 2>&1 && capot_debug_enabled; then journaliser "[DEBUG] $*"; fi
}

etat_capot() {
  local f etat brut vu_open=0 vu_closed=0

  shopt -s nullglob
  for f in /proc/acpi/button/lid/*/state; do
    [[ -f "$f" ]] || continue
    brut="$(
      awk -F: '
        NF >= 2 {
          gsub(/^[[:space:]]+|[[:space:]]+$/, "", $2)
          print tolower($2)
          exit
        }
      ' "$f" 2>/dev/null || true
    )"

    case "$brut" in
      open|opened|on) vu_open=1 ;;
      closed|close|off) vu_closed=1 ;;
    esac
  done
  shopt -u nullglob

  if (( vu_open == 1 )); then
    printf 'open\n'
    return 0
  fi

  if (( vu_closed == 1 )); then
    printf 'closed\n'
    return 0
  fi

  # Compatibilite: certains firmwares exposent lid_state dans sysfs.
  for f in /sys/devices/platform/*/lid_state /sys/devices/platform/*/*/lid_state; do
    [[ -f "$f" ]] || continue
    etat="$(tr '[:upper:]' '[:lower:]' < "$f" 2>/dev/null || true)"
    case "$etat" in
      *open*)
        printf 'open\n'
        return 0
        ;;
      *close*|*closed*)
        printf 'closed\n'
        return 0
        ;;
    esac
  done

  printf 'inconnu\n'
}

liste_ecrans_externes_actifs() {
  local monitors_json
  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    printf '%s\n' "$monitors_json" | hypr_external_monitor_names_from_json "$ECRAN_PORTABLE"
    return ${PIPESTATUS[1]}
  fi

  hyprctl monitors all 2>/dev/null \
    | awk '/^Monitor /{print $2}' \
    | grep -v "^${ECRAN_PORTABLE}$" || true
}
