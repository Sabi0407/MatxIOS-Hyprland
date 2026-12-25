#!/bin/bash
# yubikey-watch.sh — au RETRAIT de la YubiKey (vendor 1050) : oublie les clés SSH chargées dans tous les agents (ssh-add -D),
# referme le trousseau GNOME (toutes ses collections) et reverrouille les clés USB chiffrées ouvertes (démontage puis
# verrouillage, jamais forcé : une clé en cours d'écriture reste ouverte et un message le dit). « deverrouiller ouvrir » rouvre
# trousseau et SSH. YUBI_DRY=1 : affiche ce qui serait fait sans rien fermer (essais).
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

SECRETS=(--session --dest org.freedesktop.secrets)

lock_keyring() {
    local cols
    cols="$(gdbus call "${SECRETS[@]}" --object-path /org/freedesktop/secrets --method org.freedesktop.DBus.Properties.Get \
        org.freedesktop.Secret.Service Collections 2>/dev/null | grep -oE "'/[^']+'" | paste -sd, -)"
    [ -n "$cols" ] || { log "trousseau : rien à fermer (non joignable ou aucune collection)"; return 0; }
    if [ "${YUBI_DRY:-0}" = 1 ]; then log "[essai] trousseau : fermerait [$cols]"; return 0; fi
    gdbus call "${SECRETS[@]}" --object-path /org/freedesktop/secrets --method org.freedesktop.Secret.Service.Lock "[$cols]" >/dev/null 2>&1 \
        && log "trousseau refermé" || log "trousseau : fermeture refusée"
}

# Clés USB chiffrées (LUKS) ouvertes : une ligne « conteneur volume » par clé (chemin du conteneur, puis du volume déchiffré).
usb_ouvertes() {
    lsblk -J -p -o PATH,TYPE,FSTYPE,TRAN 2>/dev/null | jq -r '
        .blockdevices[] | select(.tran == "usb") | .. | objects
        | select(.fstype == "crypto_LUKS" and ((.children // []) | length) > 0)
        | "\(.path) \(.children[0].path)"'
}

lock_usb() {
    local cont vol out
    while read -r cont vol; do
        [ -n "$cont" ] || continue
        if [ "${YUBI_DRY:-0}" = 1 ]; then log "[essai] clé USB : démonterait $vol puis verrouillerait $cont"; continue; fi
        out="$(timeout 30 udisksctl unmount -b "$vol" --no-user-interaction 2>&1)"
        case "$out" in *"not mounted"*|*"pas monté"*|Unmounted*|"") ;; *)
            log "clé USB $cont laissée ouverte (démontage refusé : ${out:0:90})"
            notify-send -a "YubiKey" -i dialog-warning -t 6000 "Clé USB laissée ouverte" "Elle est en cours d'utilisation : ferme-la à la main." 2>/dev/null
            continue ;;
        esac
        out="$(timeout 30 udisksctl lock -b "$cont" --no-user-interaction 2>&1)" \
            && log "clé USB verrouillée : $cont" || log "clé USB $cont : verrouillage refusé (${out:0:90})"
    done < <(usb_ouvertes)
}

on_removed() {
    log "YubiKey retirée"
    local s
    for s in /tmp/ssh-*/agent.* "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/gnupg/S.gpg-agent.ssh "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/*ssh*.sock "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"/ssh-agent.socket; do
        [ -S "$s" ] && [ -O "$s" ] || continue
        SSH_AUTH_SOCK="$s" ssh-add -D >/dev/null 2>&1 && log "agent vidé : $s"
    done
    lock_keyring
    lock_usb &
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
