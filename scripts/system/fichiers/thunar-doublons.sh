#!/usr/bin/env bash
# thunar-doublons.sh — clic droit Thunar → « Chercher les doublons » : lance doublons.sh dans un
# terminal sur le(s) dossier(s) sélectionné(s), ou sur le dossier courant (clic droit dans le vide).
# Affiche les groupes de doublons puis demande avant de DÉPLACER les doubles dans ~/Téléchargements/doublons/<date>/ (un sous-dossier par groupe,
# avec un lien vers l'exemplaire gardé, un rapport et remettre.sh pour tout annuler) : tu vérifies à la main, rien n'est effacé. Un exemplaire est toujours gardé. Arguments : %F %d. DOUBLONS_NO_TERM=1 : pas de terminal (tests).
dirs=()
for p in "$@"; do [[ -d "$p" ]] && dirs+=("$p"); done
# %d répète le dossier courant : sélection de dossiers → on ne garde que la
# sélection ; aucun dossier sélectionné → le dossier courant.
if (( ${#dirs[@]} > 1 )); then unset 'dirs[${#dirs[@]}-1]'; fi
(( ${#dirs[@]} )) || exit 0
run="$HOME/.config/Scripts/system/fichiers/doublons.sh"
if [[ -n "${DOUBLONS_NO_TERM:-}" ]]; then
    exec "$run" -c "${dirs[@]}"
fi
exec kitty --title "Doublons" sh -c '"$0" -c "$@"; printf "\nEntrée pour fermer… "; read -r _' "$run" "${dirs[@]}"
