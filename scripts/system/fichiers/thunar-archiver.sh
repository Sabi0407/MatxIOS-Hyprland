#!/usr/bin/env bash
# thunar-archiver.sh — clic droit Thunar → « Archiver… » : envoie la sélection
# à la fenêtre Archiver de l'île (Archiver.qml), un chemin par ligne.
(( $# )) || exit 0
exec qs -p "$HOME/.config/quickshell/dynamique-island" ipc call dynamique-island archiveAdd "$(printf '%s\n' "$@")"
