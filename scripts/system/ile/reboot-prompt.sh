#!/bin/bash
# reboot-prompt.sh [check] — nouveau noyau installé : notification de l'île « Redémarrer maintenant / Plus tard ».
#
# Le noyau en cours est périmé quand pacman a remplacé ses modules (/usr/lib/modules/<uname -r> n'existe plus) : plus aucun
# pilote ne peut se charger (webcam, clé USB, Bluetooth…) tant qu'on n'a pas redémarré.
#   check     (défaut) pose la question si un redémarrage est nécessaire et si on ne l'a pas déjà posée il y a moins de 4 h ;
#   now       lance directement le redémarrage (carte compte à rebours dans l'île, n'importe quelle touche annule).
# Appelé en fin de mise à jour (island-update.sh) et par le rappel du matin.
# REBOOT_PROMPT_DRY=1 : montre la notification mais ne redémarre rien (pour tester). REBOOT_PROMPT_FORCE=1 : ignore les conditions.
# Journal : $XDG_RUNTIME_DIR/reboot-prompt.log
set -u
SELF="$(readlink -f "$0")"
RUN="${XDG_RUNTIME_DIR:-/tmp}"
LOG="$RUN/reboot-prompt.log"
SNOOZE="$RUN/reboot-prompt.snooze"          # date de la dernière question (tmpfs : disparaît au redémarrage)
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
QS_IPC=(qs -p "$HOME/.config/quickshell/dynamique-island" ipc call dynamique-island)
REBOOT_CMD="$HOME/.config/Scripts/system/alimentation/clean-poweroff.sh reboot"
DRY="${REBOOT_PROMPT_DRY:-0}"
log() { echo "$(date +%T) $*" >> "$LOG"; }

noyau_perime() { [ ! -d "/usr/lib/modules/$(uname -r)" ]; }

redemarrer() {
  local d="$RUN/multi-tap" delay
  mkdir -p "$d"
  delay=$(jq -r '.powerOffDelay // 5' "$FLAGS" 2>/dev/null); [[ "$delay" =~ ^[0-9]+$ ]] || delay=5
  log "redémarrage demandé (dans ${delay}s, dry=$DRY)"
  if [ "$DRY" = 1 ]; then return 0; fi
  if (( delay > 0 )); then
    : > "$d/pending"
    timeout 3 "${QS_IPC[@]}" powerCountdown reboot "$delay" >/dev/null 2>&1 \
      || notify-send -a "Système" -i system-reboot "Redémarrage dans ${delay} s" "Appuyez sur Super+Échap pour annuler." 2>/dev/null
    sleep "$delay"
    [ -e "$d/pending" ] || { log "annulé"; return 0; }
    rm -f "$d/pending"
  fi
  eval "$REBOOT_CMD" >/dev/null 2>&1
}

case "${1:-check}" in
  now) redemarrer; exit 0 ;;
  check) ;;
  *) sed -n '2,10p' "$0"; exit 2 ;;
esac

if [ "${REBOOT_PROMPT_FORCE:-0}" != 1 ]; then
  noyau_perime || exit 0
  if [ -f "$SNOOZE" ] && [ $(( $(date +%s) - $(cat "$SNOOZE" 2>/dev/null || echo 0) )) -lt 14400 ]; then exit 0; fi
fi
date +%s > "$SNOOZE"
log "question posée (noyau en cours : $(uname -r))"

# Une seule question à la fois ; la réponse (clic) arrive sur la sortie de notify-send (-w). 10 min sans réponse = « plus tard ».
exec 9>"$RUN/reboot-prompt.lock"; flock -n 9 || exit 0
r="$(timeout 600 notify-send -a "Système" -i system-reboot -u normal -t 600000 -w \
      -A now="Redémarrer maintenant" -A later="Plus tard" \
      "Nouveau noyau installé" "Redémarrez pour activer les pilotes du nouveau noyau." 2>/dev/null)"
log "réponse : ${r:-aucune}"
case "$r" in
  now) redemarrer ;;
esac
exit 0
