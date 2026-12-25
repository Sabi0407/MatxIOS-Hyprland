#!/bin/sh
# Ouvre « fichier:ligne[:colonne] » dans VSCodium (appelé par open-actions.conf au clic dans kitty).
ref=$1
case $ref in "~/"*) ref="$HOME/${ref#??}" ;; esac
[ -f "${ref%%:*}" ] || { notify-send -a kitty "Fichier introuvable" "${ref%%:*}"; exit 0; }
exec codium --goto "$ref"
