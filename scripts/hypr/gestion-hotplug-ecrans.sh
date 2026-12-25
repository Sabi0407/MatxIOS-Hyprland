#!/bin/bash
set -euo pipefail

COMMON_SCRIPT="$HOME/.config/Scripts/hypr/capot-wallpaper-common.sh"
if [[ -f "$COMMON_SCRIPT" ]]; then
  # shellcheck disable=SC1090
  source "$COMMON_SCRIPT"
fi

ECRAN_EXTERNE="${ECRAN_EXTERNE:-${CAPOT_DEFAULT_EXTERNAL_MONITOR:-HDMI-A-1}}"
ECRAN_PORTABLE="${ECRAN_PORTABLE:-${CAPOT_DEFAULT_INTERNAL_MONITOR:-eDP-1}}"
SCRIPT_CAPOT="$HOME/.config/Scripts/hypr/gestion-capot-ecrans.sh"
CURSOR_APPLY_SCRIPT="$HOME/.config/Scripts/system/appareils/apply-current-cursor.sh"
AUDIO_SWITCH_SCRIPT="$HOME/.config/Scripts/system/appareils/audio-hdmi-auto-switch.sh"
CONFIG_CAPOT_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/lid.conf"
ETAT_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/hypr"
LOCK_FILE="$ETAT_DIR/gestion-hotplug-ecrans.lock"
LAST_APPLY_FILE="$ETAT_DIR/gestion-hotplug-ecrans.last-apply"
LAST_PROMPT_FILE="$ETAT_DIR/gestion-hotplug-ecrans.last-prompt"
LOG_FILE="$ETAT_DIR/gestion-hotplug-ecrans.log"
LAST_ACTIVE_WORKSPACE_FILE="$ETAT_DIR/gestion-hotplug-ecrans.last-active-workspace"
LAST_ACTIVE_EXTERNAL_WORKSPACE_FILE="$ETAT_DIR/gestion-hotplug-ecrans.last-active-external-workspace"

mkdir -p "$ETAT_DIR"

# Modes : « event "<ligne>" » traite UN événement Hyprland puis sort, « init » fait la vérification de l'état initial (HDMI
# déjà branché) ; ce sont les appels de l'île (Singletons/DisplayWatch.qml), qui écoute maintenant le flux d'événements.
# Sans argument : ancien démon (écoute le socket lui-même).
MODE="${1:-daemon}"

LID_CLOSE_MODE="externe-seul"
LID_OPEN_MODE="etendu"
HDMI_PROMPT_MODE_SELECT="${HDMI_PROMPT_MODE_SELECT:-1}"
HDMI_PROMPT_TIMEOUT_SECS="${HDMI_PROMPT_TIMEOUT_SECS:-20}"
HDMI_PROMPT_DEBOUNCE_SECS="${HDMI_PROMPT_DEBOUNCE_SECS:-4}"
HDMI_DPMS_OFF_BEFORE_PROMPT="${HDMI_DPMS_OFF_BEFORE_PROMPT:-1}"
HDMI_PROMPT_PERSISTENT_ON_CANCEL="${HDMI_PROMPT_PERSISTENT_ON_CANCEL:-1}"
AUDIO_AUTO_SWITCH="${AUDIO_AUTO_SWITCH:-1}"
HDMI_PROMPT_PID_FILE="$ETAT_DIR/gestion-hotplug-ecrans.quickshell.pid"
HDMI_PROMPT_QUICKSHELL_PATH="$HOME/.config/quickshell/ecrans/HdmiModePrompt.qml"

journaliser() {
  printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$$" "$*" >> "$LOG_FILE"
}

debug_journaliser() {
  if command -v capot_debug_enabled >/dev/null 2>&1 && capot_debug_enabled; then
    journaliser "[DEBUG] $*"
  fi
}

reappliquer_curseur_async() {
  local delai="${1:-0.25}"
  [[ -x "$CURSOR_APPLY_SCRIPT" ]] || return 0
  (
    sleep "$delai"
    "$CURSOR_APPLY_SCRIPT" >/dev/null 2>&1 || journaliser "echec reappliquer curseur"
  ) >/dev/null 2>&1 &
}

basculer_audio_hdmi_async() {
  local delai="${1:-0.6}"
  [[ "$AUDIO_AUTO_SWITCH" == "1" ]] || return 0
  [[ -x "$AUDIO_SWITCH_SCRIPT" ]] || return 0
  (
    exec 9>&- 2>/dev/null || true
    sleep "$delai"
    "$AUDIO_SWITCH_SCRIPT" auto >/dev/null 2>&1 || journaliser "echec bascule audio HDMI auto"
  ) >/dev/null 2>&1 &
}

