#!/usr/bin/env bash
# hypr-annuler.sh — annule le dernier réglage fait depuis Réglages › Fenêtres (look.lua, windowrules.lua, comportement.lua).
# Chaque réglage laisse une copie « avant » dans ~/.local/state/backups (nom.lua.<horodatage>). On remet la plus récente ;
# l'état qu'on quitte est lui-même sauvegardé, donc un second appui rétablit le réglage (annuler / rétablir).
set -u

BACKUPS="$HOME/.local/state/backups"
CONFIGS="$HOME/.config/hypr/configs"

recent=""
for f in "$BACKUPS"/look.lua.[0-9]* "$BACKUPS"/windowrules.lua.[0-9]* "$BACKUPS"/comportement.lua.[0-9]*; do
    [[ -f "$f" ]] || continue
    if [[ -z "$recent" || "${f##*.}" -gt "${recent##*.}" ]]; then recent="$f"; fi
done

if [[ -z "$recent" ]]; then
    notify-send -a "Hyprland" -i video-display "Rien à annuler" "Aucune sauvegarde de réglage trouvée." >/dev/null 2>&1
    exit 0
fi

nom="$(basename "${recent%.*}")"
cible="$CONFIGS/$nom"
cp -p "$cible" "$BACKUPS/$nom.$(date +%s)"       # état quitté, pour pouvoir rétablir
cp -p "$recent" "$cible"
rm -f "$recent"                                   # consommée : le prochain appui prend la précédente (ou le rétablissement)
"$HOME/.config/Scripts/hypr/hypr-safe-reload.sh" reload && \
    notify-send -a "Hyprland" -i video-display -t 3000 "Réglage annulé" "$nom remis à son état précédent." >/dev/null 2>&1
