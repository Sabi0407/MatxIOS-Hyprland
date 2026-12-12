#!/bin/bash
export PATH="$HOME/.local/bin:$PATH"   # enveloppes du mode cours (firefox, brave-origin)
# multi-tap.sh <id> — action d'un raccourci selon le nombre d'appuis rapides (1 à 5).
# Réglé dans Réglages › Raccourcis › Multi-appuis (flags multiTap = JSON {id: [a1, a2, a3]}, multiTapWindow en ms).
# Ids : superb (Super+B), superaltb (Super+Alt+B), superesc (Super+Échap, bouton power).
# Actions : firefox, firefox-private, brave, brave-tor, terminal, files, launcher, settings,
#           menu (Alimentation), lock, sleep, reboot, off, none.
# Extinction / redémarrage : compte à rebours dans l'île (powerOffDelay, 5 s par défaut), n'importe quelle touche annule.
# Journal : $XDG_RUNTIME_DIR/multi-tap/log
set -u
id="${1:-}"
[[ -n "$id" ]] || { echo "usage: $0 <id>" >&2; exit 2; }
D="${XDG_RUNTIME_DIR:-/tmp}/multi-tap"; mkdir -p "$D"
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
SYS="$HOME/.config/Scripts/system"
log() { echo "$(date +%T.%3N) $id $*" >> "$D/log"; tail -n 80 "$D/log" > "$D/log.tmp" && mv -f "$D/log.tmp" "$D/log"; }

# Commandes (surchargeables par variables d'environnement pour les tests)
declare -A CMD=(
  [firefox]="${MT_FIREFOX:-firefox}"
  [firefox-private]="${MT_FIREFOX_PRIVATE:-firefox --private-window}"
  [brave]="${MT_BRAVE:-brave-origin}"
  [brave-tor]="${MT_BRAVE_TOR:-brave-origin --tor}"
  [terminal]="${MT_TERMINAL:-kitty}"
  [files]="${MT_FILES:-thunar}"
  [launcher]="${MT_LAUNCHER:-qs -p $HOME/.config/quickshell/dynamique-island ipc call dynamique-island launcher \"\"}"
  [settings]="${MT_SETTINGS:-qs -p $HOME/.config/quickshell/dynamique-island ipc call dynamique-island settings}"
  [menu]="${POWER_MENU_CMD:-qs -p $HOME/.config/quickshell/dynamique-island ipc call dynamique-island power \"\"}"
  [lock]="${POWER_LOCK_CMD:-$SYS/verrouillage/lock-start.sh}"
  [sleep]="${POWER_SLEEP_CMD:-systemctl suspend}"
  [off]="${POWER_OFF_CMD:-$SYS/alimentation/clean-poweroff.sh poweroff}"
  [reboot]="${POWER_REBOOT_CMD:-$SYS/alimentation/clean-poweroff.sh reboot}"
)
default_for() {   # id n → action par défaut
    case "$1:$2" in
        superb:1) echo firefox ;;        superb:2) echo brave ;;
        superaltb:1) echo firefox-private ;; superaltb:2) echo brave-tor ;;
        superesc:1) echo menu ;;         superesc:2) echo lock ;;       superesc:3) echo sleep ;;
        superesc:4) echo reboot ;;       superesc:5) echo off ;;
        *) echo none ;;
    esac
}
action_for() {    # n → action configurée (ou défaut)
    local a
    a=$(jq -r --arg id "$id" --argjson n "$1" '((.multiTap // "{}") | fromjson | .[$id][($n - 1)]) // empty' "$FLAGS" 2>/dev/null)
    [[ -n "$a" ]] || a=$(default_for "$id" "$1")
    echo "$a"
}
WINDOW_MS=$(jq -r '.multiTapWindow // 450' "$FLAGS" 2>/dev/null); [[ "$WINDOW_MS" =~ ^[0-9]+$ ]] || WINDOW_MS=450
WINDOW=$(awk -v m="$WINDOW_MS" 'BEGIN{printf "%.3f", m/1000}')

QS_IPC=(qs -p "$HOME/.config/quickshell/dynamique-island" ipc call dynamique-island)
# Extinction / redémarrage en attente : un nouvel appui sur ce raccourci l'annule (dans l'île, n'importe quelle touche aussi).
if [[ -e "$D/pending" ]]; then
    rm -f "$D/pending" "$D/$id.count"
    "${QS_IPC[@]}" powerCountdownClose >/dev/null 2>&1 \
        || notify-send -a "Alimentation" -i system-shutdown-symbolic "Annulé" "" 2>/dev/null
    log "annulé"; exit 0
fi

run_action() {
    local a="$1" delay label
    case "$a" in
        none|"") log "→ rien"; return ;;
        off|reboot)
            delay=$(jq -r '.powerOffDelay // 5' "$FLAGS" 2>/dev/null); [[ "$delay" =~ ^[0-9]+$ ]] || delay=5
            if [[ "$a" == off ]]; then label="Extinction"; else label="Redémarrage"; fi
            log "→ $a dans ${delay}s"
            if (( delay > 0 )); then
                : > "$D/pending"
                # Carte au centre de l'île (compte à rebours, n'importe quelle touche annule) ; notification classique si l'île ne répond pas.
                timeout 3 "${QS_IPC[@]}" powerCountdown "$a" "$delay" >/dev/null 2>&1 \
                    || notify-send -a "Alimentation" -i system-shutdown-symbolic "$label dans ${delay} s" "Appuie encore sur le raccourci pour annuler." 2>/dev/null
                sleep "$delay"
                [[ -e "$D/pending" ]] || return 0
                rm -f "$D/pending"
            fi
            log "→ $a"; eval "${CMD[$a]}" >/dev/null 2>&1 ;;
        *) if [[ -n "${CMD[$a]:-}" ]]; then log "→ $a"; eval "${CMD[$a]}" >/dev/null 2>&1 & else log "action inconnue: $a"; fi ;;
    esac
}

# Plus grand nombre d'appuis qui a une action : au-delà on exécute tout de suite, sans attendre la fenêtre.
maxn=1
for k in 2 3 4 5; do [[ "$(action_for $k)" != none ]] && maxn=$k; done

n=$(( $(cat "$D/$id.count" 2>/dev/null || echo 0) + 1 ))
echo "$n" > "$D/$id.count"
tok="$$-$(date +%s%N)"; echo "$tok" > "$D/$id.token"
log "appui n=$n (max $maxn)"
if (( n >= maxn )); then
    rm -f "$D/$id.count" "$D/$id.token"
    (( n > 5 )) && n=5
    run_action "$(action_for $n)" >/dev/null 2>&1 &
    exit 0
fi
(
    sleep "$WINDOW"
    [[ "$(cat "$D/$id.token" 2>/dev/null)" == "$tok" ]] || exit 0
    c=$(cat "$D/$id.count" 2>/dev/null || echo 1); rm -f "$D/$id.count" "$D/$id.token"
    (( c > 5 )) && c=5
    run_action "$(action_for $c)"
) >/dev/null 2>&1 &