hotplug_normaliser_bool() {
  case "${1:-}" in
    1|true|TRUE|yes|YES|on|ON)
      printf '1\n'
      ;;
    *)
      printf '0\n'
      ;;
  esac
}

hotplug_workspace_actif_id() {
  local ws=""
  if command -v jq >/dev/null 2>&1; then
    ws="$(hyprctl -j activeworkspace 2>/dev/null | jq -r '.id // empty' | head -n1)"
  else
    ws="$(hyprctl activeworkspace 2>/dev/null | awk '/workspace ID/ {print $3; exit}')"
  fi

  if [[ "$ws" =~ ^[0-9]+$ ]] && (( ws > 0 )); then
    printf '%s\n' "$ws"
    return 0
  fi
  return 1
}

hotplug_externe_connecte() {
  local monitors_json=""
  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    printf '%s\n' "$monitors_json" \
      | jq -e --arg portable "$ECRAN_PORTABLE" '
          [ .[] | select((.name != $portable) and (.disabled == false)) ] | length > 0
        ' >/dev/null 2>&1
    return $?
  fi

  hyprctl monitors all 2>/dev/null \
    | awk '/^Monitor / {print $2}' \
    | grep -Fvx "$ECRAN_PORTABLE" >/dev/null 2>&1
}

memoriser_workspace_actif_hotplug() {
  local ws=""
  ws="$(hotplug_workspace_actif_id || true)"
  if [[ "$ws" =~ ^[0-9]+$ ]] && (( ws > 0 )); then
    printf '%s\n' "$ws" > "$LAST_ACTIVE_WORKSPACE_FILE"
    if hotplug_externe_connecte; then
      printf '%s\n' "$ws" > "$LAST_ACTIVE_EXTERNAL_WORKSPACE_FILE"
    fi
  fi
}

workspace_actif_memorise_hotplug() {
  local ws=""
  [[ -f "$LAST_ACTIVE_WORKSPACE_FILE" ]] || return 1
  ws="$(cat "$LAST_ACTIVE_WORKSPACE_FILE" 2>/dev/null || true)"
  if [[ "$ws" =~ ^[0-9]+$ ]] && (( ws > 0 )); then
    printf '%s\n' "$ws"
    return 0
  fi
  return 1
}

workspace_actif_externe_memorise_hotplug() {
  local ws=""
  [[ -f "$LAST_ACTIVE_EXTERNAL_WORKSPACE_FILE" ]] || return 1
  ws="$(cat "$LAST_ACTIVE_EXTERNAL_WORKSPACE_FILE" 2>/dev/null || true)"
  if [[ "$ws" =~ ^[0-9]+$ ]] && (( ws > 0 )); then
    printf '%s\n' "$ws"
    return 0
  fi
  return 1
}

if ! command -v capot_wait_until >/dev/null 2>&1; then
  capot_wait_until() {
    local timeout="${1:-1}"
    local interval="${2:-0.1}"
    shift 2
    local deadline=$((SECONDS + timeout))
    while (( SECONDS < deadline )); do
      if "$@"; then
        return 0
      fi
      sleep "$interval"
    done
    "$@"
  }
fi

if [[ -f "$CONFIG_CAPOT_FILE" ]]; then
  # shellcheck disable=SC1090
  source "$CONFIG_CAPOT_FILE"
fi

HDMI_PROMPT_MODE_SELECT="$(hotplug_normaliser_bool "${HDMI_PROMPT_MODE_SELECT:-1}")"
HDMI_DPMS_OFF_BEFORE_PROMPT="$(hotplug_normaliser_bool "${HDMI_DPMS_OFF_BEFORE_PROMPT:-1}")"
HDMI_PROMPT_PERSISTENT_ON_CANCEL="$(hotplug_normaliser_bool "${HDMI_PROMPT_PERSISTENT_ON_CANCEL:-1}")"
AUDIO_AUTO_SWITCH="$(hotplug_normaliser_bool "${AUDIO_AUTO_SWITCH:-1}")"
[[ "${HDMI_PROMPT_TIMEOUT_SECS:-}" =~ ^[0-9]+$ ]] || HDMI_PROMPT_TIMEOUT_SECS=20
[[ "${HDMI_PROMPT_DEBOUNCE_SECS:-}" =~ ^[0-9]+$ ]] || HDMI_PROMPT_DEBOUNCE_SECS=4
(( HDMI_PROMPT_TIMEOUT_SECS >= 5 )) || HDMI_PROMPT_TIMEOUT_SECS=20
(( HDMI_PROMPT_DEBOUNCE_SECS >= 1 )) || HDMI_PROMPT_DEBOUNCE_SECS=4

