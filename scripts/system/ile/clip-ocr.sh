#!/bin/bash
# clip-ocr.sh ID — extrait le texte d'une image de l'historique du presse-papier
# (cliphist) avec ocr.py (tesseract fra+eng renforcé), le copie et le notifie.
set -u
id="${1:?usage: clip-ocr.sh ID}"
tmp=$(mktemp --suffix=.png); trap 'rm -f "$tmp"' EXIT
printf '%s\t\n' "$id" | cliphist decode >"$tmp" 2>/dev/null
[ -s "$tmp" ] || { notify-send -a "Presse-papier" "Texte de l'image" "Image introuvable"; exit 1; }
txt=$("$HOME/.config/Scripts/system/ile/ocr.py" text "$tmp" 2>/dev/null); rc=$?
[ "$rc" -ne 2 ] || { notify-send -a "Presse-papier" "OCR indisponible" "Installe tesseract-data-fra et tesseract-data-eng"; exit 1; }
if [ -z "${txt//[[:space:]]/}" ]; then
    notify-send -a "Presse-papier" "Texte de l'image" "Aucun texte reconnu"
    exit 0
fi
printf '%s' "$txt" | wl-copy
n=$(printf '%s' "$txt" | wc -w)
notify-send -a "Presse-papier" "Texte copié ($n mots)" "$(printf '%s' "$txt" | head -c 160)"
