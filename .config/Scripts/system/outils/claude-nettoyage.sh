#!/bin/bash
# claude-nettoyage.sh — supprime les discussions Claude Code de plus de 10 jours (fichiers <uuid>.jsonl et dossiers de session
# <uuid>/ dans ~/.claude/projects/*/), lancé chaque nuit à 3 h par claude-nettoyage.timer. La mémoire (dossiers « memory »)
# n'est jamais touchée : seuls les noms en forme d'UUID sont visés. --dry-run : liste sans rien supprimer.
set -u
JOURS=10
UUID='[0-9a-f]\{8\}-[0-9a-f]\{4\}-[0-9a-f]\{4\}-[0-9a-f]\{4\}-[0-9a-f]\{12\}'
n=0
while IFS= read -r -d '' p; do
    case "$p" in */memory|*/memory/*) continue ;; esac
    if [ "${1:-}" = "--dry-run" ]; then echo "$p"; else command rm -rf -- "$p"; fi
    n=$((n + 1))
done < <(find "$HOME/.claude/projects" -mindepth 2 -maxdepth 2 -mtime +"$JOURS" \
    \( -regex ".*/$UUID\.jsonl" -o \( -type d -regex ".*/$UUID" \) \) -print0)
echo "claude-nettoyage : $n élément(s) de plus de $JOURS jours ${1:+(essai) }supprimé(s)"