# « track » : retient le bureau actif (appelé par l'île à chaque changement de bureau), sans verrou ni attente.
if [[ "$MODE" == "track" ]]; then
  memoriser_workspace_actif_hotplug || true
  exit 0
fi

if command -v flock >/dev/null 2>&1; then
  exec 9>"$LOCK_FILE"
  if [[ "$MODE" == "daemon" ]]; then
    flock -n 9 || exit 0
  else
    # Un événement à la fois (le choix HDMI peut attendre jusqu'à 20 s) : les suivants patientent, comme dans la boucle du démon.
    flock -w 180 9 || exit 0
  fi
fi

SOCKET2=""
if [[ "$MODE" == "daemon" ]]; then
  if ! command -v socat >/dev/null 2>&1 && ! command -v nc >/dev/null 2>&1; then
    exit 0
  fi

  if [[ -z "${XDG_RUNTIME_DIR:-}" || -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    exit 0
  fi

  SOCKET2="$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/.socket2.sock"

  if [[ ! -S "$SOCKET2" ]]; then
    # Attends un peu si hyprland vient juste de demarrer.
    capot_wait_until 6 0.15 test -S "$SOCKET2" || true
  fi

  if [[ ! -S "$SOCKET2" ]]; then
    exit 0
  fi
fi

journaliser "start hotplug mode=$MODE socket=${SOCKET2:-île} interne=$ECRAN_PORTABLE externe=$ECRAN_EXTERNE"
debug_journaliser "modes close=${LID_CLOSE_MODE:-externe-seul} open=${LID_OPEN_MODE:-etendu}"
debug_journaliser "prompt_hdmi=$HDMI_PROMPT_MODE_SELECT timeout=${HDMI_PROMPT_TIMEOUT_SECS}s debounce=${HDMI_PROMPT_DEBOUNCE_SECS}s dpms_off=$HDMI_DPMS_OFF_BEFORE_PROMPT persistent=$HDMI_PROMPT_PERSISTENT_ON_CANCEL"
[[ "$MODE" == "event" ]] || memoriser_workspace_actif_hotplug || true

etat_capot() {
  local f etat brut
  local vu_open=0
  local vu_closed=0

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
      open|opened|on)
        vu_open=1
        ;;
      closed|close|off)
        vu_closed=1
        ;;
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

ecran_present() {
  local mon="$1"
  if [[ -z "$mon" ]]; then
    return 1
  fi

  local monitors_json
  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    printf '%s\n' "$monitors_json" | hypr_monitor_present_from_json "$mon"
    return ${PIPESTATUS[1]}
  fi

  hyprctl monitors all 2>/dev/null | grep -q "^Monitor ${mon} "
}

ecran_connecte() {
  local mon="$1"
  if [[ -z "$mon" ]]; then
    return 1
  fi

  local monitors_json
  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    printf '%s\n' "$monitors_json" | jq -e --arg mon "$mon" '.[] | select(.name == $mon)' >/dev/null 2>&1
    return $?
  fi

  hyprctl monitors all 2>/dev/null | grep -q "^Monitor ${mon} "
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

ecran_externe_principal_actif() {
  local mon monitors_json

  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    mon="$(printf '%s\n' "$monitors_json" | hypr_primary_external_monitor_from_json "$ECRAN_PORTABLE" "$ECRAN_EXTERNE" | head -n1)"
    if [[ -n "$mon" ]] && printf '%s\n' "$monitors_json" | hypr_monitor_present_from_json "$mon"; then
      printf '%s\n' "$mon"
      return 0
    fi
  fi

  mon="$(liste_ecrans_externes_actifs | head -n1)"
  [[ -n "$mon" ]] || return 1
  printf '%s\n' "$mon"
  return 0
}

# Mode visé : celui choisi pendant la session (île, Réglages, prompt HDMI) tant que l'écran n'a pas été débranché, sinon le
# défaut de lid.conf. Avant, seul lid.conf comptait : « portable seul » ou « miroir » choisis à la main étaient « réparés »
# en « étendu » quelques secondes plus tard, sur l'événement monitorremoved/monitoradded produit par la bascule elle-même.
mode_vise() {
  local voulu
  if [[ "$(etat_capot)" == "closed" ]]; then
    printf '%s\n' "${LID_CLOSE_MODE:-externe-seul}"
    return 0
  fi
  voulu="$(hypr_mode_voulu || true)"
  printf '%s\n' "${voulu:-${LID_OPEN_MODE:-etendu}}"
}

capot_deja_aligne() {
  local mon vise
  vise="$(mode_vise)"

  case "$vise" in
    externe-seul)
      mon="$(ecran_externe_principal_actif || true)"
      [[ -n "$mon" ]] && mode_externe_seul_actif "$mon"
      ;;
    interne-seul)
      mon="$(ecran_externe_principal_actif || true)"
      mode_interne_seul_actif "$mon"
      ;;
    *)
      mon="$(ecran_externe_principal_actif || true)"
      [[ -n "$mon" ]] && mode_etendu_actif "$mon"
      ;;
  esac
}

