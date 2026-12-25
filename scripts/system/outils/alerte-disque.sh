#!/usr/bin/env bash
# Prévient quand / ou /home dépasse le seuil, avec un bouton pour vider les caches (timer quotidien).
SEUIL="${1:-85}"
ICI="$(dirname "$(readlink -f "$0")")"

for point in / /home; do
    plein="$(df --output=pcent "$point" | tail -1 | tr -dc '0-9')"
    [ "$plein" -ge "$SEUIL" ] || continue
    libre="$(df -h --output=avail "$point" | tail -1 | tr -d ' ')"
    choix="$(timeout 6h notify-send -a "Espace disque" -u critical --action=vider="Vider les caches" \
        "Disque $point rempli à $plein %" "$libre libres. Caches récupérables : $("$ICI/vider-caches.sh" taille).")"
    [ "$choix" = vider ] && "$ICI/vider-caches.sh" vider
done
