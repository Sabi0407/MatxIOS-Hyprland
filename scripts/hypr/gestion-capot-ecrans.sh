#!/bin/bash
set -euo pipefail

# Réglages passés par l'environnement (appels manuels, ex. LOCK_SANS_EXTERNE=0 ./gestion-capot-ecrans.sh fermer) : lus
# AVANT que ce script pose ses propres valeurs par défaut, sinon le défaut passait pour une consigne de l'appelant.
ENV_LOCK_OVERRIDE="${LOCK_SANS_EXTERNE-}"
ENV_SUSPEND_OVERRIDE="${SUSPEND_SANS_EXTERNE-}"

COMMON_SCRIPT="$HOME/.config/Scripts/hypr/capot-wallpaper-common.sh"
if [[ -f "$COMMON_SCRIPT" ]]; then
  # shellcheck disable=SC1090
  source "$COMMON_SCRIPT"
fi

# Hyprland 0.57 (config Lua) : `hyprctl dispatch <nom> <args>` n'est plus une syntaxe valide (erreur Lua, ignorée ici),
# donc les espaces de travail restaient sur l'écran désactivé. On passe par `hyprctl eval` avec les dispatchers hl.dsp.*.
# Marqueur « externe seul » (tmpfs, effacé à la déconnexion) : hyprland.lua le lit à chaque chargement/rechargement
# (hyprctl reload, changement de fond d'écran…) pour garder l'écran du portable éteint ; sinon le rechargement le rallumait
# à côté de l'externe resté en 0x0 → « le moniteur HDMI-A-1 chevauche un ou plusieurs autres ».
MARQUEUR_EXTERNE_SEUL="${XDG_RUNTIME_DIR:-/tmp}/hypr-externe-seul"
marquer_externe_seul()   { : > "$MARQUEUR_EXTERNE_SEUL" 2>/dev/null || true; }
effacer_marqueur_externe_seul() { rm -f "$MARQUEUR_EXTERNE_SEUL" 2>/dev/null || true; }
hypr_ws_move()      { hyprctl eval "hl.dispatch(hl.dsp.workspace.move({ workspace = $1, monitor = \"$2\" }))" >/dev/null 2>&1; }
hypr_ws_focus()     { hyprctl eval "hl.dispatch(hl.dsp.focus({ workspace = $1 }))" >/dev/null 2>&1; }
hypr_focus_mon()    { hyprctl eval "hl.dispatch(hl.dsp.focus({ monitor = \"$1\" }))" >/dev/null 2>&1; }
hypr_cursor_move()  { hyprctl eval "hl.dispatch(hl.dsp.cursor.move({ x = $1, y = $2 }))" >/dev/null 2>&1; }
hypr_win_to_ws()    { hyprctl eval "hl.dispatch(hl.dsp.window.move({ workspace = $1, follow = false, window = \"address:$2\" }))" >/dev/null 2>&1; }

ECRAN_PORTABLE="${ECRAN_PORTABLE:-${CAPOT_DEFAULT_INTERNAL_MONITOR:-eDP-1}}"
ECRAN_EXTERNE_PREFERE="${ECRAN_EXTERNE_PREFERE:-${CAPOT_DEFAULT_EXTERNAL_MONITOR:-HDMI-A-1}}"
ACTION="${1:-}"

ETAT_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/hypr"
LOCK_FILE="$ETAT_DIR/gestion-capot-ecrans.lock"
LOG_FILE="$ETAT_DIR/gestion-capot-ecrans.log"
FICHIER_DERNIERE_ACTION="$ETAT_DIR/gestion-capot-ecrans.action"
FICHIER_WORKSPACES_PORTABLE="$ETAT_DIR/gestion-capot-ecrans.portable_workspaces"
FICHIER_WORKSPACE_ACTIF="$ETAT_DIR/gestion-capot-ecrans.active-workspace"
FICHIER_GARDE_CURSEUR_PID="$ETAT_DIR/gestion-capot-ecrans.cursor_guard.pid"
FICHIER_TRANSITION_EPOCH="$ETAT_DIR/gestion-capot-ecrans.transition.epoch"
FICHIER_GENERATION="$ETAT_DIR/gestion-capot-ecrans.generation"
ID_EXECUTION=""

CONFIG_CAPOT_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/lid.conf"
AUDIO_SWITCH_SCRIPT="$HOME/.config/Scripts/system/appareils/audio-hdmi-auto-switch.sh"

POSITION_PORTABLE_OUVERT="0x140"
POSITION_EXTERNE_OUVERT_Y="140"
POSITION_EXTERNE_SAFE_X="1920"
POSITION_EXTERNE_SAFE_STEP="1920"

QUICKSHELL_TRANSITION_PATH="$HOME/.config/quickshell/ecrans/CapotTransition.qml"
WALLPAPER_REFRESH_LOCK="$ETAT_DIR/gestion-capot-ecrans.wallpaper.lock"

MODE_FERMETURE="externe-seul"
MODE_OUVERTURE="etendu"
AUDIO_AUTO_SWITCH=1
LOCK_SANS_EXTERNE=1
SUSPEND_SANS_EXTERNE=1
SUSPEND_DELAY_SECS=2
GARDE_CURSEUR_SECONDES=0
WATCHDOG_ESSAIS=8
WATCHDOG_INTERVAL=0.35
LID_OPEN_ULTRA_SIMPLE=1
ACTION_DEBOUNCE_SECS=12
LID_OPEN_WAIT_SECS=10
CAPOT_SILENT_MODE=0

mkdir -p "$ETAT_DIR"

journaliser() {
  printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$$" "$*" >> "$LOG_FILE"
}

normaliser_bool() {
  case "${1:-}" in
    1|true|TRUE|yes|YES|on|ON) printf '1\n' ;;
    *) printf '0\n' ;;
  esac
}

charger_configuration() {
  # Les appels "hotplug/popup" passent parfois des overrides via l'environnement
  # (ex: LID_OPEN_MODE=interne-seul). On les preserve pour qu'ils ne soient pas ecrases
  # par le source de lid.conf.
  local env_lid_close_override="${LID_CLOSE_MODE-}"
  local env_lid_open_override="${LID_OPEN_MODE-}"
  local env_ecran_interne_override="${ECRAN_PORTABLE-}"
  local env_ecran_externe_override="${ECRAN_EXTERNE_PREFERE-}"
  local env_capot_silent_override="${CAPOT_SILENT-}"
  local env_capot_restore_workspace_override="${CAPOT_RESTORE_WORKSPACE_ID-}"
  # Permet de desactiver verrou/suspension via env (utile pour les appels manuels).
  local env_lock_override="$ENV_LOCK_OVERRIDE"
  local env_suspend_override="$ENV_SUSPEND_OVERRIDE"

  if [[ -f "$CONFIG_CAPOT_FILE" ]]; then
    # shellcheck disable=SC1090
    source "$CONFIG_CAPOT_FILE"
  fi

  [[ -n "$env_lid_close_override" ]] && LID_CLOSE_MODE="$env_lid_close_override"
  [[ -n "$env_lid_open_override" ]] && LID_OPEN_MODE="$env_lid_open_override"
  [[ -n "$env_ecran_interne_override" ]] && ECRAN_PORTABLE="$env_ecran_interne_override"
  [[ -n "$env_ecran_externe_override" ]] && ECRAN_EXTERNE_PREFERE="$env_ecran_externe_override"
  [[ -n "$env_capot_silent_override" ]] && CAPOT_SILENT="$env_capot_silent_override"
  [[ -n "$env_capot_restore_workspace_override" ]] && CAPOT_RESTORE_WORKSPACE_ID="$env_capot_restore_workspace_override"
  [[ -n "$env_lock_override" ]] && LOCK_SANS_EXTERNE="$env_lock_override"
  [[ -n "$env_suspend_override" ]] && SUSPEND_SANS_EXTERNE="$env_suspend_override"

  MODE_FERMETURE="${LID_CLOSE_MODE:-${MODE_FERMETURE:-externe-seul}}"
  MODE_OUVERTURE="${LID_OPEN_MODE:-${MODE_OUVERTURE:-etendu}}"

  AUDIO_AUTO_SWITCH="$(normaliser_bool "${AUDIO_AUTO_SWITCH:-1}")"
  LOCK_SANS_EXTERNE="$(normaliser_bool "${LOCK_SANS_EXTERNE:-1}")"
  SUSPEND_SANS_EXTERNE="$(normaliser_bool "${SUSPEND_SANS_EXTERNE:-1}")"

  SUSPEND_DELAY_SECS="${SUSPEND_DELAY_SECS:-2}"
  GARDE_CURSEUR_SECONDES="${GARDE_CURSEUR_SECONDES:-180}"
  WATCHDOG_ESSAIS="${WATCHDOG_ESSAIS:-8}"
  WATCHDOG_INTERVAL="${WATCHDOG_INTERVAL:-0.35}"
  LID_OPEN_ULTRA_SIMPLE="$(normaliser_bool "${LID_OPEN_ULTRA_SIMPLE:-1}")"
  ACTION_DEBOUNCE_SECS="${ACTION_DEBOUNCE_SECS:-12}"
  LID_OPEN_WAIT_SECS="${LID_OPEN_WAIT_SECS:-10}"
  CAPOT_SILENT_MODE="$(normaliser_bool "${CAPOT_SILENT:-0}")"

  case "$MODE_FERMETURE" in
    externe-seul|interne-seul) ;;
    *) MODE_FERMETURE="externe-seul" ;;
  esac

  case "$MODE_OUVERTURE" in
    etendu|interne-seul) ;;
    *) MODE_OUVERTURE="etendu" ;;
  esac

  [[ "$SUSPEND_DELAY_SECS" =~ ^[0-9]+$ ]] || SUSPEND_DELAY_SECS=2
  [[ "$GARDE_CURSEUR_SECONDES" =~ ^[0-9]+$ ]] || GARDE_CURSEUR_SECONDES=180
  [[ "$WATCHDOG_ESSAIS" =~ ^[0-9]+$ ]] || WATCHDOG_ESSAIS=8
  [[ "$ACTION_DEBOUNCE_SECS" =~ ^[0-9]+$ ]] || ACTION_DEBOUNCE_SECS=12
  [[ "$LID_OPEN_WAIT_SECS" =~ ^[0-9]+$ ]] || LID_OPEN_WAIT_SECS=10
  (( LID_OPEN_WAIT_SECS >= 1 )) || LID_OPEN_WAIT_SECS=10
}