positionner_externe_sans_chevauchement() {
  local mon_cible="${1:-$ECRAN_EXTERNE}"
  local y_pos=140
  local position="auto-right"
  local monitors_json

  [[ -n "$mon_cible" ]] || return 0

  if ! command -v hyprctl >/dev/null 2>&1; then
    return 0
  fi

  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    local geom
    geom="$(printf '%s\n' "$monitors_json" | jq -r --arg mon "$ECRAN_PORTABLE" '.[] | select(.name == $mon and .disabled == false) | "\(.x|floor) \(.width|floor)"' | head -n1)"
    if [[ -n "$geom" ]]; then
      local x w
      read -r x w <<< "$geom"
      if [[ "$x" =~ ^-?[0-9]+$ ]] && [[ "$w" =~ ^[0-9]+$ ]] && (( w > 0 )); then
        position="$((x + w))x${y_pos}"
      fi
    fi
  fi

  if command -v capot_dry_run_enabled >/dev/null 2>&1 && capot_dry_run_enabled; then
    journaliser "[DRY-RUN] hypr_monitor_set $mon_cible,highrr,${position},1"
    return 0
  fi
  hypr_monitor_set "$mon_cible,highrr,${position},1" >/dev/null 2>&1 || journaliser "echec positionnement externe: $mon_cible"
}

lancement_trop_proche() {
  local action="$1"
  local now last_action="" last_ts=0
  now="$(date +%s)"

  if [[ -f "$LAST_APPLY_FILE" ]]; then
    read -r last_action last_ts < "$LAST_APPLY_FILE" || true
  fi

  if [[ "$last_action" == "$action" && "$last_ts" =~ ^[0-9]+$ ]] && (( now - last_ts < 5 )); then
    return 0
  fi

  printf '%s %s\n' "$action" "$now" > "$LAST_APPLY_FILE"
  return 1
}

lancer_reapplication_capot() {
  local delai="${1:-0.30}"
  local force="${2:-0}"
  local workspace_restore_id="${3:-}"

  if capot_deja_aligne; then
    return 0
  fi

  # Ne pas annuler un mode choisi manuellement via le prompt utilisateur.
  # Le timestamp post-choix est ecrit dans LAST_PROMPT_FILE avec une valeur
  # future (now + TIMEOUT_SECS), donc prev_ts > now indique un choix actif.
  if [[ -f "$LAST_PROMPT_FILE" ]]; then
    local _pm="" _pt=0 _now
    read -r _pm _pt < "$LAST_PROMPT_FILE" || true
    _now="$(date +%s)"
    if [[ "$_pt" =~ ^[0-9]+$ ]] && (( _pt > _now )); then
      debug_journaliser "reapplication ignoree (choix prompt actif pour $_pm)"
      return 0
    fi
  fi

  (
    sleep "$delai"
    if command -v capot_dry_run_enabled >/dev/null 2>&1 && capot_dry_run_enabled; then
      journaliser "[DRY-RUN] reapplication capot force=$force etat=$(etat_capot) ws_restore=${workspace_restore_id:-none}"
      exit 0
    fi
    if [[ "$(etat_capot)" == "closed" ]]; then
      if ! lancement_trop_proche "fermer"; then
        if [[ "$force" == "1" ]]; then
          CAPOT_SILENT=1 CAPOT_FORCE_WALL_RESTORE=1 CAPOT_RESTORE_WORKSPACE_ID="$workspace_restore_id" "$SCRIPT_CAPOT" forcer-fermer >/dev/null 2>&1 || journaliser "echec reapply forcer-fermer"
        else
          CAPOT_SILENT=1 CAPOT_FORCE_WALL_RESTORE=1 CAPOT_RESTORE_WORKSPACE_ID="$workspace_restore_id" "$SCRIPT_CAPOT" fermer >/dev/null 2>&1 || journaliser "echec reapply fermer"
        fi
      fi
    else
      if ! lancement_trop_proche "ouvrir"; then
        local voulu
        voulu="$(hypr_mode_voulu || true)"
        if [[ "$voulu" == "externe-seul" ]]; then
          # « externe seul » choisi capot ouvert : même appel que l'île, sans verrou ni veille.
          CAPOT_SILENT=1 CAPOT_FORCE_WALL_RESTORE=1 CAPOT_RESTORE_WORKSPACE_ID="$workspace_restore_id" \
            LID_CLOSE_MODE=externe-seul LOCK_SANS_EXTERNE=0 SUSPEND_SANS_EXTERNE=0 CAPOT_LOCK_WAIT_SECS=15 \
            "$SCRIPT_CAPOT" forcer-fermer >/dev/null 2>&1 || journaliser "echec reapply externe-seul"
        elif [[ "$force" == "1" ]]; then
          CAPOT_SILENT=1 CAPOT_FORCE_WALL_RESTORE=1 CAPOT_RESTORE_WORKSPACE_ID="$workspace_restore_id" LID_OPEN_MODE="$voulu" \
            CAPOT_LOCK_WAIT_SECS=15 "$SCRIPT_CAPOT" forcer-ouvrir >/dev/null 2>&1 || journaliser "echec reapply forcer-ouvrir"
        else
          CAPOT_SILENT=1 CAPOT_FORCE_WALL_RESTORE=1 CAPOT_RESTORE_WORKSPACE_ID="$workspace_restore_id" LID_OPEN_MODE="$voulu" \
            CAPOT_LOCK_WAIT_SECS=15 "$SCRIPT_CAPOT" ouvrir >/dev/null 2>&1 || journaliser "echec reapply ouvrir"
        fi
      fi
    fi
  ) &
}

