#!/usr/bin/env bash
# idle-suspend.sh — mise en veille sur inactivité, lancée par hypridle.
#
#   idle-suspend.sh battery   (15 min) : veille seulement si le PC est sur batterie
#   idle-suspend.sh ac        (30 min) : veille dans tous les cas
#   idle-suspend.sh cancel    (reprise d'activité) : annule une veille en attente
#
# Un transfert en cours n'est jamais coupé : on attend qu'il se termine, puis
# le PC se met en veille aussitôt (sauf si l'utilisateur est revenu entre-temps :
# hypridle appelle alors « cancel »). Transferts reconnus :
#   - rsync (Jellysync, sauvegarde USB, copies de disques…) ;
#   - téléchargements du navigateur (.part / .crdownload, fusions vidéo .part.mp4 modifiés il y a < 60 s) ;
#   - verrous de veille posés par une application (systemd-inhibit sleep, mode block).
# « Empêcher la veille » de l'île (verrou Dynamic-Island) annule la veille,
# comme l'interrupteur « Veille automatique » de la page Alimentation.
# qBittorrent n'est pas compté : un torrent sans source bloquerait la veille pour toujours.

set -u
PIDFILE="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/idle-suspend.pid"
DL_DIR="${XDG_DOWNLOAD_DIR:-$HOME/Téléchargements}"
LOG_TAG="idle-suspend"
# Interrupteur « Veille automatique » de l'île (page Alimentation) : coupé si présent.
DISABLED_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/idle-suspend.disabled"

log() { logger -t "$LOG_TAG" "$*" 2>/dev/null || true; }

on_ac() {
    local a
    for a in /sys/class/power_supply/*; do
        [[ -r "$a/type" && "$(cat "$a/type")" == "Mains" && -r "$a/online" ]] || continue
        [[ "$(cat "$a/online")" == "1" ]] && return 0
    done
    return 1
}

keep_awake() {
    systemd-inhibit --list --no-pager --no-legend 2>/dev/null | grep -q "Dynamic-Island"
}

# Verrous de veille « block » posés par une application (hors système et hors
# gestion du bouton power / du capot, qui ne bloquent pas la veille elle-même).
app_sleep_lock() {
    systemd-inhibit --list --no-pager --no-legend 2>/dev/null \
        | awk '$NF=="block"' | grep -E "(^|[[:space:]:])sleep([[:space:]:]|$)" \
        | grep -v "Dynamic-Island" | grep -q .
}

transfer_running() {
    pgrep -x rsync >/dev/null && return 0
    find "$DL_DIR" -maxdepth 2 \( -name '*.part' -o -name '*.part.*' -o -name '*.crdownload' \) -mmin -1 2>/dev/null | grep -q . && return 0
    # Export Telegram en cours : des fichiers y sont écrits en continu
    # (pas de .part), on attend qu'il n'y ait plus d'écriture depuis 2 min.
    find "$DL_DIR/Telegram Desktop" -maxdepth 4 -type f -mmin -2 2>/dev/null | grep -q . && return 0
    # Telegram peut aussi marquer de longues pauses (limites anti-abus) : tant
    # que Telegram tourne et que le dernier export n'a pas écrit son fichier
    # final (messages.html / result.json), une pause de moins de 10 min compte
    # encore comme un export en cours.
    local last
    last="$(ls -td "$DL_DIR/Telegram Desktop"/*/ 2>/dev/null | head -1)"
    if [ -n "$last" ] && pgrep -x Telegram >/dev/null 2>&1 \
        && [ ! -e "$last/messages.html" ] && [ ! -e "$last/result.json" ] \
        && find "$last" -type f -mmin -10 2>/dev/null | grep -q .; then
        return 0
    fi
    app_sleep_lock && return 0
    return 1
}

cancel() {
    if [[ -r "$PIDFILE" ]]; then
        local p
        p="$(cat "$PIDFILE")"
        [[ "$p" =~ ^[0-9]+$ ]] && kill "$p" 2>/dev/null && log "veille annulée (activité reprise)"
        rm -f "$PIDFILE"
    fi
}

suspend_when_idle() {
    if [[ -e "$DISABLED_FILE" ]]; then
        log "veille automatique coupée (interrupteur Alimentation de l'île)"
        return 0
    fi
    if keep_awake; then
        log "« Empêcher la veille » actif : pas de veille"
        return 0
    fi
    if transfer_running; then
        log "transfert en cours : veille différée jusqu'à la fin"
        notify-send -a "Veille" -i media-playback-pause-symbolic \
            "Veille en attente" "Un transfert est en cours : le PC se mettra en veille dès qu'il sera fini." 2>/dev/null || true
        while transfer_running; do
            sleep 30
            keep_awake && { log "« Empêcher la veille » activé entre-temps"; return 0; }
        done
        log "transfert terminé"
    fi
    rm -f "$PIDFILE"
    log "mise en veille"
    systemctl suspend
}

case "${1:-}" in
    cancel)
        cancel
        ;;
    battery)
        on_ac && exit 0
        cancel
        suspend_when_idle & echo $! > "$PIDFILE"
        ;;
    ac)
        cancel
        suspend_when_idle & echo $! > "$PIDFILE"
        ;;
    *)
        echo "usage: $0 battery|ac|cancel" >&2
        exit 2
        ;;
esac