mode_silencieux() {
  [[ "${CAPOT_SILENT_MODE:-0}" == "1" ]]
}

debug_journaliser() {
  if command -v capot_debug_enabled >/dev/null 2>&1 && capot_debug_enabled; then
    journaliser "[DEBUG] $*"
  fi
}

acquerir_verrou() {
  local wait_secs="${CAPOT_LOCK_WAIT_SECS:-0}"

  if command -v flock >/dev/null 2>&1; then
    exec 9>"$LOCK_FILE"
    if [[ "$wait_secs" =~ ^[0-9]+$ ]] && (( wait_secs > 0 )); then
      flock -w "$wait_secs" 9 || return 1
    else
      flock -n 9 || return 1
    fi
  fi
}

# Chaque exécution qui change vraiment les écrans « prend la main » en inscrivant son identifiant. Les tâches de fond lancées
# par une exécution précédente (watchdog, restauration des bureaux, fond d'écran, garde du curseur, veille…) s'arrêtent alors
# d'elles-mêmes. Avant, elles se comparaient au NOM de la dernière action (« ouvrir »), identique pour étendu et miroir :
# un vieux watchdog « étendu » défaisait donc le miroir qui venait d'être choisi.
declarer_execution() {
  ID_EXECUTION="$$.$(date +%s%N)"
  printf '%s\n' "$ID_EXECUTION" > "$FICHIER_GENERATION"
}

execution_perimee() {
  [[ "$(cat "$FICHIER_GENERATION" 2>/dev/null || true)" != "$ID_EXECUTION" ]]
}

# Tâches de fond : n'agissent que sous le verrou principal (jamais en même temps qu'une nouvelle exécution, que le watchdog
# n'avait pas à attendre jusqu'ici) et seulement si leur exécution est encore la plus récente.
corriger_sous_verrou() {
  (
    exec 9>"$LOCK_FILE" || exit 0
    flock -w 20 9 || exit 0
    execution_perimee && exit 0
    "$@"
  ) || true
}

# Dernier filet : plus aucun écran réel allumé (cas vécu : tout éteint, seul FALLBACK restait) → on rallume le portable.
garantir_un_ecran_actif() {
  local n
  n="$(hypr_ecrans_actifs_nombre)"
  if [[ "$n" =~ ^[0-9]+$ ]] && (( n > 0 )); then
    return 0
  fi
  journaliser "ALERTE: aucun ecran actif, reactivation du portable"
  effacer_marqueur_externe_seul
  hypr_mode_voulu_effacer
  hypr_monitor_set "$ECRAN_PORTABLE,preferred,${POSITION_PORTABLE_OUVERT},1" || true
  hypr_dpms_on "$ECRAN_PORTABLE" || true
  return 1
}

# Mode d'écran choisi : retenu AVANT l'application, pour que le script de branchement (qui réagit aux événements de nos
# propres extinctions/rallumages) vise le même mode que nous au lieu du défaut de lid.conf.
memoriser_mode_voulu() {
  hypr_mode_voulu_ecrire "$1" "${2:-}"
}

# Écran externe à utiliser : allumé en priorité, sinon branché mais éteint (« portable seul » → un autre mode), sinon on lui
# laisse quelques secondes pour apparaître (sortie de DPMS, branchement en cours). Avant, on attendait 5 s pour rien dès que
# l'externe était éteint.
trouver_ecran_externe() {
  local mon
  mon="$(ecran_externe_principal_actif || true)"
  [[ -n "$mon" ]] || mon="$(ecran_externe_principal || true)"
  if [[ -z "$mon" ]]; then
    capot_wait_until "${1:-3}" 0.20 ecran_externe_principal >/dev/null 2>&1 || true
    mon="$(ecran_externe_principal || true)"
  fi
  printf '%s\n' "$mon"
}

notifier() {
  local titre="$1" message="$2"
  [[ -z "$titre" && -z "$message" ]] && return 0
  if command -v notify-send >/dev/null 2>&1; then
    if [[ -z "$titre" ]]; then
      notify-send -a "Hyprland" -u low -i video-display "$message" -t 1800 >/dev/null 2>&1 || true
    else
      notify-send -a "Hyprland" -u low -i video-display "$titre" "$message" -t 1800 >/dev/null 2>&1 || true
    fi
  fi
}

notifier_apres_delai() {
  local delai="$1"
  local titre="$2"
  local message="$3"

  (
    exec 9>&- 2>/dev/null || true
    sleep "$delai"
    notifier "$titre" "$message"
  ) >/dev/null 2>&1 &
}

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

