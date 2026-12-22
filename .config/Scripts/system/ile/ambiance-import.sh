#!/usr/bin/env bash
# ambiance-import.sh — ajoute un son à la fenêtre « Ambiance » de l'île : convertit un fichier audio (mp3, wav, flac, m4a…) en ogg
# stéréo au même niveau que les autres (-24 dB moyen) dans ~/.local/share/dynamique-island/ambiance/. Le fichier d'origine n'est pas touché.
#   ambiance-import.sh FICHIER [NOM]    NOM = identifiant du son (sans espace ni accent) ; par défaut, tiré du nom du fichier
# Un NOM déjà pris remplace le son existant (ex. « feu » remplace le feu synthétique).
set -eu

SRC="${1:?usage : ambiance-import.sh FICHIER [NOM]}"
OUT="$HOME/.local/share/dynamique-island/ambiance"
NAME="${2:-}"
if [ -z "$NAME" ]; then
    NAME="$(basename "${SRC%.*}" | iconv -f utf-8 -t ascii//TRANSLIT 2>/dev/null | tr 'A-Z' 'a-z' | sed 's/[^a-z0-9]\+/-/g; s/^-//; s/-$//')"
    [ -n "$NAME" ] || NAME="son-$(date +%s)"
fi
mkdir -p "$OUT"

mean="$(ffmpeg -hide_banner -i "$SRC" -vn -af volumedetect -f null - 2>&1 | sed -n 's/.*mean_volume: \(-\?[0-9.]*\) dB.*/\1/p')"
[ -n "$mean" ] || { echo "fichier audio illisible : $SRC" >&2; exit 1; }
gain="$(python3 -c "print(round(-24 - ($mean), 2))")"
tmp="$OUT/.$NAME.$$.ogg"
ffmpeg -v error -y -i "$SRC" -vn -ac 2 -ar 48000 -af "volume=${gain}dB,alimiter=limit=0.9" -c:a libvorbis -q:a 4 "$tmp"
mv -f "$tmp" "$OUT/$NAME.ogg"
echo "ajouté : $NAME (gain ${gain} dB)"