extraire_moniteur_evenement() {
  local evenement="$1"
  local payload="$2"
  local champ1="" champ2="" champ3="" mon=""

  case "$evenement" in
    monitoraddedv2|monitorremovedv2)
      IFS=',' read -r champ1 champ2 champ3 <<< "$payload"
      # v2: ID,NOM,DESCRIPTION
      if [[ -n "$champ2" ]]; then
        mon="$champ2"
      else
        mon="$champ1"
      fi
      ;;
    *)
      IFS=',' read -r champ1 champ2 champ3 <<< "$payload"
      # v1: NOM ; fallback accepte "ID,NOM"
      if [[ -n "$champ2" && "$champ1" =~ ^[0-9]+$ ]]; then
        mon="$champ2"
      else
        mon="$champ1"
      fi
      ;;
  esac

  # trim espaces
  mon="${mon#"${mon%%[![:space:]]*}"}"
  mon="${mon%"${mon##*[![:space:]]}"}"
  printf '%s\n' "$mon"
}

hdmi_prompt_trop_proche() {
  local mon="$1"
  local now prev_mon="" prev_ts=0

  now="$(date +%s)"
  if [[ -f "$LAST_PROMPT_FILE" ]]; then
    read -r prev_mon prev_ts < "$LAST_PROMPT_FILE" || true
  fi

  if [[ "$prev_mon" == "$mon" && "$prev_ts" =~ ^[0-9]+$ ]] && (( now - prev_ts < HDMI_PROMPT_DEBOUNCE_SECS )); then
    return 0
  fi

  printf '%s %s\n' "$mon" "$now" > "$LAST_PROMPT_FILE"
  return 1
}

fermer_prompt_hdmi_quickshell() {
  local pid=""
  if [[ ! -f "$HDMI_PROMPT_PID_FILE" ]]; then
    return 0
  fi

  read -r pid < "$HDMI_PROMPT_PID_FILE" || true
  if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
    kill "$pid" >/dev/null 2>&1 || true
  fi
  rm -f "$HDMI_PROMPT_PID_FILE"
}

surveiller_prompt_hdmi_deconnexion() {
  local prompt_pid="$1"
  local mon="$2"

  while kill -0 "$prompt_pid" 2>/dev/null; do
    if ! ecran_connecte "$mon"; then
      kill "$prompt_pid" >/dev/null 2>&1 || true
      return 0
    fi
    if [[ "$(etat_capot)" == "closed" ]]; then
      kill "$prompt_pid" >/dev/null 2>&1 || true
      return 0
    fi
    sleep 0.25
  done
}