lancer_transition_capot() {
  local mode="${1:-ouvrir}"
  local pre_delay_ms="60"
  local in_ms="180"
  local hold_ms="90"
  local out_ms="320"
  local max_opacity="0.90"
  local maintenant dernier_mode="" dernier_ts=0

  if [[ "$mode" == "fermer" ]]; then
    pre_delay_ms="0"
    in_ms="240"
    hold_ms="120"
    out_ms="360"
    max_opacity="0.94"
  else
    pre_delay_ms="70"
    in_ms="180"
    hold_ms="40"
    out_ms="420"
    max_opacity="0.88"
  fi

  if ! command -v quickshell >/dev/null 2>&1; then
    return 0
  fi

  maintenant="$(date +%s)"
  if [[ -f "$FICHIER_TRANSITION_EPOCH" ]]; then
    read -r dernier_mode dernier_ts < "$FICHIER_TRANSITION_EPOCH" || true
  fi
  if [[ "$dernier_mode" == "$mode" && "$dernier_ts" =~ ^[0-9]+$ ]] && (( maintenant - dernier_ts < 4 )); then
    journaliser "transition ignoree (doublon): $mode"
    return 0
  fi
  printf '%s %s\n' "$mode" "$maintenant" > "$FICHIER_TRANSITION_EPOCH"

  # Tue une instance existante silencieusement (pkill évite les messages IPC)
  pkill -f "quickshell.*CapotTransition" >/dev/null 2>&1 || true
  # Lance en arrière-plan pour ne pas bloquer le switch écran
  (
    exec 9>&- 2>/dev/null || true
    env \
      CAPOT_TRANSITION_MODE="$mode" \
      CAPOT_TRANSITION_PRE_DELAY_MS="$pre_delay_ms" \
      CAPOT_TRANSITION_IN_MS="$in_ms" \
      CAPOT_TRANSITION_HOLD_MS="$hold_ms" \
      CAPOT_TRANSITION_OUT_MS="$out_ms" \
      CAPOT_TRANSITION_MAX_OPACITY="$max_opacity" \
      quickshell -p "$QUICKSHELL_TRANSITION_PATH" -n >/dev/null 2>&1 || true
  ) &

  # Attend que l'overlay soit opaque avant de faire le switch
  # fermer : pre_delay + fade_in | ouvrir : juste un court délai de lancement
  local wait_ms=$(( pre_delay_ms + in_ms ))
  local wait_s=$(( wait_ms / 1000 ))
  local wait_ms_rem=$(( wait_ms % 1000 ))
  if (( wait_ms_rem > 0 )); then
    sleep "${wait_s}.$(printf '%03d' "$wait_ms_rem")"
  elif (( wait_s > 0 )); then
    sleep "$wait_s"
  fi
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

liste_ecrans_externes_tous() {
  local monitors_json
  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    printf '%s\n' "$monitors_json" | hypr_all_external_monitor_names_from_json "$ECRAN_PORTABLE"
    return ${PIPESTATUS[1]}
  fi

  hyprctl monitors all 2>/dev/null \
    | awk '/^Monitor /{print $2}' \
    | grep -v "^${ECRAN_PORTABLE}$" || true
}

prepositionner_externes_pour_ouverture() {
  local base_x step idx mon pos_x
  base_x="${POSITION_EXTERNE_SAFE_X:-1920}"
  step="${POSITION_EXTERNE_SAFE_STEP:-1920}"
  [[ "$base_x" =~ ^[0-9]+$ ]] || base_x=1920
  [[ "$step" =~ ^[0-9]+$ ]] || step=1920
  idx=0

  while read -r mon; do
    [[ -n "$mon" ]] || continue
    pos_x=$((base_x + (idx * step)))
    hypr_monitor_set "$mon,highrr,${pos_x}x${POSITION_EXTERNE_OUVERT_Y},1" >/dev/null 2>&1 || true
    idx=$((idx + 1))
  done < <(liste_ecrans_externes_actifs)
  # Un externe éteint n'est PAS repositionné ici : une règle moniteur est complète (elle allume l'écran), ce qui rallumait
  # l'externe même quand on voulait « portable seul ».
}

ecran_present() {
  local mon="$1"
  if [[ -z "$mon" ]]; then
    return 1
  fi

  if command -v jq >/dev/null 2>&1; then
    local monitors_json
    if monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
      printf '%s\n' "$monitors_json" | hypr_monitor_present_from_json "$mon"
      return $?
    fi
  fi

  hyprctl monitors all 2>/dev/null | grep -q "^Monitor ${mon} "
}

ecran_externe_principal() {
  local mon monitors_json

  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    mon="$(printf '%s\n' "$monitors_json" | hypr_primary_external_monitor_from_json "$ECRAN_PORTABLE" "$ECRAN_EXTERNE_PREFERE" | head -n1)"
    if [[ -n "$mon" ]]; then
      printf '%s\n' "$mon"
      return 0
    fi
  fi

  mon="$(liste_ecrans_externes_actifs | head -n1)"
  [[ -n "$mon" ]] || mon="$(liste_ecrans_externes_tous | head -n1)"
  [[ -n "$mon" ]] || return 1
  printf '%s\n' "$mon"
  return 0
}

ecran_externe_principal_actif() {
  local mon monitors_json

  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    mon="$(printf '%s\n' "$monitors_json" | hypr_primary_external_monitor_from_json "$ECRAN_PORTABLE" "$ECRAN_EXTERNE_PREFERE" | head -n1)"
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

sorties_actives_csv() {
  local monitors_json
  if command -v jq >/dev/null 2>&1 && monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    printf '%s\n' "$monitors_json" | hypr_enabled_outputs_csv_from_json
    return ${PIPESTATUS[1]}
  fi

  local fallback
  fallback="$(ecran_externe_principal || true)"
  if [[ -n "$fallback" ]]; then
    printf '%s\n' "$fallback"
  else
    printf '%s\n' "$ECRAN_PORTABLE"
  fi
}

action_trop_rapprochee() {
  local action="$1"
  local force="${2:-0}"
  local maintenant derniere_action="" dernier_ts=0

  maintenant="$(date +%s)"

  if [[ "$force" == "1" ]]; then
    printf '%s %s\n' "$action" "$maintenant" > "$FICHIER_DERNIERE_ACTION"
    return 1
  fi

  if [[ -f "$FICHIER_DERNIERE_ACTION" ]]; then
    read -r derniere_action dernier_ts < "$FICHIER_DERNIERE_ACTION" || true
  fi

  if [[ "$derniere_action" == "$action" && "$dernier_ts" =~ ^[0-9]+$ ]] && (( maintenant - dernier_ts <= ACTION_DEBOUNCE_SECS )); then
    journaliser "action ignoree (trop proche): $action"
    return 0
  fi

  printf '%s %s\n' "$action" "$maintenant" > "$FICHIER_DERNIERE_ACTION"
  return 1
}

derniere_action_capot() {
  local derniere_action="" dernier_ts=""
  if [[ -f "$FICHIER_DERNIERE_ACTION" ]]; then
    read -r derniere_action dernier_ts < "$FICHIER_DERNIERE_ACTION" || true
  fi
  printf '%s\n' "$derniere_action"
}

workspace_actif_id() {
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

workspace_id_valide() {
  local ws="${1:-}"
  [[ "$ws" =~ ^[0-9]+$ ]] && (( ws > 0 ))
}

sauvegarder_workspace_actif() {
  local ws=""
  if workspace_id_valide "${CAPOT_RESTORE_WORKSPACE_ID:-}"; then
    ws="${CAPOT_RESTORE_WORKSPACE_ID}"
    debug_journaliser "workspace restore override: $ws"
  else
    ws="$(workspace_actif_id || true)"
  fi

  if workspace_id_valide "$ws"; then
    printf '%s\n' "$ws" > "$FICHIER_WORKSPACE_ACTIF"
  fi
}

restaurer_workspace_actif() {
  local ws=""
  if [[ ! -f "$FICHIER_WORKSPACE_ACTIF" ]]; then
    return 0
  fi
  ws="$(cat "$FICHIER_WORKSPACE_ACTIF" 2>/dev/null || true)"
  if workspace_id_valide "$ws"; then
    hypr_ws_focus "$ws" || true
  fi
}

restaurer_workspace_actif_differe() {
  (
    exec 9>&- 2>/dev/null || true
    sleep 0.45
    execution_perimee && exit 0
    restaurer_workspace_actif
    sleep 0.45
    execution_perimee && exit 0
    restaurer_workspace_actif
  ) >/dev/null 2>&1 &
}

arreter_hard_lock_curseur() {
  local pid=""
  if [[ ! -f "$FICHIER_GARDE_CURSEUR_PID" ]]; then
    return 0
  fi

  pid="$(cat "$FICHIER_GARDE_CURSEUR_PID" 2>/dev/null || true)"
  if [[ "$pid" =~ ^[0-9]+$ ]] && kill -0 "$pid" 2>/dev/null; then
    kill "$pid" >/dev/null 2>&1 || true
  fi
  rm -f "$FICHIER_GARDE_CURSEUR_PID"
}

centrer_curseur_sur_ecran() {
  local mon="$1"
  if ! command -v jq >/dev/null 2>&1; then
    return 0
  fi

  local x y w h cx cy
  read -r x y w h < <(
    hyprctl -j monitors all 2>/dev/null \
      | jq -r --arg mon "$mon" '.[] | select(.name == $mon and .disabled == false) | "\(.x) \(.y) \(.width) \(.height)"' \
      | head -n1
  )

  if [[ -z "${x:-}" || -z "${y:-}" || -z "${w:-}" || -z "${h:-}" ]]; then
    return 0
  fi

  cx=$((x + (w / 2)))
  cy=$((y + (h / 2)))
  hypr_cursor_move "$cx" "$cy" || true
}

curseur_sur_ecran() {
  local mon="$1"
  local mon_geom=""
  local cursor_geom=""
  local mx my mw mh cx cy

  if [[ -z "$mon" ]]; then
    return 1
  fi

  if ! command -v jq >/dev/null 2>&1; then
    return 0
  fi

  mon_geom="$(
    hyprctl -j monitors all 2>/dev/null \
      | jq -r --arg mon "$mon" '.[] | select(.name == $mon and .disabled == false) | "\(.x|floor) \(.y|floor) \(.width|floor) \(.height|floor)"' \
      | head -n1
  )"
  cursor_geom="$(
    hyprctl -j cursorpos 2>/dev/null \
      | jq -r '"\(.x|floor) \(.y|floor)"'
  )"

  read -r mx my mw mh <<< "$mon_geom"
  read -r cx cy <<< "$cursor_geom"

  if [[ -z "${mx:-}" || -z "${my:-}" || -z "${mw:-}" || -z "${mh:-}" || -z "${cx:-}" || -z "${cy:-}" ]]; then
    return 0
  fi

  (( cx >= mx && cx < mx + mw && cy >= my && cy < my + mh ))
}

portable_desactive() {
  local monitors_json
  if ! command -v jq >/dev/null 2>&1 || ! monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    local monitors_text=""
    monitors_text="$(hyprctl monitors all 2>/dev/null || true)"
    if [[ -z "$monitors_text" ]]; then
      return 1
    fi
    if ! grep -q "^Monitor ${ECRAN_PORTABLE} " <<<"$monitors_text"; then
      return 0
    fi
    grep -A 24 "^Monitor ${ECRAN_PORTABLE} " <<<"$monitors_text" | grep -q "disabled: true"
    return $?
  fi

  # Sur certaines versions/configs Hyprland, un moniteur "disable" ne reste pas
  # dans la liste JSON. "Absent" doit donc etre traite comme "desactive".
  printf '%s\n' "$monitors_json" | jq -e \
    --arg interne "$ECRAN_PORTABLE" '
      ([ .[] | select(.name == $interne and .disabled == false) ] | length) == 0
    ' >/dev/null 2>&1
}

forcer_desactivation_portable() {
  local i
  for i in $(seq 1 8); do
    hypr_monitor_set "$ECRAN_PORTABLE,disable" >/dev/null 2>&1 || true
    if capot_wait_until 1 0.07 portable_desactive; then
      return 0
    fi
  done
  return 1
}

largeur_ecran() {
  local mon="$1"
  local monitors_json
  if ! command -v jq >/dev/null 2>&1 || ! monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    printf '1920\n'
    return 0
  fi

  printf '%s\n' "$monitors_json" | hypr_monitor_width_from_json "$mon"
}

geometrie_ecran_active() {
  local mon="$1"
  local monitors_json
  if ! command -v jq >/dev/null 2>&1 || ! monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    return 1
  fi

  printf '%s\n' "$monitors_json" | hypr_monitor_geometry_from_json "$mon"
}

x_fin_ecran_actif() {
  local mon="$1"
  local x y w h
  read -r x y w h < <(geometrie_ecran_active "$mon" || true)

  if [[ "$x" =~ ^-?[0-9]+$ ]] && [[ "$w" =~ ^[0-9]+$ ]] && (( w > 0 )); then
    printf '%s\n' "$((x + w))"
    return 0
  fi
  return 1
}

x_ecran_actif() {
  local mon="$1"
  local x y w h
  read -r x y w h < <(geometrie_ecran_active "$mon" || true)

  if [[ "$x" =~ ^-?[0-9]+$ ]]; then
    printf '%s\n' "$x"
    return 0
  fi
  return 1
}

ecran_actif_a_partir_de_x() {
  local mon="$1"
  local min_x="$2"
  local pos_x

  [[ "$min_x" =~ ^-?[0-9]+$ ]] || return 1
  pos_x="$(x_ecran_actif "$mon" || true)"
  [[ "$pos_x" =~ ^-?[0-9]+$ ]] || return 1
  (( pos_x >= min_x ))
}

ecrans_se_chevauchent() {
  local mon_a="$1"
  local mon_b="$2"
  local ax ay aw ah bx by bw bh

  read -r ax ay aw ah < <(geometrie_ecran_active "$mon_a" || true)
  read -r bx by bw bh < <(geometrie_ecran_active "$mon_b" || true)

  if [[ ! "$ax" =~ ^-?[0-9]+$ || ! "$ay" =~ ^-?[0-9]+$ || ! "$aw" =~ ^[0-9]+$ || ! "$ah" =~ ^[0-9]+$ ]]; then
    return 1
  fi
  if [[ ! "$bx" =~ ^-?[0-9]+$ || ! "$by" =~ ^-?[0-9]+$ || ! "$bw" =~ ^[0-9]+$ || ! "$bh" =~ ^[0-9]+$ ]]; then
    return 1
  fi

  (( ax < bx + bw && ax + aw > bx && ay < by + bh && ay + ah > by ))
}

corriger_chevauchement_etendu() {
  local mon_externe="$1"
  local bord_droit pos_externe

  [[ -n "$mon_externe" ]] || return 0
  if ! ecrans_se_chevauchent "$ECRAN_PORTABLE" "$mon_externe"; then
    return 0
  fi

  bord_droit="$(x_fin_ecran_actif "$ECRAN_PORTABLE" || true)"
  if [[ ! "$bord_droit" =~ ^-?[0-9]+$ ]]; then
    bord_droit="$(largeur_ecran "$ECRAN_PORTABLE")"
  fi
  [[ "$bord_droit" =~ ^-?[0-9]+$ ]] || bord_droit=1920
  pos_externe="${bord_droit}x${POSITION_EXTERNE_OUVERT_Y}"

  journaliser "correction chevauchement: $ECRAN_PORTABLE vs $mon_externe -> $pos_externe"
  hypr_monitor_set "$mon_externe,highrr,${pos_externe},1" >/dev/null 2>&1 || true
  sleep 0.10
}

sauvegarder_workspaces_portable() {
  if ! command -v jq >/dev/null 2>&1; then
    : > "$FICHIER_WORKSPACES_PORTABLE"
    return 0
  fi

  hyprctl -j workspaces 2>/dev/null \
    | jq -r --arg mon "$ECRAN_PORTABLE" '
        .[]
        | select(.monitor == $mon and .id > 0)
        | .id
      ' \
    | sort -n \
    | uniq > "$FICHIER_WORKSPACES_PORTABLE"
}

restaurer_workspaces_portable() {
  local restored=0
  local ws

  if [[ -f "$FICHIER_WORKSPACES_PORTABLE" ]]; then
    while read -r ws; do
      [[ "$ws" =~ ^[0-9]+$ ]] || continue
      hypr_ws_move "$ws" "$ECRAN_PORTABLE" || true
      restored=1
    done < "$FICHIER_WORKSPACES_PORTABLE"
  fi

  if [[ "$restored" -eq 0 ]]; then
    hypr_ws_move 10 "$ECRAN_PORTABLE" || true
  fi
}

appliquer_workspaces_etendu_dedies() {
  local mon_externe="$1"
  local ws

  if [[ -z "$mon_externe" ]]; then
    return 0
  fi

  # Mode etendu : workspaces 1-5 sur l'ecran interne, 6-10 sur l'ecran externe
  for ws in 1 2 3 4 5; do
    hypr_ws_move "$ws" "$ECRAN_PORTABLE" || true
  done
  for ws in 6 7 8 9 10; do
    hypr_ws_move "$ws" "$mon_externe" || true
  done
}

deplacer_workspaces_portable_vers_externe() {
  local mon_externe="$1"
  if [[ -z "$mon_externe" ]]; then
    return 0
  fi

  if ! command -v jq >/dev/null 2>&1; then
    return 0
  fi

  {
    hyprctl -j workspaces 2>/dev/null \
      | jq -r --arg mon "$ECRAN_PORTABLE" '.[] | select(.monitor == $mon and .id > 0) | .id'
    hyprctl -j clients 2>/dev/null \
      | jq -r --arg mon "$ECRAN_PORTABLE" '.[] | select(.monitor == $mon and (.workspace.id // 0) > 0) | .workspace.id'
  } \
    | sort -n \
    | uniq \
    | while read -r ws; do
        [[ "$ws" =~ ^[0-9]+$ ]] || continue
        hypr_ws_move "$ws" "$mon_externe" || true
      done
}

deplacer_fenetres_portable_vers_externe() {
  local mon_externe="$1"
  if [[ -z "$mon_externe" ]]; then
    return 0
  fi

  if ! command -v jq >/dev/null 2>&1; then
    return 0
  fi

  hyprctl -j clients 2>/dev/null \
    | jq -r --arg mon "$ECRAN_PORTABLE" '
        .[]
        | select(.monitor == $mon and (.workspace.id // 0) > 0)
        | "\(.workspace.id)|\(.address)"
      ' \
    | while IFS='|' read -r ws addr; do
        [[ "$ws" =~ ^[0-9]+$ ]] || continue
        [[ -n "$addr" ]] || continue
        hypr_win_to_ws "$ws" "$addr" || true
      done
}

desactiver_externes_sauf() {
  local keep="$1"
  local mon

  while read -r mon; do
    [[ -n "$mon" ]] || continue
    if [[ "$mon" == "$keep" ]]; then
      continue
    fi
    hypr_monitor_set "$mon,disable" >/dev/null 2>&1 || true
  done < <(liste_ecrans_externes_tous)
}

appliquer_mode_externe_seul() {
  local mon_externe="$1"
  local pos_externe_sure_x pos_externe_sure i mode_ok=0
  if [[ -z "$mon_externe" ]]; then
    return 1
  fi

  pos_externe_sure_x="${POSITION_EXTERNE_SAFE_X:-1920}"
  [[ "$pos_externe_sure_x" =~ ^[0-9]+$ ]] || pos_externe_sure_x=1920
  pos_externe_sure="${pos_externe_sure_x}x${POSITION_EXTERNE_OUVERT_Y}"

  # 1) L'externe d'abord : allumé, sans miroir, loin du portable. Tant qu'il ne répond pas, le portable n'est JAMAIS éteint.
  if ! hypr_monitor_set "$mon_externe,highrr,${pos_externe_sure},1"; then
    journaliser "externe-seul abandonne: regle refusee pour $mon_externe, portable conserve"
    return 1
  fi
  hypr_dpms_on "$mon_externe" || true
  if ! capot_wait_until 2 0.05 ecran_present "$mon_externe"; then
    journaliser "externe-seul abandonne: $mon_externe ne repond pas, portable conserve"
    return 1
  fi

  # 2) Bureaux et fenêtres du portable vers l'externe (liste retenue seulement si le portable est encore allumé : un second
  #    clic sur « externe seul » écrasait avant la liste par une liste vide), puis le portable s'éteint.
  if ! portable_desactive; then
    sauvegarder_workspaces_portable
  fi
  deplacer_workspaces_portable_vers_externe "$mon_externe"
  deplacer_fenetres_portable_vers_externe "$mon_externe"
  desactiver_externes_sauf "$mon_externe"
  marquer_externe_seul
  forcer_desactivation_portable >/dev/null 2>&1 || true

  # 3) Portable éteint : l'externe prend l'origine.
  for i in $(seq 1 6); do
    if portable_desactive; then
      hypr_monitor_set "$mon_externe,highrr,0x0,1" >/dev/null 2>&1 || true
    else
      forcer_desactivation_portable >/dev/null 2>&1 || true
    fi
    hypr_dpms_on "$mon_externe" || true
    hypr_focus_mon "$mon_externe" || true
    centrer_curseur_sur_ecran "$mon_externe"
    if capot_wait_until 1 0.08 mode_externe_seul_actif "$mon_externe"; then
      mode_ok=1
      break
    fi
    journaliser "mode externe-seul non confirme, nouvel essai $i ($mon_externe)"
  done

  if [[ "$mode_ok" -eq 0 ]]; then
    journaliser "echec persistant mode externe-seul ($mon_externe)"
    return 1
  fi
  return 0
}

# Bureau affiché sur l'écran externe (celui qu'on perd en le débranchant) : lu tant que l'écran existe, sinon celui retenu par le
# script de branchement (CAPOT_RESTORE_WORKSPACE_ID).
bureau_affiche_externe() {
  local ws=""
  ws="$(hyprctl -j monitors 2>/dev/null | jq -r --arg p "$ECRAN_PORTABLE" '[.[] | select(.name != $p and (.name | startswith("HEADLESS") | not))][0].activeWorkspace.id // empty' 2>/dev/null || true)"
  workspace_id_valide "$ws" || ws="${CAPOT_RESTORE_WORKSPACE_ID:-}"
  workspace_id_valide "$ws" && printf '%s\n' "$ws"
  return 0
}

# Ce qui s'affichait sur l'écran externe revient sur le bureau actuel du portable : sinon, après le débranchement, ces fenêtres
# restaient sur un bureau (6, 7…) caché derrière celui du portable.
ramener_fenetres_externe_sur_portable() {
  local ws_ext="${1:-}" ws_cible="" addr
  workspace_id_valide "$ws_ext" || return 0
  ws_cible="$(hyprctl -j monitors 2>/dev/null | jq -r --arg p "$ECRAN_PORTABLE" '.[] | select(.name == $p) | .activeWorkspace.id // empty' 2>/dev/null || true)"
  if ! workspace_id_valide "$ws_cible"; then
    ws_cible="$(head -n1 "$FICHIER_WORKSPACES_PORTABLE" 2>/dev/null || true)"
    workspace_id_valide "$ws_cible" || ws_cible=1
  fi
  # 900+ : bureau vide de Super+D. Viser le bureau qu'il masque, sinon les fenêtres y restent introuvables.
  if (( ws_cible > 900 )); then
    local etat="${XDG_RUNTIME_DIR:-/tmp}/hypr_showdesktop/$ECRAN_PORTABLE"
    ws_cible="$(cat "$etat" 2>/dev/null || true)"
    workspace_id_valide "$ws_cible" || ws_cible=1
    rm -f "$etat"
  fi
  [[ "$ws_ext" != "$ws_cible" ]] || return 0
  while read -r addr; do
    [[ -n "$addr" ]] || continue
    hypr_win_to_ws "$ws_cible" "$addr" || true
  done < <(hyprctl -j clients 2>/dev/null | jq -r --argjson w "$ws_ext" '.[] | select(.workspace.id == $w and .mapped == true) | .address' 2>/dev/null)
  printf '%s\n' "$ws_cible" > "$FICHIER_WORKSPACE_ACTIF"
  hypr_ws_focus "$ws_cible" || true
  journaliser "fenetres de l'ecran externe (bureau $ws_ext) ramenees sur le bureau $ws_cible du portable"
}

appliquer_mode_interne_seul() {
  effacer_marqueur_externe_seul
  local mon ws_externe
  ws_externe="$(bureau_affiche_externe || true)"

  # Le portable est rallumé AVANT d'éteindre les externes. Avant, on éteignait tout puis on rallumait : pendant ce laps, plus
  # aucun écran et Hyprland basculait bureaux et fenêtres sur la sortie de secours FALLBACK.
  if portable_desactive; then
    prepositionner_externes_pour_ouverture
  fi
  hypr_monitor_set "$ECRAN_PORTABLE,preferred,${POSITION_PORTABLE_OUVERT},1" >/dev/null 2>&1 || true
  hypr_dpms_on "$ECRAN_PORTABLE" || true
  capot_wait_until 2 0.05 ecran_present "$ECRAN_PORTABLE" >/dev/null 2>&1 || true

  while read -r mon; do
    [[ -n "$mon" ]] || continue
    hypr_monitor_set "$mon,disable" >/dev/null 2>&1 || true
  done < <(liste_ecrans_externes_tous)

  restaurer_workspaces_portable
  hypr_focus_mon "$ECRAN_PORTABLE" || true
  ramener_fenetres_externe_sur_portable "$ws_externe"
  centrer_curseur_sur_ecran "$ECRAN_PORTABLE"

  capot_wait_until 2 0.1 mode_interne_seul_actif >/dev/null 2>&1
}

appliquer_mode_etendu() {
  effacer_marqueur_externe_seul
  local mon_externe="$1"
  local pos_externe bord_droit pos_externe_sure_x i
  if [[ -z "$mon_externe" ]]; then
    return 1
  fi

  pos_externe_sure_x="${POSITION_EXTERNE_SAFE_X:-1920}"
  [[ "$pos_externe_sure_x" =~ ^[0-9]+$ ]] || pos_externe_sure_x=1920

  # 1) L'externe d'abord, loin du portable, allumé et sans miroir : le portable peut ensuite se rallumer sans chevauchement.
  prepositionner_externes_pour_ouverture
  hypr_monitor_set "$mon_externe,highrr,${pos_externe_sure_x}x${POSITION_EXTERNE_OUVERT_Y},1" >/dev/null 2>&1 || true
  hypr_dpms_on "$mon_externe" || true
  capot_wait_until 3 0.05 ecran_actif_a_partir_de_x "$mon_externe" "$pos_externe_sure_x" || true

  # 2) Le portable à sa place.
  hypr_monitor_set "$ECRAN_PORTABLE,preferred,${POSITION_PORTABLE_OUVERT},1" >/dev/null 2>&1 || true
  hypr_dpms_on "$ECRAN_PORTABLE" || true
  capot_wait_until 2 0.05 ecran_present "$ECRAN_PORTABLE" || true

  # 3) L'externe collé au bord droit réel du portable.
  bord_droit="$(x_fin_ecran_actif "$ECRAN_PORTABLE" || true)"
  [[ "$bord_droit" =~ ^-?[0-9]+$ ]] || bord_droit="$(largeur_ecran "$ECRAN_PORTABLE")"
  [[ "$bord_droit" =~ ^-?[0-9]+$ ]] || bord_droit=1920
  pos_externe="${bord_droit}x${POSITION_EXTERNE_OUVERT_Y}"
  hypr_monitor_set "$mon_externe,highrr,${pos_externe},1" >/dev/null 2>&1 || true

  # 4) Vérification bornée (au lieu de réessayer à l'aveugle).
  for i in 1 2 3 4 5; do
    if capot_wait_until 1 0.08 mode_etendu_actif "$mon_externe"; then
      return 0
    fi
    journaliser "mode etendu non confirme, nouvel essai $i ($mon_externe)"
    hypr_monitor_set "$ECRAN_PORTABLE,preferred,${POSITION_PORTABLE_OUVERT},1" >/dev/null 2>&1 || true
    hypr_monitor_set "$mon_externe,highrr,${pos_externe},1" >/dev/null 2>&1 || true
    hypr_dpms_on "$ECRAN_PORTABLE" || true
    hypr_dpms_on "$mon_externe" || true
    corriger_chevauchement_etendu "$mon_externe"
  done

  journaliser "echec persistant mode etendu ($mon_externe)"
  return 1
}

reveiller_interne_robuste() {
  local i mon_externe pos_externe pos_externe_sure_x

  # Déjà allumé : rien à réveiller. (Avant, la boucle tournait quand même et démontait le miroir ou rallumait l'externe pour rien.)
  if ! portable_desactive; then
    return 0
  fi

  pos_externe_sure_x="${POSITION_EXTERNE_SAFE_X:-1920}"
  [[ "$pos_externe_sure_x" =~ ^[0-9]+$ ]] || pos_externe_sure_x=1920
  pos_externe="${pos_externe_sure_x}x${POSITION_EXTERNE_OUVERT_Y}"

  for i in $(seq 1 12); do
    prepositionner_externes_pour_ouverture
    mon_externe="$(ecran_externe_principal_actif || true)"
    if [[ -n "$mon_externe" ]]; then
      hypr_monitor_set "$mon_externe,highrr,${pos_externe},1" >/dev/null 2>&1 || true
      capot_wait_until 2 0.05 ecran_actif_a_partir_de_x "$mon_externe" "$pos_externe_sure_x" || true
    fi

    hypr_monitor_set "$ECRAN_PORTABLE,preferred,${POSITION_PORTABLE_OUVERT},1" >/dev/null 2>&1 || true
    hypr_dpms_on "$ECRAN_PORTABLE" || true
    hypr_focus_mon "$ECRAN_PORTABLE" || true
    hypr_ws_move 10 "$ECRAN_PORTABLE" || true
    centrer_curseur_sur_ecran "$ECRAN_PORTABLE"
    sleep 0.12

    if ! portable_desactive; then
      return 0
    fi
  done

  return 1
}

hard_lock_curseur_externe() {
  local mon_externe="$1"
  local duree="${2:-$GARDE_CURSEUR_SECONDES}"

  if [[ -z "$mon_externe" ]]; then
    return 0
  fi

  arreter_hard_lock_curseur

  (
    exec 9>&- 2>/dev/null || true
    local debut now deadline tick illimite=0

    [[ "$duree" =~ ^[0-9]+$ ]] || duree="$GARDE_CURSEUR_SECONDES"
    if (( duree <= 0 )); then
      illimite=1
    fi
    debut="$(date +%s)"
    deadline=$((debut + duree))
    tick=0
    centrer_curseur_sur_ecran "$mon_externe"

    while true; do
      if execution_perimee; then
        break
      fi

      if ! ecran_present "$mon_externe"; then
        mon_externe="$(ecran_externe_principal_actif || true)"
        if [[ -z "$mon_externe" ]]; then
          break
        fi
      fi

      # Si le capot est rouvert, on arrete immediatement le verrou curseur.
      if [[ "$(etat_capot)" != "closed" ]]; then
        break
      fi

      now="$(date +%s)"
      if (( illimite == 0 && now >= deadline )); then
        break
      fi

      # Hard lock non agressif: evite les commandes Hyprland en boucle quand
      # l'etat est deja bon.
      if (( tick % 4 == 0 )); then
        if ! portable_desactive; then
          hypr_monitor_set "$ECRAN_PORTABLE,disable" >/dev/null 2>&1 || true
          hypr_dpms_off "$ECRAN_PORTABLE" || true
          hypr_focus_mon "$mon_externe" || true
          centrer_curseur_sur_ecran "$mon_externe"
        fi
      fi

      if ! portable_desactive; then
        hypr_monitor_set "$ECRAN_PORTABLE,disable" >/dev/null 2>&1 || true
        hypr_dpms_off "$ECRAN_PORTABLE" || true
        hypr_focus_mon "$mon_externe" || true
        centrer_curseur_sur_ecran "$mon_externe"
      fi

      if ! curseur_sur_ecran "$mon_externe"; then
        hypr_focus_mon "$mon_externe" || true
        centrer_curseur_sur_ecran "$mon_externe"
      fi

      sleep 0.30
      tick=$((tick + 1))
    done

    rm -f "$FICHIER_GARDE_CURSEUR_PID"
  ) >/dev/null 2>&1 &

  printf '%s\n' "$!" > "$FICHIER_GARDE_CURSEUR_PID"
}

capot_est_ouvert_ou_inconnu() {
  case "$(etat_capot)" in
    open|inconnu) return 0 ;;
    *) return 1 ;;
  esac
}

attendre_capot_ouvert() {
  capot_wait_until "$LID_OPEN_WAIT_SECS" 0.20 capot_est_ouvert_ou_inconnu
}

sorties_actives_triees_csv() {
  local monitors_json
  if ! command -v jq >/dev/null 2>&1 || ! monitors_json="$(hypr_monitors_json 2>/dev/null)"; then
    sorties_actives_csv | tr ',' '\n' | sed '/^$/d' | sort -u | paste -sd',' -
    return 0
  fi

  printf '%s\n' "$monitors_json" | hypr_sorted_outputs_csv_from_json
}

rafraichir_wallpaper_statique() {
  local raison="${1:-capot}"
  # On reapplique le fond courant de l'ile via son propre wallpaper.sh.
  local wall_script="$HOME/.config/quickshell/dynamique-island/scripts/wallpaper.sh"
  local wall_state="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper"

  if [[ ! -x "$wall_script" ]]; then
    journaliser "wallpaper statique non resynchronise ($raison: script absent)"
    return 0
  fi

  (
    exec 9>&- 2>/dev/null || true
    _wall_lock_dir="${WALLPAPER_REFRESH_LOCK}.d"
    if ! mkdir "$_wall_lock_dir" 2>/dev/null; then
      exit 0
    fi
    trap 'rmdir "$_wall_lock_dir" >/dev/null 2>&1 || true' EXIT
    if command -v capot_dry_run_enabled >/dev/null 2>&1 && capot_dry_run_enabled; then
      journaliser "[DRY-RUN] wallpaper statique ($raison)"
      exit 0
    fi
    courant="$(cat "$wall_state" 2>/dev/null || true)"
    if [[ -n "$courant" && -f "$courant" ]]; then
      bash "$wall_script" set "$courant" >/dev/null 2>&1 || journaliser "echec wallpaper statique ($raison)"
    else
      bash "$wall_script" init >/dev/null 2>&1 || journaliser "echec wallpaper statique ($raison)"
    fi
  ) >/dev/null 2>&1 &

  journaliser "wallpaper statique resynchronise ($raison)"
}

rafraichir_fond() {
  local forcer_restore_statique="${CAPOT_FORCE_WALL_RESTORE:-0}"

  sleep 0.22

  # Réapplique le fond après les changements de capot/sorties.
  # On garde une transition neutre et un thème asynchrone pour éviter le flash.
  if [[ "$CAPOT_SILENT_MODE" == "1" || "$forcer_restore_statique" == "1" ]]; then
    rafraichir_wallpaper_statique "mode silencieux/hotplug"
  else
    rafraichir_wallpaper_statique "capot"
  fi
}

rafraichir_fond_differe() {
  local delai="${1:-1.0}"

  (
    exec 9>&- 2>/dev/null || true
    sleep "$delai"
    execution_perimee && exit 0
    CAPOT_FORCE_WALL_RESTORE=1 rafraichir_fond || true
  ) >/dev/null 2>&1 &
}

choisir_sink_pactl() {
  local mode="$1"
  local sinks
  local regex_ext='hdmi|displayport|dp-|monitor|msi|samsung|lg|dell'

  sinks="$(pactl list short sinks 2>/dev/null | awk '{print $2}')"
  [[ -n "$sinks" ]] || return 1

  if [[ "$mode" == "externe" ]]; then
    printf '%s\n' "$sinks" | grep -Eim1 "$regex_ext" || return 1
    return 0
  fi

  printf '%s\n' "$sinks" | grep -Eiv "$regex_ext" | head -n1 || return 1
}

choisir_sink_wpctl() {
  local mode="$1"
  local regex_ext='hdmi|displayport|dp-|monitor|msi|samsung|lg|dell'
  local lignes

  lignes="$(
    wpctl status 2>/dev/null \
      | sed -n '/Sinks:/,/Sources:/p' \
      | sed '1d;$d' \
      | awk '
          {
            id=""
            for (i = 1; i <= NF; i++) {
              if ($i ~ /^[0-9]+\.$/) {
                id=$i
                gsub(/\./, "", id)
                break
              }
            }
            if (id != "") {
              line=$0
              print id "|" tolower(line)
            }
          }
        '
  )"

  [[ -n "$lignes" ]] || return 1

  if [[ "$mode" == "externe" ]]; then
    printf '%s\n' "$lignes" | grep -Eim1 "$regex_ext" | cut -d'|' -f1 || return 1
    return 0
  fi

  printf '%s\n' "$lignes" | grep -Eiv "$regex_ext" | head -n1 | cut -d'|' -f1 || return 1
}

