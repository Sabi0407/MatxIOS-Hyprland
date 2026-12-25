#!/usr/bin/env bash
# Arrête proprement (SIGTERM, jamais SIGKILL) l'appli de la zone de notification dont l'Id StatusNotifier est $1.
# Usage : tray-quit.sh <id>   (TRAY_DRY=1 : affiche le PID sans rien arrêter)
id="$1"
[ -n "$id" ] || exit 2
items=$(busctl --user get-property org.kde.StatusNotifierWatcher /StatusNotifierWatcher org.kde.StatusNotifierWatcher RegisteredStatusNotifierItems 2>/dev/null | grep -o '"[^"]*"' | tr -d '"')
for it in $items; do
    bus=${it%%/*}
    path=/${it#*/}
    got=$(busctl --user get-property "$bus" "$path" org.kde.StatusNotifierItem Id 2>/dev/null | sed -n 's/^s "\(.*\)"$/\1/p')
    [ "$got" = "$id" ] || continue
    pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s "$bus" 2>/dev/null | awk '{print $2}')
    [ -n "$pid" ] && [ "$pid" -gt 1 ] 2>/dev/null || continue
    if [ -n "$TRAY_DRY" ]; then echo "$id -> pid $pid ($(cat /proc/$pid/comm 2>/dev/null))"; exit 0; fi
    kill -TERM "$pid" 2>/dev/null || exit 1
    for _ in $(seq 1 40); do
        kill -0 "$pid" 2>/dev/null || exit 0
        sleep 0.25
    done
    notify-send -a "Applis en arrière-plan" "$id ne répond pas" "L'arrêt propre n'a pas abouti en 10 s." 2>/dev/null
    exit 1
done
exit 3
