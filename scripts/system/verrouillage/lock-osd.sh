#!/bin/bash
# Signale l'état Verr Maj / Verr Num / Fn Lock à l'île Quickshell (OSD), sur
# déclenchement d'un bind Hyprland non-consuming (Caps_Lock / Num_Lock /
# XF86Fn_Esc — la touche continue de faire son travail normalement).
# Hyprland n'émet aucun évènement socket2 pour ces LED, d'où ce report manuel.
# Usage : lock-osd.sh capslock|numlock|fnlock
#
# Caps/Num : le bind part parfois AVANT que l'état ne soit mis à jour (d'où la
# désactivation qui n'affichait rien : on relisait l'ancien état, identique au
# précédent). On garde donc le dernier état signalé et on relit jusqu'à ce
# qu'il change (0,5 s max) ; sans changement au bout du délai on envoie quand
# même l'état courant. Fn Lock n'a pas d'état lisible : on bascule le dernier
# état mémorisé (valeur initiale d'après le paramètre fnlock_default du noyau).

ISLAND_PATH="$HOME/.config/quickshell/dynamique-island"
STATE_DIR="${XDG_RUNTIME_DIR:-/tmp}"

kind="$1"
case "$kind" in capslock|numlock|fnlock) ;; *) exit 1 ;; esac
last_file="$STATE_DIR/lock-osd-$kind"

if [[ "$kind" == "fnlock" ]]; then
    prev="$(cat "$last_file" 2>/dev/null)"
    if [[ -z "$prev" ]]; then
        [[ "$(cat /sys/module/asus_wmi/parameters/fnlock_default 2>/dev/null)" == "Y" ]] && prev=1 || prev=0
    fi
    on=$(( 1 - prev ))
else
    field="capsLock"
    [[ "$kind" == "numlock" ]] && field="numLock"
    prev="$(cat "$last_file" 2>/dev/null)"
    on=""
    for _ in $(seq 1 20); do
        sleep 0.025
        state="$(hyprctl devices -j 2>/dev/null | jq -r --arg f "$field" '.keyboards[] | select(.main==true) | .[$f]')"
        [[ "$state" == "true" ]] && on=1 || on=0
        [[ -z "$prev" || "$on" != "$prev" ]] && break
    done
fi

echo "$on" >"$last_file"
command -v qs >/dev/null 2>&1 || exit 0
qs -p "$ISLAND_PATH" ipc call dynamique-island "$kind" "" "$on" >/dev/null 2>&1 &