basculer_audio() {
  local mode="$1"
  local sink=""

  if [[ "$AUDIO_AUTO_SWITCH" != "1" ]]; then
    return 0
  fi

  if [[ -x "$AUDIO_SWITCH_SCRIPT" ]]; then
    if "$AUDIO_SWITCH_SCRIPT" auto >/dev/null 2>&1; then
      journaliser "audio -> auto HDMI/interne"
      return 0
    fi
    journaliser "audio auto HDMI/interne indisponible, fallback mode=$mode"
  fi

  if command -v pactl >/dev/null 2>&1; then
    sink="$(choisir_sink_pactl "$mode" || true)"
    if [[ -n "$sink" ]]; then
      pactl set-default-sink "$sink" >/dev/null 2>&1 || true
      journaliser "audio -> $mode via pactl ($sink)"
      return 0
    fi
  fi

  if command -v wpctl >/dev/null 2>&1; then
    sink="$(choisir_sink_wpctl "$mode" || true)"
    if [[ -n "$sink" ]]; then
      wpctl set-default "$sink" >/dev/null 2>&1 || true
      journaliser "audio -> $mode via wpctl ($sink)"
      return 0
    fi
  fi
}

verrouiller_session() {
  if [[ -x "$HOME/.config/Scripts/system/verrouillage/lock-start.sh" ]]; then
    "$HOME/.config/Scripts/system/verrouillage/lock-start.sh" >/dev/null 2>&1 9>&- || true
    return 0
  fi

  if command -v loginctl >/dev/null 2>&1; then
    loginctl lock-session >/dev/null 2>&1 || true
  fi
}

