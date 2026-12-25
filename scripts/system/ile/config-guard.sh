#!/bin/sh
# config-guard.sh — appelé par launch.sh avant chaque démarrage de l'île. La garde des fichiers d'état (instantanés,
# restauration des JSON corrompus, purge de ~/.config/.avant) est dans config-guard.py : un seul processus Python,
# ~50 ms au lieu de ~1 s pour l'ancienne version en bash, qui retardait d'autant l'apparition de l'île (25/12/2026).
exec python3 "$(dirname "$(readlink -f "$0")")/config-guard.py" "$@"
