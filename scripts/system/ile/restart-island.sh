#!/bin/bash

# Redémarre l'île Quickshell en entier (pas de rechargement à chaud : il casse
# pkexec car l'île est l'agent polkit). Tue l'instance, attend qu'elle ait
# disparu, puis relance launch.sh détaché.

set -u

DIR="$HOME/.config/quickshell/dynamique-island"

pkill -f "quickshell --config $DIR" 2>/dev/null || true

for _ in $(seq 1 30); do
    pgrep -f "quickshell --config $DIR" >/dev/null 2>&1 || break
    sleep 0.1
done
pkill -9 -f "quickshell --config $DIR" 2>/dev/null || true

setsid -f "$DIR/launch.sh" >/dev/null 2>&1 </dev/null