suspendre_apres_delai() {
  local delai="${1:-$SUSPEND_DELAY_SECS}"
  (
    exec 9>&- 2>/dev/null || true
    sleep "$delai"

    if execution_perimee; then
      exit 0
    fi

    if [[ "$(etat_capot)" != "closed" ]]; then
      exit 0
    fi

    # « Garder éveillé » (île, Super+Alt+T) ou une autre appli qui bloque la
    # veille (transfert, export…) : capot fermé = écran verrouillé seulement,
    # pas de veille. Avant, la veille était tentée quand même.
    local flags="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
    if [[ "$(jq -r '.keepAwake // false' "$flags" 2>/dev/null)" == "true" ]]; then
      exit 0
    fi
    if systemd-inhibit --list --no-legend 2>/dev/null \
        | awk '$1 != "NetworkManager" && /block/ && /sleep/ && !/handle-lid-switch|handle-power-key/' | grep -q .; then
      exit 0
    fi

    if command -v systemctl >/dev/null 2>&1; then
      systemctl suspend >/dev/null 2>&1 || true
    elif command -v loginctl >/dev/null 2>&1; then
      loginctl suspend >/dev/null 2>&1 || true
    fi
  ) >/dev/null 2>&1 &
}

message_etat() {
  local mode="$1"
  case "$mode" in
    externe-seul) printf 'Écran externe seul' ;;
    interne-seul) printf 'Écran du portable seul' ;;
    etendu)       printf 'Mode étendu' ;;
    *)            printf '%s' "$mode" ;;
  esac
}

