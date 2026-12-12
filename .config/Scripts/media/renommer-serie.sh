#!/bin/sh
# Ouvre la fenêtre « Renommer une série » de l'île avec les dossiers donnés (glissés sur le lanceur, ou Thunar → Renommer la série).
exec qs -p "$HOME/.config/quickshell/dynamique-island" ipc call dynamique-island renameSeries "$(printf '%s\n' "$@")"
