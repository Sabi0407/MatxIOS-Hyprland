#!/usr/bin/env bash
# thunar-ile.sh <mode> <fichiers…> — envoie la sélection de Thunar à l'île :
#   fusion    ajoute les vidéos à « Fusion vidéo » et l'ouvre
#   jellyfin  propose l'envoi vers Jellyfin (choix X / Films / Séries dans l'île)
mode="${1:-}"; shift || true
(( $# )) || exit 0
ISLAND="$HOME/.config/quickshell/dynamique-island"
case "$mode" in
    jellyfin)
        # chemins encodés (encodeURIComponent) séparés par des virgules, comme l'attend jellyOffer
        enc="$(python3 -c 'import sys, urllib.parse; print(",".join(urllib.parse.quote(p, safe="") for p in sys.argv[1:]))' "$@")"
        exec qs -p "$ISLAND" ipc call dynamique-island jellyOffer "$enc" ;;
    fusion)
        mon="$(hyprctl -j monitors 2>/dev/null | jq -r '.[] | select(.focused) | .name' | head -n 1)"
        exec qs -p "$ISLAND" ipc call dynamique-island videoMerge "${mon:-eDP-1}" "$(printf '%s\n' "$@")" ;;
    *) echo "mode inconnu : $mode" >&2; exit 2 ;;
esac