valider_intervalle_decimal() {
  local v="$1"
  [[ "$v" =~ ^[0-9]+([.][0-9]+)?$ ]] || return 1
  awk -v n="$v" 'BEGIN{exit !(n > 0)}'
}

valeur_config_normalisee() {
  local cle="$1"
  local valeur_brute="$2"
  local v="$valeur_brute"

  case "$cle" in
    LID_CLOSE_MODE)
      case "$v" in
        externe-seul|interne-seul) ;;
        *) return 1 ;;
      esac
      printf '%s\n' "$v"
      ;;
    LID_OPEN_MODE)
      case "$v" in
        etendu|interne-seul) ;;
        *) return 1 ;;
      esac
      printf '%s\n' "$v"
      ;;
    AUDIO_AUTO_SWITCH|LOCK_SANS_EXTERNE|SUSPEND_SANS_EXTERNE|LID_OPEN_ULTRA_SIMPLE|CAPOT_SILENT)
      normaliser_bool "$v"
      ;;
    SUSPEND_DELAY_SECS|GARDE_CURSEUR_SECONDES|WATCHDOG_ESSAIS|ACTION_DEBOUNCE_SECS|LID_OPEN_WAIT_SECS)
      [[ "$v" =~ ^[0-9]+$ ]] || return 1
      printf '%s\n' "$v"
      ;;
    WATCHDOG_INTERVAL)
      valider_intervalle_decimal "$v" || return 1
      printf '%s\n' "$v"
      ;;
    *)
      return 1
      ;;
  esac
}

