#!/bin/sh
# rec-thumbs.sh — vignettes des clips (une image par vidéo) dans le cache de l'île ; dossier d'enregistrement + sous-dossiers par mois.
recdir="$1"
[ -n "$recdir" ] || exit 0
[ -d "$recdir" ] || exit 0

cache="${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/rec-thumbs"
mkdir -p "$cache"

for f in "$cache"/*.jpg; do
    [ -e "$f" ] || continue
    base="$(basename "$f" .jpg)"
    [ -n "$(find "$recdir" -maxdepth 2 -type f -name "$base.mp4" -print -quit)" ] || rm -f "$f"
done

find "$recdir" -maxdepth 2 -type f -name '*.mp4' -printf '%T@\t%p\n' | sort -rn | head -n 40 | cut -f2- | while IFS= read -r src; do
    thumb="$cache/$(basename "$src" .mp4).jpg"
    if [ ! -s "$thumb" ] || [ "$src" -nt "$thumb" ]; then
        ffmpeg -y -ss 1 -i "$src" -frames:v 1 -vf scale=200:-1 -q:v 4 "$thumb.tmp.jpg" >/dev/null 2>&1
        [ -s "$thumb.tmp.jpg" ] || ffmpeg -y -ss 0 -i "$src" -frames:v 1 -vf scale=200:-1 -q:v 4 "$thumb.tmp.jpg" >/dev/null 2>&1
        if [ -s "$thumb.tmp.jpg" ]; then
            mv "$thumb.tmp.jpg" "$thumb"
        else
            rm -f "$thumb.tmp.jpg"
        fi
    fi
done
