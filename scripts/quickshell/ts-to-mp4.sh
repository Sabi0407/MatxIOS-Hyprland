#!/usr/bin/env bash
set -uo pipefail

# Convertit un ou plusieurs fichiers .ts en .mp4, deposes sur l'ile
# (drag&drop, meme mecanisme que l'envoi Jellyfin). Recree OUTDIR a chaque
# appel (mkdir -p est idempotent) : si le dossier a ete supprime entre deux
# conversions, il revient tout seul, pas besoin d'y penser.
#
# Essaie d'abord un simple remux (-c copy, quasi instantane, aucune perte
# de qualite) : un flux .ts contient deja le plus souvent du H.264/AAC
# directement compatible MP4. Si le conteneur refuse (codec non supporte en
# MP4, flux abime...), reencode en secours plutot que d'echouer sans rien
# produire.

OUTDIR="$HOME/Téléchargements/tsconvert"
mkdir -p "$OUTDIR"

notify() {
    command -v notify-send >/dev/null 2>&1 && notify-send -a "Conversion TS" "$@" || true
}

unique_out() {
    local dir="$1" name="$2" i=1
    local out="$dir/$name.mp4"
    while [[ -e "$out" ]]; do
        out="$dir/${name} (${i}).mp4"
        i=$((i + 1))
    done
    printf '%s' "$out"
}

for src in "$@"; do
    [[ -f "$src" ]] || continue
    base="$(basename -- "$src")"
    name="${base%.*}"
    out="$(unique_out "$OUTDIR" "$name")"

    notify "$base" "Conversion en cours..." -i video-x-generic

    if ffmpeg -y -i "$src" -c copy -movflags +faststart "$out" </dev/null >/dev/null 2>&1; then
        notify "Terminé" "$(basename -- "$out")" -i video-x-generic
        continue
    fi
    rm -f "$out"

    # Remux refuse : reencodage video/audio standard en secours.
    if ffmpeg -y -i "$src" -c:v libx264 -preset veryfast -crf 20 -c:a aac -b:a 192k "$out" </dev/null >/dev/null 2>&1; then
        notify "Terminé (réencodé)" "$(basename -- "$out")" -i video-x-generic
    else
        rm -f "$out"
        notify "Échec" "$base n'a pas pu être converti" -i dialog-error
    fi
done