ligne_config_formatee() {
  local cle="$1"
  local valeur="$2"
  case "$cle" in
    LID_CLOSE_MODE|LID_OPEN_MODE)
      printf '%s="%s"\n' "$cle" "$valeur"
      ;;
    *)
      printf '%s=%s\n' "$cle" "$valeur"
      ;;
  esac
}

config_get() {
  local cle="${1:-}"
  charger_configuration

  if [[ -z "$cle" ]]; then
    cat <<EOF
LID_CLOSE_MODE=$MODE_FERMETURE
LID_OPEN_MODE=$MODE_OUVERTURE
AUDIO_AUTO_SWITCH=$AUDIO_AUTO_SWITCH
LOCK_SANS_EXTERNE=$LOCK_SANS_EXTERNE
SUSPEND_SANS_EXTERNE=$SUSPEND_SANS_EXTERNE
SUSPEND_DELAY_SECS=$SUSPEND_DELAY_SECS
GARDE_CURSEUR_SECONDES=$GARDE_CURSEUR_SECONDES
WATCHDOG_ESSAIS=$WATCHDOG_ESSAIS
WATCHDOG_INTERVAL=$WATCHDOG_INTERVAL
LID_OPEN_ULTRA_SIMPLE=$LID_OPEN_ULTRA_SIMPLE
ACTION_DEBOUNCE_SECS=$ACTION_DEBOUNCE_SECS
LID_OPEN_WAIT_SECS=$LID_OPEN_WAIT_SECS
CAPOT_SILENT=$CAPOT_SILENT_MODE
EOF
    return 0
  fi

  case "$cle" in
    LID_CLOSE_MODE) printf 'LID_CLOSE_MODE=%s\n' "$MODE_FERMETURE" ;;
    LID_OPEN_MODE) printf 'LID_OPEN_MODE=%s\n' "$MODE_OUVERTURE" ;;
    AUDIO_AUTO_SWITCH) printf 'AUDIO_AUTO_SWITCH=%s\n' "$AUDIO_AUTO_SWITCH" ;;
    LOCK_SANS_EXTERNE) printf 'LOCK_SANS_EXTERNE=%s\n' "$LOCK_SANS_EXTERNE" ;;
    SUSPEND_SANS_EXTERNE) printf 'SUSPEND_SANS_EXTERNE=%s\n' "$SUSPEND_SANS_EXTERNE" ;;
    SUSPEND_DELAY_SECS) printf 'SUSPEND_DELAY_SECS=%s\n' "$SUSPEND_DELAY_SECS" ;;
    GARDE_CURSEUR_SECONDES) printf 'GARDE_CURSEUR_SECONDES=%s\n' "$GARDE_CURSEUR_SECONDES" ;;
    WATCHDOG_ESSAIS) printf 'WATCHDOG_ESSAIS=%s\n' "$WATCHDOG_ESSAIS" ;;
    WATCHDOG_INTERVAL) printf 'WATCHDOG_INTERVAL=%s\n' "$WATCHDOG_INTERVAL" ;;
    LID_OPEN_ULTRA_SIMPLE) printf 'LID_OPEN_ULTRA_SIMPLE=%s\n' "$LID_OPEN_ULTRA_SIMPLE" ;;
    ACTION_DEBOUNCE_SECS) printf 'ACTION_DEBOUNCE_SECS=%s\n' "$ACTION_DEBOUNCE_SECS" ;;
    LID_OPEN_WAIT_SECS) printf 'LID_OPEN_WAIT_SECS=%s\n' "$LID_OPEN_WAIT_SECS" ;;
    CAPOT_SILENT) printf 'CAPOT_SILENT=%s\n' "$CAPOT_SILENT_MODE" ;;
    *)
      printf 'Cle inconnue: %s\n' "$cle" >&2
      return 1
      ;;
  esac
}

config_set() {
  local cle="$1"
  local valeur_brute="$2"
  local valeur=""
  local ligne=""

  valeur="$(valeur_config_normalisee "$cle" "$valeur_brute")" || {
    printf 'Valeur invalide pour %s: %s\n' "$cle" "$valeur_brute" >&2
    return 1
  }
  ligne="$(ligne_config_formatee "$cle" "$valeur")"

  mkdir -p "$(dirname "$CONFIG_CAPOT_FILE")"
  touch "$CONFIG_CAPOT_FILE"

  if grep -qE "^${cle}=" "$CONFIG_CAPOT_FILE"; then
    sed -i "s|^${cle}=.*|${ligne}|" "$CONFIG_CAPOT_FILE"
  else
    printf '%s\n' "$ligne" >> "$CONFIG_CAPOT_FILE"
  fi

  journaliser "config set $cle=$valeur"
  printf '%s\n' "$ligne"
}

gerer_commande_config() {
  local op="${2:-get}"
  local cle="${3:-}"
  local valeur="${4:-}"

  case "$op" in
    get)
      config_get "$cle"
      ;;
    set)
      if [[ -z "$cle" || -z "$valeur" ]]; then
        printf 'Usage: %s config set CLE VALEUR\n' "$0" >&2
        return 1
      fi
      config_set "$cle" "$valeur"
      ;;
    *)
      printf 'Usage: %s config {get [CLE]|set CLE VALEUR}\n' "$0" >&2
      return 1
      ;;
  esac
}

# Une itération du watchdog (sous le verrou principal) : l'état réel est comparé au mode visé et corrigé si besoin.
watchdog_corriger() {
  local action="$1" mode="$2" cible="$3" i="$4"

  case "$action:$mode" in
    fermer:externe-seul)
      if ! mode_externe_seul_actif "$cible"; then
        journaliser "watchdog correction fermer/externe-seul (essai $i)"
        appliquer_mode_externe_seul "$cible" || true
        hard_lock_curseur_externe "$cible" "$GARDE_CURSEUR_SECONDES"
        # Le repositionnement HDMI peut faire perdre la surface swww : refresh du fond après stabilisation.
        rafraichir_fond_differe 1.0
      fi
      ;;
    fermer:interne-seul|ouvrir:interne-seul)
      if ! mode_interne_seul_actif; then
        journaliser "watchdog correction $action/interne-seul (essai $i)"
        appliquer_mode_interne_seul || true
      fi
      ;;
    ouvrir:etendu)
      if [[ -n "$cible" ]] && ! mode_etendu_actif "$cible"; then
        journaliser "watchdog correction ouvrir/etendu (essai $i)"
        appliquer_mode_etendu "$cible" || true
        restaurer_workspaces_portable
        appliquer_workspaces_etendu_dedies "$cible"
      fi
      ;;
  esac
  return 0
}

# Fin du watchdog : si le mode visé n'est toujours pas en place, on le dit (une seule fois) et on garantit au moins un écran.
watchdog_bilan() {
  local action="$1" mode="$2" cible="$3" ok=0
  case "$mode" in
    externe-seul) mode_externe_seul_actif "$cible" && ok=1 ;;
    interne-seul) mode_interne_seul_actif && ok=1 ;;
    etendu)       mode_etendu_actif "$cible" && ok=1 ;;
    *)            ok=1 ;;
  esac
  garantir_un_ecran_actif || ok=0
  if (( ok == 0 )); then
    journaliser "ECHEC final: mode $mode non applique (action=$action cible=${cible:-aucune})"
    notifier "Écrans" "Impossible d'appliquer le mode « $(message_etat "$mode") ». Voir ~/.cache/hypr/gestion-capot-ecrans.log"
  fi
  return 0
}

lancer_watchdog_post_action() {
  local action="$1"
  local mode="$2"
  local cible="$3"

  (
    exec 9>&- 2>/dev/null || true
    sleep 0.45

    local i
    for i in $(seq 1 "$WATCHDOG_ESSAIS"); do
      # Une exécution plus récente a pris la main : on s'efface (elle a son propre watchdog).
      if execution_perimee; then
        break
      fi
      corriger_sous_verrou watchdog_corriger "$action" "$mode" "$cible" "$i"
      sleep "$WATCHDOG_INTERVAL"
    done
    corriger_sous_verrou watchdog_bilan "$action" "$mode" "$cible"
  ) >/dev/null 2>&1 &
}

rattraper_ouverture_corps() {
  local mon_externe
  hypr_monitor_set "$ECRAN_PORTABLE,preferred,${POSITION_PORTABLE_OUVERT},1" >/dev/null 2>&1 || true
  hypr_dpms_on "$ECRAN_PORTABLE" || true
  mon_externe="$(ecran_externe_principal_actif || true)"
  if [[ -n "$mon_externe" ]]; then
    corriger_chevauchement_etendu "$mon_externe"
  fi
  restaurer_workspaces_portable
  appliquer_workspaces_etendu_dedies "$mon_externe"
}

rattraper_ouverture_portable() {
  (
    exec 9>&- 2>/dev/null || true
    sleep 0.45
    execution_perimee && exit 0
    corriger_sous_verrou rattraper_ouverture_corps
  ) >/dev/null 2>&1 &
}

