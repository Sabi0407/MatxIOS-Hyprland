#!/usr/bin/env bash
# Mesure ou vide les caches reconstituables du dossier personnel : Spotify, npm, miniatures.
# Usage : vider-caches.sh [taille|vider]. Le cache pacman (système) est déjà géré par paccache.timer.
CACHES=("$HOME/.cache/spotify/Data" "$HOME/.npm/_cacache" "$HOME/.cache/thumbnails")

taille() {
    local la=()
    for d in "${CACHES[@]}"; do [ -d "$d" ] && la+=("$d"); done
    [ ${#la[@]} -gt 0 ] || { echo 0; return; }
    du -scb "${la[@]}" 2>/dev/null | tail -1 | cut -f1 | numfmt --to=iec
}

case "${1:-taille}" in
    taille) taille ;;
    vider)
        avant="$(taille)"
        if pgrep -x spotify >/dev/null; then
            notify-send -a "Espace disque" "Ferme Spotify" "Son cache ne peut pas être vidé pendant qu'il tourne."
            exit 1
        fi
        for d in "${CACHES[@]}"; do [ -d "$d" ] && find "$d" -mindepth 1 -delete; done
        notify-send -a "Espace disque" "Caches vidés" "$avant libérés."
        ;;
    *) echo "Usage : $0 [taille|vider]" >&2; exit 2 ;;
esac
