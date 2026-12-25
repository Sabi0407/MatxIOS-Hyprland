#!/bin/bash
# delclaude.sh (alias delclaude) — met à la corbeille les discussions Claude Code (fichiers <uuid>.jsonl et dossiers de session
# dans ~/.claude/projects/*/), à la main, après confirmation. La mémoire (dossiers « memory ») n'est jamais touchée, et les
# discussions actives (modifiées dans les 10 dernières minutes) sont laissées. Corbeille : récupérable tant qu'elle n'est pas vidée.
set -u
UUID='[0-9a-f]\{8\}-[0-9a-f]\{4\}-[0-9a-f]\{4\}-[0-9a-f]\{4\}-[0-9a-f]\{12\}'
mapfile -d '' items < <(find "$HOME/.claude/projects" -mindepth 2 -maxdepth 2 -mmin +10 \
    \( -regex ".*/$UUID\.jsonl" -o \( -type d -regex ".*/$UUID" \) \) -print0)
sessions=$(printf '%s\n' "${items[@]}" | grep -c '\.jsonl$')
if [ "${#items[@]}" -eq 0 ]; then
    echo "Aucune discussion à supprimer (les discussions actives et la mémoire sont gardées)."
    exit 0
fi
taille=$(du -sch "${items[@]}" 2>/dev/null | tail -1 | cut -f1)
printf '%s discussion(s) Claude (%s) vont partir à la corbeille. La mémoire est gardée.\nContinuer ? [o/N] ' "$sessions" "$taille"
read -r rep
case "$rep" in o|O|oui|Oui) ;; *) echo "Annulé."; exit 0 ;; esac
gio trash -- "${items[@]}" && echo "Fait : $sessions discussion(s) à la corbeille."
