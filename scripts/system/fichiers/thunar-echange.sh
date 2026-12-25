#!/usr/bin/env bash
# thunar-echange.sh <fichiers ou dossiers…> — copie la sélection dans ~/Échange (dossier synchronisé par Syncthing).
# N'écrase jamais (« nom (2).ext »), remplace les caractères refusés par Android et copie sous un nom temporaire que
# Syncthing ignore, pour ne pas synchroniser un fichier à moitié écrit.
dest="$HOME/Échange"
mkdir -p "$dest"
ok=0
rate=()
for f in "$@"; do
    [[ -e "$f" ]] || continue
    case "$(readlink -f -- "$f")/" in "$(readlink -f -- "$dest")"/*) continue ;; esac
    base="${f%/}"; base="${base##*/}"
    base="$(printf '%s' "$base" | tr '":*<>?\\|' '________')"
    nom="$base"
    ext=""; tronc="$base"
    if [[ ! -d "$f" && "$base" == ?*.* ]]; then ext=".${base##*.}"; tronc="${base%.*}"; fi
    i=2
    while [[ -e "$dest/$nom" ]]; do nom="$tronc ($i)$ext"; ((i++)); done
    tmp="$dest/.syncthing.$nom.tmp"
    if cp -a --reflink=auto -- "$f" "$tmp" && mv -n -- "$tmp" "$dest/$nom"; then
        ((ok++))
    else
        rm -rf -- "$tmp"
        rate+=("$base")
    fi
done
if ((${#rate[@]})); then
    notify-send -a "Fichiers" -u critical -i dialog-error "Envoi vers Échange raté" "$(printf '%s\n' "${rate[@]}")"
fi
if ((ok == 1)); then
    notify-send -a "Fichiers" -i folder-syncthing "Envoyé vers Échange" "$nom"
elif ((ok > 1)); then
    notify-send -a "Fichiers" -i folder-syncthing "Envoyé vers Échange" "$ok éléments"
fi
