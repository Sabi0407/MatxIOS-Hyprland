#!/usr/bin/env sh
# OCR de l'image du presse-papier (ocr.py : tesseract fra+eng renforcé) : le texte lu remplace la
# sélection (donc nouvelle entrée cliphist) ; imprime le nombre de mots lus.
t=$(mktemp) || exit 1
i=$(mktemp --suffix=.png) || exit 1
trap 'rm -f "$t" "$i"' EXIT
wl-paste --type image 2>/dev/null > "$i"
"$HOME/.config/Scripts/system/ile/ocr.py" text "$i" 2>/dev/null > "$t"
w=$(wc -w < "$t")
[ "$w" -gt 0 ] && wl-copy < "$t"
echo "$w"
