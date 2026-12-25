#!/usr/bin/env sh
# Copie dans le presse-papier le chemin des éléments sélectionnés dans Thunar (un par ligne), ou le dossier courant si rien n'est sélectionné.
set -eu

dir="${1:-}"
if [ "$#" -gt 0 ]; then
  shift
fi

if [ "$#" -gt 0 ]; then
  target="$(printf '%s\n' "$@")"
  target="${target%
}"
else
  target="$dir"
fi

[ -n "$target" ] || target="$(pwd)"

printf '%s' "$target" | wl-copy
