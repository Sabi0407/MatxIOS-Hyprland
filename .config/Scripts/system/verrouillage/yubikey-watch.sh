#!/bin/bash
# yubikey-watch.sh — au RETRAIT de la YubiKey (vendor 1050) : oublie les clés SSH chargées dans tous les agents (ssh-add -D).
# Le VERROUILLAGE de l'écran n'est plus fait ici : il appartient à yubikey-lock-watch.service (délai de grâce, cooldown),
# que l'interrupteur Réglages › Confidentialité › « Verrouiller l'écran » active ou coupe. Chaque interrupteur commande ainsi
# une seule chose. Service utilisateur : yubikey-watch.service. Écoute udev sans root.
set -u
LOG="${XDG_STATE_HOME:-$HOME/.local/state}/yubikey-watch.log"
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; }

present() {
    local d
    for d in /sys/bus/usb/devices/*; do
        [ "$(cat "$d/idVendor" 2>/dev/null)" = 1050 ] && return 0
    done
    return 1
}

on_removed() {
    log "YubiKey retirée"
    local s
    for s in /tmp/ssh-*/agent.* "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/gnupg/S.gpg-agent.ssh "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/*ssh*.sock "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/ssh-agent.socket; do
        [ -S "$s" ] && [ -O "$s" ] || continue
        SSH_AUTH_SOCK="$s" ssh-add -D >/dev/null 2>&1 && log "agent vidé : $s"
    done
}

was=0; present && was=1
log "démarrage (YubiKey $([ $was = 1 ] && echo branchée || echo absente))"
# Chaque évènement USB : on regarde simplement si la clé est encore là
# (plus fiable que d'analyser les propriétés de l'évènement).
udevadm monitor --udev --subsystem-match=usb/usb_device | while read -r line; do
    case "$line" in *remove*|*add*) ;; *) continue ;; esac
    sleep 0.3
    if present; then was=1
    elif [ $was = 1 ]; then was=0; on_removed
    fi
done
