#!/bin/bash
# reglages-io.sh export | list | import <fichier> — sauvegarde / restauration des réglages de l'île (flags.json).
# Exports : ~/Documents/reglages-ile-AAAAMMJJ-HHMM.json. Avant un import, l'état actuel est gardé en flags.json.avant-import.
set -u
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
DIR="$HOME/Documents"
case "${1:-}" in
    export)
        [[ -f "$FLAGS" ]] || { echo "aucun réglage à exporter" >&2; exit 1; }
        out="$DIR/reglages-ile-$(date +%Y%m%d-%H%M).json"
        cp -f "$FLAGS" "$out" && echo "$out" ;;
    list)
        ls -1t "$DIR"/reglages-ile-*.json 2>/dev/null | xargs -r -n1 basename ;;
    import)
        f="$DIR/$(basename "${2:-}")"
        [[ -f "$f" ]] || { echo "fichier introuvable" >&2; exit 1; }
        jq -e . "$f" >/dev/null 2>&1 || { echo "fichier JSON invalide" >&2; exit 1; }
        [[ -f "$FLAGS" ]] && cp -f "$FLAGS" "$FLAGS.avant-import"
        cp -f "$f" "$FLAGS" && echo "importé" ;;
    *) echo "usage: $0 export|list|import <fichier>" >&2; exit 2 ;;
esac
