#!/usr/bin/env bash
set -euo pipefail

MODE="${1:-auto}"
ETAT_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/hypr"
LOG_FILE="$ETAT_DIR/audio-hdmi-auto-switch.log"
STATE_FILE="$ETAT_DIR/audio-hdmi-auto-switch.state"
RETRIES="${AUDIO_HDMI_SWITCH_RETRIES:-12}"
DELAY="${AUDIO_HDMI_SWITCH_DELAY:-0.35}"

mkdir -p "$ETAT_DIR"

journaliser() {
  printf '%s [%s] %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$$" "$*" >> "$LOG_FILE"
}

# Prise jack du PC (codec Realtek) : lue dans ALSA, donc fiable même quand le profil de la carte est HDMI (le port « casque » de PulseAudio
# reste alors « unknown » et la sortie analogique n'existe pas). « Headphone Jack » = quelque chose dans la prise ; « Headset Mic
# Phantom Jack » = casque AVEC micro (fiche à 4 contacts).
carte_jack() {
  local n ctl
  for n in 0 1 2 3; do
    # Variable intermédiaire : avec « set -o pipefail », grep -q qui s'arrête tôt faisait échouer le tube (SIGPIPE d'amixer).
    ctl="$(amixer -c "$n" controls 2>/dev/null || true)"
    if [[ "$ctl" == *"Headphone Jack"* ]]; then printf '%s\n' "$n"; return 0; fi
  done
  return 1
}
jack_actif() {
  local c
  c="$(carte_jack)" || return 1
  local val
  val="$(amixer -c "$c" cget "iface=CARD,name='$1'" 2>/dev/null || true)"
  [[ "$val" == *": values=on"* ]]
}
casque_branche() { jack_actif "Headphone Jack"; }
casque_micro()   { casque_branche && jack_actif "Headset Mic Phantom Jack"; }

notifier_sortie_active() {
  local cible="$1"
  local ancienne=""
  local message icon

  [[ "${AUDIO_HDMI_SWITCH_NOTIFY:-1}" == "1" ]] || return 0
  command -v notify-send >/dev/null 2>&1 || return 0

  if [[ -f "$STATE_FILE" ]]; then
    ancienne="$(cat "$STATE_FILE" 2>/dev/null || true)"
  fi
  [[ "$ancienne" != "$cible" ]] || return 0

  case "$cible" in
    casque-micro)
      message="Casque branché sur le PC · micro du casque branché"
      icon="audio-headset"
      ;;
    casque)
      message="Casque branché sur le PC · pas de micro sur le casque, voix captée par le micro du PC"
      icon="audio-headphones"
      ;;
    external)
      message="Son sur l'écran externe (casque de l'écran) · micro du PC"
      icon="video-display"
      ;;
    internal)
      message="Haut-parleurs du PC · micro du PC"
      icon="audio-speakers"
      ;;
    *)
      return 0
      ;;
  esac

  notify-send -a "Audio" -u low -i "$icon" "Audio" "$message" -t 3000 >/dev/null 2>&1 || true
}

memoriser_sortie_active() {
  printf '%s\n' "$1" > "$STATE_FILE"
}

normaliser_mode() {
  case "${1:-auto}" in
    auto|external|externe|hdmi)
      printf 'auto\n'
      ;;
    internal|interne|analog|speaker|speakers)
      printf 'internal\n'
      ;;
    *)
      printf 'auto\n'
      ;;
  esac
}

profil_disponible() {
  local cible="$1"
  local pattern
  local -a patterns

  case "$cible" in
    external)
      patterns=(
        '^output:hdmi-stereo[^:]*[+]input:analog-stereo:'
        '^output:hdmi-stereo[^:]*:'
        '^output:.*hdmi.*[+]input:analog-stereo:'
        '^output:.*hdmi.*:'
      )
      ;;
    internal)
      patterns=(
        '^output:analog-stereo[+]input:analog-stereo:'
        '^output:analog-stereo:'
      )
      ;;
    *)
      return 1
      ;;
  esac

  for pattern in "${patterns[@]}"; do
    pactl list cards 2>/dev/null | awk -v pattern="$pattern" '
      /^[[:space:]]*Name:/ {
        card=$2
      }
      /^[[:space:]]*Profiles:/ {
        in_profiles=1
        next
      }
      /^[[:space:]]*Active Profile:/ {
        in_profiles=0
      }
      in_profiles {
        line=$0
        sub(/^[[:space:]]+/, "", line)
        lower=tolower(line)
        if (lower ~ pattern && lower ~ /available: yes/) {
          profile=line
          sub(/: .*/, "", profile)
          print card "|" profile
          exit
        }
      }
    ' | head -n1
  done | sed '/^$/d' | head -n1
}