demander_mode_ouverture_hdmi() {
  local mon="$1"
  local choix="" mode="" rc=0
  local choix_file="" prompt_pid="" watcher_pid=""

  [[ -n "$mon" ]] || return 1
  [[ "$HDMI_PROMPT_MODE_SELECT" == "1" ]] || return 1
  command -v quickshell >/dev/null 2>&1 || return 1
  [[ -f "$HDMI_PROMPT_QUICKSHELL_PATH" ]] || return 1
  [[ "$(etat_capot)" != "closed" ]] || return 1

  if hdmi_prompt_trop_proche "$mon"; then
    debug_journaliser "prompt ignore (debounce): $mon"
    return 2
  fi

  local iteration=1
  while true; do
    if ! ecran_connecte "$mon"; then
      journaliser "prompt quickshell abandonne (moniteur absent): $mon"
      return 2
    fi
    if [[ "$(etat_capot)" == "closed" ]]; then
      journaliser "prompt quickshell abandonne (capot ferme): $mon"
      return 2
    fi

    # DPMS off uniquement au premier passage pour eviter le flash a chaque relance
    if [[ "$HDMI_DPMS_OFF_BEFORE_PROMPT" == "1" && "$iteration" -eq 1 ]]; then
      hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = \"off\", monitor = \"$mon\" }))" >/dev/null 2>&1 || true
    fi

    choix_file="$(mktemp "$ETAT_DIR/gestion-hotplug-ecrans.quickshell.XXXXXX")"
    : > "$choix_file"

    HDMI_PROMPT_OUTPUT_FILE="$choix_file" \
    HDMI_PROMPT_MONITOR="$mon" \
    HDMI_PROMPT_INTERNAL_MONITOR="$ECRAN_PORTABLE" \
    HDMI_PROMPT_TIMEOUT_SECS="$HDMI_PROMPT_TIMEOUT_SECS" \
    quickshell -p "$HDMI_PROMPT_QUICKSHELL_PATH" -n >/dev/null 2>&1 &
    prompt_pid="$!"
    printf '%s\n' "$prompt_pid" > "$HDMI_PROMPT_PID_FILE"

    surveiller_prompt_hdmi_deconnexion "$prompt_pid" "$mon" &
    watcher_pid="$!"

    if wait "$prompt_pid"; then
      rc=0
    else
      rc=$?
    fi

    kill "$watcher_pid" >/dev/null 2>&1 || true
    wait "$watcher_pid" >/dev/null 2>&1 || true
    rm -f "$HDMI_PROMPT_PID_FILE"

    # Laisse au compositeur Wayland le temps de retirer la surface QuickShell
    # avant d'appliquer le mode (evite les artefacts visuels).
    sleep 0.35

    choix="$(head -n1 "$choix_file" 2>/dev/null || true)"
    rm -f "$choix_file"

    case "$choix" in
      etendu|externe-seul) mode="$choix" ;;
      *) mode="" ;;
    esac

    if [[ -n "$mode" ]]; then
      # Le moniteur est parfois marque "disabled" apres dpms off: on le reveille
      # avant d'appeler le script capot pour eviter un fallback en interne-seul.
      # Position 0x0 evitee pour supprimer les warnings de chevauchement Hyprland.
      hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = \"on\", monitor = \"$mon\" }))" >/dev/null 2>&1 || true
      positionner_externe_sans_chevauchement "$mon"
      capot_wait_until 6 0.15 ecran_present "$mon" >/dev/null 2>&1 || true

      if [[ "$mode" == "externe-seul" ]]; then
        if ! lancement_trop_proche "fermer"; then
          CAPOT_SILENT=1 \
          CAPOT_FORCE_WALL_RESTORE=1 \
          LID_CLOSE_MODE="externe-seul" \
          ECRAN_EXTERNE_PREFERE="$mon" \
          "$SCRIPT_CAPOT" forcer-fermer >/dev/null 2>&1 || journaliser "echec choix quickshell mode=$mode mon=$mon"
        fi
      else
        if ! lancement_trop_proche "ouvrir"; then
          CAPOT_SILENT=1 \
          CAPOT_FORCE_WALL_RESTORE=1 \
          LID_OPEN_MODE="$mode" \
          ECRAN_EXTERNE_PREFERE="$mon" \
          "$SCRIPT_CAPOT" forcer-ouvrir >/dev/null 2>&1 || journaliser "echec choix quickshell mode=$mode mon=$mon"
        fi
      fi
      hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = \"on\", monitor = \"$mon\" }))" >/dev/null 2>&1 || true
      # Pour externe-seul: un refresh wallpaper supplementaire a 3s pour attraper
      # ce qui survient apres le watchdog (repositionnement HDMI post-correction).
      # Reapplique le fond COURANT de l'ile (dynamique-island-wallpaper), pas l'ancien
      # startup_wallpaper.sh : celui-ci a sa propre memoire separee
      # (~/.config/dernier_wallpaper.txt) jamais mise a jour par les choix
      # faits depuis l'ile, donc figee sur un vieux fond des le premier appel
      # de ce chemin (chaque demarrage docke/capot ferme reappliquait ainsi
      # un fond perime au lieu du bon).
      if [[ "$mode" == "externe-seul" ]]; then
        local _wall_script="$HOME/.config/quickshell/dynamique-island/scripts/wallpaper.sh"
        local _wall_state="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper"
        (
          exec 9>&- 2>/dev/null || true
          sleep 3.0
          if [[ -x "$_wall_script" ]]; then
            _courant="$(cat "$_wall_state" 2>/dev/null || true)"
            if [[ -n "$_courant" && -f "$_courant" ]]; then
              bash "$_wall_script" set "$_courant" "$mon" >/dev/null 2>&1 || true
            fi
          fi
        ) >/dev/null 2>&1 &
      fi
      journaliser "mode choisi via quickshell: $mode ($mon)"
      # Bloque les evenements socket accumules pendant le prompt (fenetre courte: 5s suffit).
      printf '%s %s\n' "$mon" "$(( $(date +%s) + 5 ))" > "$LAST_PROMPT_FILE"
      return 0
    fi

    hyprctl eval "hl.dispatch(hl.dsp.dpms({ action = \"on\", monitor = \"$mon\" }))" >/dev/null 2>&1 || true

    if ! ecran_connecte "$mon"; then
      journaliser "prompt quickshell ferme (deconnexion HDMI): $mon"
      return 2
    fi
    if [[ "$(etat_capot)" == "closed" ]]; then
      journaliser "prompt quickshell ferme (capot ferme): $mon"
      return 2
    fi

    if [[ "$HDMI_PROMPT_PERSISTENT_ON_CANCEL" == "1" ]]; then
      journaliser "prompt quickshell annule/timeout rc=$rc mon=$mon (relance)"
      sleep 0.25
      iteration=$(( iteration + 1 ))
      continue
    fi

    # Annulation/timeout: evenement deja traite, on n'applique pas de fallback.
    journaliser "prompt quickshell annule/timeout rc=$rc mon=$mon"
    return 2
  done
}

