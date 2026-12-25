#!/usr/bin/env bash
# Avatar de l'écran de verrouillage (disposition « classique ») : photo de profil carrée recadrée, découpée en cercle,
# écrite dans ~/.cache/hyprlock/avatar-widget/current-rounded.png (dossier au nom historique, lu par quickshell/lock/LockSurface.qml).
# Source : ~/.local/share/dynamique-island/avatar.jpg (Réglages › photo de profil). Régénérée seulement si la photo a changé.
#   lock-avatar.sh          régénère si nécessaire
#   lock-avatar.sh --force  régénère toujours
set -u
SRC="$HOME/.local/share/dynamique-island/avatar.jpg"
DIR="${XDG_CACHE_HOME:-$HOME/.cache}/hyprlock/avatar-widget"
OUT="$DIR/current-rounded.png"
SIG="$DIR/.signature"
SIZE=1024

[[ -f "$SRC" ]] || exit 0
sig="$SRC|$(stat -c %Y "$SRC" 2>/dev/null || echo 0)|$SIZE"
if [[ "${1:-}" != "--force" && -f "$OUT" && "$(cat "$SIG" 2>/dev/null)" == "$sig" ]]; then
    exit 0
fi
mkdir -p "$DIR"
tmp="$DIR/.current-rounded.tmp.png"
c=$(( SIZE / 2 ))
if magick "$SRC[0]" -auto-orient -resize "${SIZE}x${SIZE}^" -gravity center -extent "${SIZE}x${SIZE}" -alpha set \
    \( -size "${SIZE}x${SIZE}" xc:none -fill white -draw "circle $c,$c $c,0" \) -compose DstIn -composite "$tmp" 2>/dev/null; then
    mv -f "$tmp" "$OUT" && printf '%s' "$sig" > "$SIG"
else
    rm -f "$tmp"
    exit 1
fi
