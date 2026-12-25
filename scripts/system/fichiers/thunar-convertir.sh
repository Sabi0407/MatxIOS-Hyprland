#!/usr/bin/env bash
# thunar-convertir.sh <mode> <fichiers…> — conversions depuis le clic droit de Thunar (résultat à côté de l'original,
# jamais d'écrasement : « nom-1.ext » si le nom est pris). Modes :
#   img-webp | img-jpg | img-png | img-1920    images (ImageMagick)
#   vid-h264 | vid-mp3                          vidéos (ffmpeg) : compresser en H.264 / extraire l'audio en MP3
mode="${1:-}"; shift || true
(( $# )) || exit 0
ok=0; fail=0

note() { notify-send -a "Fichiers" -i "${3:-system-file-manager}" "$1" "${2:-}" 2>/dev/null; }

# Chemin libre à côté de l'original : out_path <fichier> <extension> [suffixe]
out_path() {
    local f="$1" ext="$2" suf="${3:-}" dir base n=0 cand
    dir="$(dirname -- "$f")"; base="$(basename -- "${f%.*}")"
    cand="$dir/$base$suf.$ext"
    while [[ -e "$cand" ]]; do n=$((n + 1)); cand="$dir/$base$suf-$n.$ext"; done
    printf '%s' "$cand"
}

case "$mode" in
    vid-*) note "Conversion en cours…" "$# fichier(s) — une notification arrive à la fin." video-x-generic ;;
esac

for f in "$@"; do
    [[ -f "$f" ]] || continue
    out=""
    case "$mode" in
        img-webp) out="$(out_path "$f" webp)"; magick "$f" -auto-orient -quality 85 "$out" ;;
        img-jpg)  out="$(out_path "$f" jpg)";  magick "$f" -auto-orient -background white -alpha remove -alpha off -quality 90 "$out" ;;
        img-png)  out="$(out_path "$f" png)";  magick "$f" -auto-orient "$out" ;;
        img-1920) out="$(out_path "$f" "${f##*.}" -1920)"; magick "$f" -auto-orient -resize '1920x1920>' "$out" ;;
        vid-h264) out="$(out_path "$f" mp4 -compresse)"
                  ffmpeg -nostdin -loglevel error -i "$f" -c:v libx264 -crf 23 -preset medium -c:a aac -b:a 160k -movflags +faststart "$out" ;;
        vid-mp3)  out="$(out_path "$f" mp3)"
                  ffmpeg -nostdin -loglevel error -i "$f" -vn -c:a libmp3lame -b:a 192k "$out" ;;
        *) echo "mode inconnu : $mode" >&2; exit 2 ;;
    esac
    if [[ $? -eq 0 && -s "$out" ]]; then ok=$((ok + 1)); else fail=$((fail + 1)); [[ -n "$out" ]] && rm -f "$out"; fi
done

if (( fail == 0 )); then
    note "Conversion terminée" "$ok fichier(s)"
else
    note "Conversion : $fail échec(s)" "$ok réussi(s)" dialog-warning-symbolic
fi
