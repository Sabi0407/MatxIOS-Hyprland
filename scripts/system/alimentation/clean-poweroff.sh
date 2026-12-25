#!/bin/bash
# clean-poweroff.sh poweroff|reboot — extinction / redémarrage propre :
#   1. ferme gentiment TOUTES les fenêtres (les applis enregistrent), jusqu'à 8 s d'attente ;
#   2. arrête les services qui plantent quand Hyprland disparaît (hyprsunset, portails) ;
#   3. lance l'extinction (ou le redémarrage), même si une fenêtre refuse de se fermer (systemd la terminera).
# CLEAN_POWEROFF_DRY=1 : affiche ce qui serait fait sans rien fermer ni éteindre (pour tester).
# Journal : ~/.cache/hypr/clean-poweroff.log
set -u
action="${1:-poweroff}"
[[ "$action" == "reboot" ]] || action=poweroff
DRY="${CLEAN_POWEROFF_DRY:-0}"
LOG="${XDG_CACHE_HOME:-$HOME/.cache}/hypr/clean-poweroff.log"
mkdir -p "$(dirname "$LOG")" 2>/dev/null
log() { echo "$(date +%T) $*" >> "$LOG"; tail -n 60 "$LOG" > "$LOG.tmp" 2>/dev/null && mv -f "$LOG.tmp" "$LOG"; [[ "$DRY" == 1 ]] && echo "$*"; }

clients() { hyprctl clients -j 2>/dev/null | jq -r '.[].address' 2>/dev/null; }
count()   { hyprctl clients -j 2>/dev/null | jq 'length' 2>/dev/null || echo 0; }

log "début : $action (dry=$DRY)"
if command -v hyprctl >/dev/null && command -v jq >/dev/null; then
    n0=$(count); log "fenêtres ouvertes : $n0"
    for a in $(clients); do
        if [[ "$DRY" == 1 ]]; then
            log "fermerait $a ($(hyprctl clients -j | jq -r --arg a "$a" '.[] | select(.address==$a) | .class'))"
        else
            # Un seul appel (24/12/2026) : l'ancien secours `|| hyprctl dispatch closewindow …` n'était jamais atteint
            # (hyprctl eval répond toujours code 0) et cette syntaxe ne marche plus en config Lua.
            hyprctl dispatch "hl.dsp.window.close({ window = 'address:$a' })" >/dev/null 2>&1
        fi
    done
    if [[ "$DRY" != 1 ]]; then
        for _ in $(seq 1 32); do                       # 32 × 0,25 s = 8 s
            [[ "$(count)" == "0" ]] && break
            sleep 0.25
        done
        left=$(count); log "fenêtres restantes après attente : $left"
    fi
fi
if [[ "$DRY" == 1 ]]; then
    log "arrêterait hyprsunset + portails puis : systemctl --no-wall $action"
    exit 0
fi
systemctl --user stop hyprsunset.service xdg-desktop-portal-gtk.service xdg-desktop-portal.service 2>/dev/null
log "→ systemctl $action"
exec systemctl --no-wall "$action"