gerer_evenement() {
  local ligne="$1"
  local evenement payload mon rc_prompt=0 ws_restaurer=""

  evenement="${ligne%%>>*}"
  payload="${ligne#*>>}"
  mon="$(extraire_moniteur_evenement "$evenement" "$payload")"
  debug_journaliser "event=$evenement payload=$payload"
  # Écran virtuel (essais, partage d'écran) : ce n'est pas un branchement. Ni mode, ni son, ni notification, ni fenêtres déplacées.
  [[ "$mon" != HEADLESS-* ]] || return 0
  if [[ "$evenement" != "monitorremoved" && "$evenement" != "monitorremovedv2" ]]; then
    memoriser_workspace_actif_hotplug || true
  fi

  case "$evenement" in
    monitoradded|monitoraddedv2)
      # Exemples payload:
      # - monitoradded: "HDMI-A-1"
      # - monitoraddedv2: "3,HDMI-A-1,DESCRIPTION"
      if [[ -n "$mon" && "$mon" != "$ECRAN_PORTABLE" && "$mon" != "FALLBACK" ]] && [[ -n "$(hypr_mode_voulu || true)" ]]; then
        # Même écran (même identifiant) que celui dont on a choisi le mode : c'est NOTRE rallumage (bascule), pas un
        # branchement. Pas de choix HDMI ; on vérifie seulement que le mode choisi est bien en place.
        debug_journaliser "reapparition de $mon apres bascule: mode voulu conserve"
        lancer_reapplication_capot 0.35 1
        basculer_audio_hdmi_async 0.8
        reappliquer_curseur_async 0.45
      elif [[ -n "$mon" && "$mon" != "$ECRAN_PORTABLE" && "$mon" != "FALLBACK" ]]; then
        # Vrai branchement (câble rebranché : nouvel identifiant) : un mode choisi pour l'écran précédent ne vaut plus.
        hypr_mode_voulu_effacer
        if demander_mode_ouverture_hdmi "$mon"; then
          rc_prompt=0
        else
          rc_prompt=$?
        fi
        if [[ "$rc_prompt" -eq 1 ]]; then
          positionner_externe_sans_chevauchement "$mon"
          # Petit delai pour laisser Hyprland finaliser l'activation du moniteur.
          lancer_reapplication_capot 0.35 1
        fi
        basculer_audio_hdmi_async 0.8
        reappliquer_curseur_async 0.45
      elif [[ "$mon" == "$ECRAN_PORTABLE" ]] && [[ "$(etat_capot)" == "closed" ]]; then
        lancer_reapplication_capot 0.20 1
        reappliquer_curseur_async 0.35
      fi
      ;;
    monitorremoved|monitorremovedv2)
      # Exemples payload:
      # - monitorremoved: "HDMI-A-1"
      # - monitorremovedv2: "3,HDMI-A-1,DESCRIPTION"
      if [[ -n "$mon" && "$mon" != "$ECRAN_PORTABLE" ]] && ecran_connecte "$mon"; then
        # Toujours dans la liste (éteint) : c'est NOTRE extinction (portable seul), le câble n'a pas bougé. Avant, ce cas
        # relançait la réapplication du mode par défaut, qui rallumait l'écran 5 à 10 s après « portable seul ».
        debug_journaliser "extinction de $mon par bascule: rien a reparer"
        basculer_audio_hdmi_async 0.7
        reappliquer_curseur_async 0.30
      elif [[ -n "$mon" && "$mon" != "$ECRAN_PORTABLE" ]]; then
        # Débranchement réel : le mode choisi pour cet écran n'a plus de sens, on retombe sur le défaut de lid.conf.
        hypr_mode_voulu_effacer
        ws_restaurer="$(workspace_actif_externe_memorise_hotplug || true)"
        if [[ -z "$ws_restaurer" ]]; then
          ws_restaurer="$(workspace_actif_memorise_hotplug || true)"
        fi
        if [[ -z "$ws_restaurer" ]]; then
          ws_restaurer="$(hotplug_workspace_actif_id || true)"
        fi
        fermer_prompt_hdmi_quickshell
        lancer_reapplication_capot 0.10 1 "$ws_restaurer"
        basculer_audio_hdmi_async 0.7
        reappliquer_curseur_async 0.30
      fi
      ;;
    configreloaded)
      if [[ "$(etat_capot)" == "closed" ]]; then
        lancer_reapplication_capot 0.20 1
      fi
      reappliquer_curseur_async 0.35
      ;;
  esac
}

