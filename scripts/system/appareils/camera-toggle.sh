#!/bin/bash
# camera-toggle.sh — coupe / rétablit la webcam au niveau du système (tuile
# « Caméra » de l'île). Le périphérique USB est désautorisé : /dev/video*
# disparaît, aucune application ne peut plus l'ouvrir, jusqu'au rétablissement
# (ou au prochain redémarrage, où il revient autorisé).
#
#   camera-toggle.sh status      → on | off | absent   (sans droits)
#   camera-toggle.sh on|off      → à lancer via pkexec (écrit dans /sys, charge / décharge le pilote)
#
# « on » = périphérique autorisé ET pilote uvcvideo chargé (c'est ce qui rend /dev/video* utilisable). Au démarrage le
# périphérique est autorisé mais le pilote est bloqué (/etc/modprobe.d/uvcvideo-off.conf + autostart) : la caméra est donc
# « off ». F10 charge / décharge le pilote : l'état suit cette action.
#
# Webcam repérée par sa classe USB vidéo (0e) ; repli sur l'ID connu de cette
# machine (ShineTech USB2.0 HD UVC WebCam, 3277:0036).
set -u

find_cam() {
    local d intf
    for d in /sys/bus/usb/devices/[0-9]*-[0-9]*; do
        [[ "$d" == *:* || ! -f "$d/idVendor" ]] && continue
        for intf in "$d":*; do
            [[ "$(cat "$intf/bInterfaceClass" 2>/dev/null)" == "0e" ]] && { echo "$d"; return 0; }
        done
        [[ "$(cat "$d/idVendor"):$(cat "$d/idProduct")" == "3277:0036" ]] && { echo "$d"; return 0; }
    done
    return 1
}

cam=$(find_cam) || { echo absent; exit 0; }

case "${1:-status}" in
    status) [[ "$(cat "$cam/authorized")" == 1 && -d /sys/module/uvcvideo ]] && echo on || echo off ;;
    on)     echo 1 >"$cam/authorized"; /usr/sbin/modprobe uvcvideo 2>/dev/null ;;
    off)    echo 0 >"$cam/authorized"; /usr/sbin/modprobe -r uvcvideo 2>/dev/null; true ;;
    *)      echo "usage: $0 status|on|off" >&2; exit 2 ;;
esac
