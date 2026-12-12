#!/usr/bin/env bash
# Écrire ou répondre à un mail avec himalaya, dans micro.
#
#   ecrire adresse@exemple.fr [sujet…]
#   repondre <ID>
#
# Le texte s'écrit dans micro ; enregistrer (Ctrl+S) puis quitter (Ctrl+Q).
# Un récapitulatif demande confirmation avant l'envoi. Fichier vide = annulé.
set -u

EDIT=${VISUAL:-${EDITOR:-micro}}
f=$(mktemp --suffix=.txt)
trap 'rm -f "$f"' EXIT

mode=${1:-}
shift || true

case "$mode" in
    ecrire)
        dest=${1:-}
        [ -n "$dest" ] || { echo "Usage : ecrire adresse@exemple.fr [sujet]"; exit 1; }
        shift
        sujet="$*"
        if [ -z "$sujet" ]; then
            read -rp "Sujet : " sujet
        fi
        "$EDIT" "$f"
        grep -q '[^[:space:]]' "$f" || { echo "Message vide : annulé."; exit 0; }
        echo "──────────────────────────────"
        echo "À     : $dest"
        echo "Sujet : $sujet"
        echo "──────────────────────────────"
        cat "$f"
        echo "──────────────────────────────"
        read -rp "Envoyer ? [O/n] " r
        [[ "$r" =~ ^[nN]$ ]] && { echo "Annulé."; exit 0; }
        himalaya message compose -t "$dest" -s "$sujet" --body-file "$f" --no-save --send \
            && echo "Envoyé ✓"
        ;;
    repondre)
        id=${1:-}
        [[ "$id" =~ ^[0-9]+$ ]] || { echo "Usage : repondre <ID> (numéro de la colonne ID de « mails »)"; exit 1; }
        himalaya message read "$id" | sed -n '1,25p'
        echo "──────────────────────────────"
        read -rp "Écrire la réponse ? [O/n] " r
        [[ "$r" =~ ^[nN]$ ]] && exit 0
        "$EDIT" "$f"
        grep -q '[^[:space:]]' "$f" || { echo "Réponse vide : annulée."; exit 0; }
        echo "──────────────────────────────"
        cat "$f"
        echo "──────────────────────────────"
        read -rp "Envoyer la réponse ? [O/n] " r
        [[ "$r" =~ ^[nN]$ ]] && { echo "Annulé."; exit 0; }
        himalaya message reply "$id" --body-file "$f" --no-save --send \
            && echo "Réponse envoyée ✓"
        ;;
    *)
        echo "Usage : mail-ecrire.sh ecrire <adresse> [sujet] | repondre <ID>"
        exit 1
        ;;
esac