hdmi_audio_disponible() {
  [[ -n "$(profil_disponible external || true)" ]]
}

choisir_sink() {
  local cible="$1"
  local regex_ext='hdmi|displayport|iec958'
  local sinks

  sinks="$(pactl list short sinks 2>/dev/null | awk '{print $2}')"
  [[ -n "$sinks" ]] || return 1

  if [[ "$cible" == "external" ]]; then
    printf '%s\n' "$sinks" | grep -Eim1 "$regex_ext" || return 1
    return 0
  fi

  printf '%s\n' "$sinks" | grep -Eiv "$regex_ext" | head -n1 || return 1
}

choisir_port() {
  local cible="$1"

  case "$cible" in
    external)
      pactl list cards 2>/dev/null | awk '
        /^[[:space:]]+hdmi-output-[0-9]+:/ {
          line=$0
          if (line !~ /not available/ && line ~ /available/) {
            port=$1
            sub(/:$/, "", port)
            print port
            exit
          }
        }
      '
      ;;
    internal)
      if casque_branche; then printf 'analog-output-headphones\n'; else printf 'analog-output-speaker\n'; fi
      ;;
  esac
}

# Micro : celui du casque quand il est branché AVEC micro, sinon le micro intégré du PC. L'écran externe n'a pas de micro.
choisir_micro() {
  local src want i
  want="analog-input-internal-mic"
  casque_micro && want="analog-input-headset-mic"
  for ((i = 1; i <= RETRIES; i++)); do
    src="$(pactl list short sources 2>/dev/null | awk '$2 ~ /^alsa_input\./ && $2 !~ /monitor/ {print $2; exit}')"
    if [[ -n "$src" ]]; then
      pactl set-source-port "$src" "$want" >/dev/null 2>&1 || true
      journaliser "micro -> $want ($src)"
      return 0
    fi
    sleep "$DELAY"
  done
  return 1
}

deplacer_flux() {
  local sink="$1"
  local input

  while read -r input _; do
    [[ -n "${input:-}" ]] || continue
    pactl move-sink-input "$input" "$sink" >/dev/null 2>&1 || true
  done < <(pactl list short sink-inputs 2>/dev/null || true)
}

appliquer_cible() {
  local cible="$1"
  local selection card profile sink="" port="" etiquette
  local i

  selection="$(profil_disponible "$cible" || true)"
  [[ -n "$selection" ]] || return 1

  card="${selection%%|*}"
  profile="${selection#*|}"
  [[ -n "$card" && -n "$profile" && "$card" != "$profile" ]] || return 1

  pactl set-card-profile "$card" "$profile" >/dev/null 2>&1 || return 1

  for ((i = 1; i <= RETRIES; i++)); do
    sink="$(choisir_sink "$cible" || true)"
    if [[ -n "$sink" ]]; then
      port="$(choisir_port "$cible" | head -n1 || true)"
      if [[ -n "$port" ]]; then
        pactl set-sink-port "$sink" "$port" >/dev/null 2>&1 || true
      fi
      pactl set-default-sink "$sink" >/dev/null 2>&1 || return 1
      deplacer_flux "$sink"
      choisir_micro || true
      etiquette="$cible"
      if [[ "$cible" == internal ]] && casque_branche; then
        if casque_micro; then etiquette="casque-micro"; else etiquette="casque"; fi
      fi
      notifier_sortie_active "$etiquette"
      memoriser_sortie_active "$etiquette"
      journaliser "audio -> $etiquette card=$card profile=$profile sink=$sink"
      return 0
    fi
    sleep "$DELAY"
  done

  return 1
}

MODE="$(normaliser_mode "$MODE")"

if [[ "$MODE" == "auto" ]]; then
  # Casque dans la prise du PC : il passe avant l'écran (le HDMI et le jack ne peuvent pas jouer en même temps sur cette carte).
  if casque_branche; then
    appliquer_cible internal && exit 0
    journaliser "echec sortie casque, tentative HDMI"
  fi
  if hdmi_audio_disponible; then
    appliquer_cible external && exit 0
    journaliser "echec sortie HDMI, tentative interne"
  fi
  appliquer_cible internal && exit 0
  journaliser "echec sortie interne"
  exit 1
fi

appliquer_cible internal && exit 0
journaliser "echec sortie interne"
exit 1
