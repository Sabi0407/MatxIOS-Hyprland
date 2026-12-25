#!/bin/bash
# clip-expire.sh — efface de l'historique du presse-papier (cliphist) les
# éléments copiés il y a plus de CLIP_MAX_DAYS jours (7 par défaut).
# cliphist ne date pas ses entrées : on note la première fois qu'on voit
# chaque identifiant (fichier d'état), lancé toutes les heures (timer systemd).
set -u
MAX_DAYS="${CLIP_MAX_DAYS:-7}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/cliphist-seen.tsv"
touch "$STATE"
now=$(date +%s); limit=$((now - MAX_DAYS * 86400))
list=$(cliphist list 2>/dev/null) || exit 0
declare -A seen
while IFS=$'\t' read -r id ts; do [ -n "$id" ] && seen[$id]=$ts; done <"$STATE"
old=""; : >"$STATE.new"
while IFS= read -r line; do
    id=${line%%$'\t'*}
    [[ "$id" =~ ^[0-9]+$ ]] || continue
    ts=${seen[$id]:-$now}
    if [ "$ts" -lt "$limit" ]; then old+="$line"$'\n'
    else printf '%s\t%s\n' "$id" "$ts" >>"$STATE.new"; fi
done <<<"$list"
mv "$STATE.new" "$STATE"
if [ -n "$old" ]; then
    printf '%s' "$old" | cliphist delete
    echo "$(printf '%s' "$old" | grep -c .) élément(s) de plus de $MAX_DAYS jours effacé(s)"
fi