gerer_etat_initial() {
  local mon rc_prompt=0

  # Si l'ecran externe est deja branche au demarrage,
  # on affiche le meme choix que lors d'un hotplug.
  basculer_audio_hdmi_async 0.2
  [[ "$(etat_capot)" != "closed" ]] || return 0
  mon="$(ecran_externe_principal_actif || true)"
  [[ -n "$mon" && "$mon" != "$ECRAN_PORTABLE" ]] || return 0

  # Ne pas re-afficher le prompt si un mode est deja actif (ex: redemarrage daemon).
  # Cela evite de perturber une configuration en cours.
  if mode_etendu_actif "$mon" || mode_externe_seul_actif "$mon"; then
    journaliser "etat initial detecte: mode deja actif pour $mon, prompt ignore"
    basculer_audio_hdmi_async 0.5
    reappliquer_curseur_async 0.45
    return 0
  fi

  journaliser "etat initial detecte: externe=$mon"
  if demander_mode_ouverture_hdmi "$mon"; then
    rc_prompt=0
  else
    rc_prompt=$?
  fi

  if [[ "$rc_prompt" -eq 1 ]]; then
    positionner_externe_sans_chevauchement "$mon"
    lancer_reapplication_capot 0.35 1
  fi
  basculer_audio_hdmi_async 0.5
  reappliquer_curseur_async 0.45
}

case "$MODE" in
  event) gerer_evenement "${2:-}"; exit 0 ;;
  init) sleep 1; gerer_etat_initial; exit 0 ;;
esac

# Laisse Hyprland stabiliser les moniteurs, puis traite le cas
# "HDMI deja connecte au demarrage".
(
  sleep 1
  gerer_etat_initial
) &

while true; do
  if command -v socat >/dev/null 2>&1; then
    while IFS= read -r ligne; do
      gerer_evenement "$ligne"
    done < <(exec 9>&-; socat -u "UNIX-CONNECT:$SOCKET2" - 2>/dev/null || true) || true
  else
    while IFS= read -r ligne; do
      gerer_evenement "$ligne"
    done < <(exec 9>&-; nc -U "$SOCKET2" 2>/dev/null || true) || true
  fi

  # Reconnexion en cas de reload/crash socket.
  sleep 0.6
done