afficher_statut() {
  local cible_externe
  local sorties
  local curseur_pid=""

  cible_externe="$(ecran_externe_principal || true)"
  sorties="$(sorties_actives_csv 2>/dev/null || true)"

  if [[ -f "$FICHIER_GARDE_CURSEUR_PID" ]]; then
    curseur_pid="$(cat "$FICHIER_GARDE_CURSEUR_PID" 2>/dev/null || true)"
  fi

  printf 'Etat capot        : %s\n' "$(etat_capot)"
  printf 'Mode fermeture    : %s\n' "$MODE_FERMETURE"
  printf 'Mode ouverture    : %s\n' "$MODE_OUVERTURE"
  printf 'Ecran interne     : %s\n' "$ECRAN_PORTABLE"
  printf 'Externe principal : %s\n' "${cible_externe:-aucun}"
  printf 'Sorties actives   : %s\n' "${sorties:-aucune}"
  printf 'Hard lock curseur : %s\n' "${curseur_pid:-inactif}"
  printf 'Config            : %s\n' "$CONFIG_CAPOT_FILE"
  printf 'Log               : %s\n' "$LOG_FILE"
}

reinitialiser_etat() {
  arreter_hard_lock_curseur
  effacer_marqueur_externe_seul
  hypr_mode_voulu_effacer
  rm -f \
    "$FICHIER_GENERATION" \
    "$FICHIER_DERNIERE_ACTION" \
    "$FICHIER_WORKSPACES_PORTABLE" \
    "$FICHIER_WORKSPACE_ACTIF" \
    "$FICHIER_TRANSITION_EPOCH"

  if ! mode_silencieux; then
    notifier "Capot" "État réinitialisé"
  fi
  journaliser "etat reinitialise"
}

usage() {
  cat <<USAGE
Usage : $0 {fermer|ouvrir|toggle|forcer-fermer|forcer-ouvrir|statut|reset|config}
        $0 config get [CLE]
        $0 config set CLE VALEUR
USAGE
}

main() {
  local force=0
  local cible_externe=""
  local toggle_last_action=""
  local statut=0

  charger_configuration

  case "$ACTION" in
    config)
      gerer_commande_config "$@" || exit 1
      exit 0
      ;;
    statut|status)
      afficher_statut
      exit 0
      ;;
    reset)
      ACTION="reset"
      ;;
    forcer-fermer|force-close)
      ACTION="fermer"
      force=1
      ;;
    forcer-ouvrir|force-open)
      ACTION="ouvrir"
      force=1
      ;;
    toggle|basculer)
      ACTION="toggle"
      ;;
    fermer|close)
      ACTION="fermer"
      ;;
    ouvrir|open)
      ACTION="ouvrir"
      ;;
    *)
      usage >&2
      exit 1
      ;;
  esac

  if ! acquerir_verrou; then
    journaliser "verrou indisponible action=$ACTION wait=${CAPOT_LOCK_WAIT_SECS:-0}"
    exit 1
  fi

  if [[ "$ACTION" == "reset" ]]; then
    reinitialiser_etat
    exit 0
  fi

  if [[ "$ACTION" == "toggle" ]]; then
    toggle_last_action="$(derniere_action_capot)"
    case "$toggle_last_action" in
      fermer)
        ACTION="ouvrir"
        ;;
      ouvrir)
        ACTION="fermer"
        ;;
      *)
        cible_externe="$(ecran_externe_principal_actif || true)"
        if [[ -n "$cible_externe" ]] && mode_externe_seul_actif "$cible_externe"; then
          ACTION="ouvrir"
        else
          ACTION="fermer"
        fi
        ;;
    esac
    force=1
    journaliser "toggle -> $ACTION"
  fi

  journaliser "action=$ACTION force=$force etat_capot=$(etat_capot)"
  debug_journaliser "mode_fermeture=$MODE_FERMETURE mode_ouverture=$MODE_OUVERTURE ecran_portable=$ECRAN_PORTABLE ecran_externe_prefere=$ECRAN_EXTERNE_PREFERE open_wait=${LID_OPEN_WAIT_SECS}s"
  if command -v capot_dry_run_enabled >/dev/null 2>&1 && capot_dry_run_enabled; then
    journaliser "[DRY-RUN] action ignoree: $ACTION"
    afficher_statut
    exit 0
  fi

  case "$ACTION" in
    fermer)
      arreter_hard_lock_curseur
      if action_trop_rapprochee "fermer" "$force"; then
        exit 0
      fi
      declarer_execution
      sauvegarder_workspace_actif

      cible_externe="$(ecran_externe_principal_actif || true)"
      if [[ "$MODE_FERMETURE" == "externe-seul" && -z "$cible_externe" ]]; then
        cible_externe="$(trouver_ecran_externe 3)"
      fi

      if [[ "$MODE_FERMETURE" == "externe-seul" && -n "$cible_externe" ]]; then
        memoriser_mode_voulu "externe-seul" "$cible_externe"
        if ! mode_silencieux; then
          lancer_transition_capot "fermer"
        fi

        appliquer_mode_externe_seul "$cible_externe" || statut=1
        hard_lock_curseur_externe "$cible_externe" "$GARDE_CURSEUR_SECONDES"
        basculer_audio "externe"
        restaurer_workspace_actif
        restaurer_workspace_actif_differe

        rafraichir_fond
        if mode_silencieux; then
          rafraichir_fond_differe 0.9
          rafraichir_fond_differe 1.8
        fi
        lancer_watchdog_post_action "fermer" "externe-seul" "$cible_externe"

        if ! mode_silencieux; then
          notifier_apres_delai 0.5 "" "$(message_etat "externe-seul" "$cible_externe")"
        fi
      else
        memoriser_mode_voulu "interne-seul" "$cible_externe"
        appliquer_mode_interne_seul || statut=1
        basculer_audio "interne"
        restaurer_workspace_actif
        restaurer_workspace_actif_differe
        lancer_watchdog_post_action "fermer" "interne-seul" ""

        if [[ "$LOCK_SANS_EXTERNE" == "1" ]]; then
          verrouiller_session
        fi
        if [[ "$SUSPEND_SANS_EXTERNE" == "1" ]]; then
          suspendre_apres_delai "$SUSPEND_DELAY_SECS"
        fi

        if ! mode_silencieux; then
          notifier_apres_delai 0.2 "" "$(message_etat "interne-seul" "$ECRAN_PORTABLE")"
        fi
      fi
      ;;

    ouvrir)
      # Écran noirci par le verrou (lock-dpms-off-timer) : on le rallume tout de suite.
      "$HOME/.config/Scripts/system/verrouillage/lock-wake.sh" >/dev/null 2>&1 9>&- &
      arreter_hard_lock_curseur
      sauvegarder_workspace_actif

      if [[ "$force" != "1" ]]; then
        if ! attendre_capot_ouvert; then
          journaliser "ouvrir ignore (capot encore ferme apres ${LID_OPEN_WAIT_SECS}s)"
          journaliser "etat_capot final=$(etat_capot)"
          exit 0
        fi
      fi

      if action_trop_rapprochee "ouvrir" "$force"; then
        exit 0
      fi
      declarer_execution

      # Le portable d'abord : s'il était éteint (externe seul), l'écran revient sans attendre la recherche de l'externe.
      if [[ "$LID_OPEN_ULTRA_SIMPLE" == "1" ]]; then
        reveiller_interne_robuste || true
      fi

      # Écran externe : allumé, sinon branché mais éteint, sinon quelques secondes d'attente (jamais pour « portable seul »).
      if [[ "$MODE_OUVERTURE" == "interne-seul" ]]; then
        cible_externe="$(trouver_ecran_externe 0)"
      else
        cible_externe="$(trouver_ecran_externe 3)"
      fi

      # Lance la transition pour couvrir le flash visuel
      if ! mode_silencieux; then
        lancer_transition_capot "ouvrir"
      fi

      if [[ -n "$cible_externe" ]]; then
        case "$MODE_OUVERTURE" in
          etendu)
            memoriser_mode_voulu "etendu" "$cible_externe"
            appliquer_mode_etendu "$cible_externe" || statut=1
            if portable_desactive; then
              journaliser "fallback ouverture: ecran interne encore desactive, reactivation forcee"
              reveiller_interne_robuste || true
              appliquer_mode_etendu "$cible_externe" && statut=0 || statut=1
            fi
            restaurer_workspaces_portable
            appliquer_workspaces_etendu_dedies "$cible_externe"
            rattraper_ouverture_portable
            restaurer_workspace_actif
            restaurer_workspace_actif_differe
            lancer_watchdog_post_action "ouvrir" "etendu" "$cible_externe"
            if ! mode_silencieux; then
              notifier "" "$(message_etat "etendu" "$cible_externe")"
            fi
            ;;
          *)
            memoriser_mode_voulu "interne-seul" "$cible_externe"
            appliquer_mode_interne_seul || statut=1
            restaurer_workspace_actif
            restaurer_workspace_actif_differe
            lancer_watchdog_post_action "ouvrir" "interne-seul" ""
            if ! mode_silencieux; then
              notifier "" "$(message_etat "interne-seul" "$ECRAN_PORTABLE")"
            fi
            ;;
        esac
      else
        memoriser_mode_voulu "interne-seul" ""
        appliquer_mode_interne_seul || statut=1
        restaurer_workspace_actif
        restaurer_workspace_actif_differe
        lancer_watchdog_post_action "ouvrir" "interne-seul" ""
        if ! mode_silencieux; then
          notifier "" "$(message_etat "interne-seul" "$ECRAN_PORTABLE")"
        fi
      fi

      basculer_audio "auto"
      rafraichir_fond
      if mode_silencieux; then
        rafraichir_fond_differe 0.9
        rafraichir_fond_differe 1.8
      fi
      ;;
  esac

  garantir_un_ecran_actif || statut=1
  return "$statut"
}

main "$@"
