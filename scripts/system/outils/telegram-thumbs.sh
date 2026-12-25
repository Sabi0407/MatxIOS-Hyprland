#!/usr/bin/env bash
# telegram-thumbs.sh — supprime les miniatures d'aperçu (« …mp4_thumb.jpg »)
# que l'export Telegram met dans les dossiers video_files. Elles ne servent
# qu'à la page HTML de l'export ; la vidéo, elle, reste intacte.
# Ne touche QU'aux fichiers « X_thumb.jpg » d'un dossier video_files dont la
# vidéo X existe à côté. Service : telegram-thumbs.service (surveillance
# continue de ~/Téléchargements/Telegram Desktop).
set -u
ROOT="${XDG_DOWNLOAD_DIR:-$HOME/Téléchargements}/Telegram Desktop"
LOG="${XDG_STATE_HOME:-$HOME/.local/state}/telegram-thumbs.log"

clean_one() {
    local f="$1" video="${1%_thumb.jpg}"
    [[ "$f" == */video_files/*_thumb.jpg && -f "$f" && -f "$video" ]] || return 0
    rm -f -- "$f" && echo "$(date '+%F %T') supprimée : ${f#"$ROOT/"}" >> "$LOG"
}

sweep() {
    [[ -d "$ROOT" ]] || return 0
    find "$ROOT" -path '*/video_files/*_thumb.jpg' -type f -print0 2>/dev/null |
        while IFS= read -r -d '' f; do clean_one "$f"; done
}

case "${1:-watch}" in
    sweep) sweep ;;
    watch)
        mkdir -p "$ROOT"
        sweep
        # Filet de sécurité : ce qui arrive pendant le démarrage de la
        # surveillance, puis un balayage toutes les 10 min.
        ( sleep 5; while :; do sweep; sleep 600; done ) &
        # Chaque miniature terminée d'écrire (ou déplacée ici) est retirée ;
        # la vidéo correspondante peut arriver juste après : on réessaie
        # par un balayage complet une fois l'export calmé.
        inotifywait -m -r -q -e close_write -e moved_to --format '%w%f' "$ROOT" |
        while IFS= read -r f; do
            case "$f" in
                */video_files/*_thumb.jpg) clean_one "$f" ;;
                */video_files/*) (sleep 5; clean_one "${f}_thumb.jpg") & ;;
            esac
        done ;;
    *) echo "usage : $0 [watch|sweep]" >&2; exit 2 ;;
esac
