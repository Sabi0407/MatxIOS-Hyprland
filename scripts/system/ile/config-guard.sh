#!/usr/bin/env bash
# config-guard.sh — protège les fichiers d'état de l'île (~/.local/state/dynamique-island/*.json), lancé par launch.sh
# avant chaque démarrage de l'île :
#   - fichier valide  : instantané daté dans …/dynamique-island/sauvegardes/ (au plus un toutes les 6 h, seulement si le
#                       contenu a changé), les 7 plus récents sont gardés par fichier ;
#   - fichier corrompu : il est mis de côté (« .corrompu-DATE ») et remplacé par le dernier instantané valide ; sans
#                       instantané, l'île repart des valeurs d'origine ; une notification critique le dit au démarrage de
#                       l'île (via guard-alert.txt lu par DisplayWatch.qml).
# Purge aussi, une fois par démarrage, les sauvegardes de ~/.config/.avant de plus de 30 jours (journal : guard.log).
# Restaurer à la main : cp ~/.local/state/dynamique-island/sauvegardes/flags.json.<date> ~/.local/state/dynamique-island/flags.json
set -u
D="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island"
B="$D/sauvegardes"
KEEP=7
[ -d "$D" ] || exit 0
mkdir -p "$B"
now=$(date +%s); stamp=$(date +%Y%m%d-%H%M%S)
valid() { python3 -c 'import json,sys; json.load(open(sys.argv[1]))' "$1" 2>/dev/null; }
restored=()
for f in "$D"/*.json; do
    [ -f "$f" ] || continue
    n=$(basename "$f")
    [ -s "$f" ] || continue
    if valid "$f"; then
        last=$(ls -1t "$B/$n".* 2>/dev/null | head -n 1)
        if [ -z "$last" ] || { [ $((now - $(stat -c %Y "$last"))) -gt 21600 ] && ! cmp -s "$f" "$last"; }; then
            cp -f "$f" "$B/$n.$stamp"
        fi
        # rotation : on garde les KEEP plus récents
        ls -1t "$B/$n".* 2>/dev/null | tail -n +$((KEEP + 1)) | while read -r old; do rm -f "$old"; done
    else
        mv -f "$f" "$D/$n.corrompu-$stamp"
        for cand in $(ls -1t "$B/$n".* 2>/dev/null); do
            if valid "$cand"; then cp -f "$cand" "$f"; restored+=("$n"); break; fi
        done
        [ -f "$f" ] || restored+=("$n (valeurs d'origine)")
    fi
done
# anciens fichiers « corrompu » : on n'en garde que 3
ls -1t "$D"/*.corrompu-* 2>/dev/null | tail -n +4 | while read -r old; do rm -f "$old"; done
# Sauvegardes manuelles « avant modification » (~/.config/.avant) : on ne garde que les 30 derniers jours (demande du 14/11/2026).
A="$HOME/.config/.avant"
if [ -d "$A" ]; then
    find "$A" -mindepth 1 -maxdepth 1 -mtime +30 -print0 2>/dev/null | while IFS= read -r -d '' old; do
        printf '%s purge %s\n' "$(date +%F)" "$old" >> "$D/guard.log"
        rm -rf -- "$old"
    done
fi
if [ "${#restored[@]}" -gt 0 ]; then
    # L'île (qui reçoit les notifications) n'est pas encore lancée : on laisse un mot que DisplayWatch.qml affichera
    # en critique au démarrage (guard-alert.txt, effacé après lecture) ; notify-send reste pour les autres démons.
    printf '%s — %s corrompu : restauré depuis la dernière sauvegarde valide (ou valeurs d'\''origine s'\''il n'\''y en avait pas).\n' "$(date '+%d/%m %H:%M')" "${restored[*]}" >> "$D/guard-alert.txt"
    notify-send -u normal -a "Île" -i dialog-warning-symbolic "Réglage corrompu, restauré" "${restored[*]}" 2>/dev/null &
fi
exit 0
