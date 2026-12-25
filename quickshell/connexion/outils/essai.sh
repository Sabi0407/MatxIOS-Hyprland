#!/usr/bin/env bash
# essai.sh — essaie l'écran de connexion dans ta session, en plein écran sur tes écrans, avec un faux greetd :
# mot de passe « test » (un autre est refusé), Entrée sur un champ vide = YubiKey simulée, rien n'est lancé à la fin.
# Échap (champ vide) quitte ; arrêt de sécurité au bout de 3 minutes. Journal du faux greetd : $XDG_RUNTIME_DIR/connexion-essai.log
#   CONNEXION_STYLE=glass ou material : force un style (sinon celui de l'île).
set -u
ICI="$(cd "$(dirname "$0")/.." && pwd)"
DONNEES="${CONNEXION_DONNEES:-$HOME/.local/share/connexion}"
RUN="${XDG_RUNTIME_DIR:-/tmp}"
SOCK="$RUN/connexion-essai.sock"
JOURNAL="$RUN/connexion-essai.log"

"$ICI/outils/synchro.sh" "$DONNEES" || exit 1
: > "$JOURNAL"
python3 -I "$ICI/outils/faux-greetd.py" "$SOCK" "$JOURNAL" >/dev/null &
FAUX=$!
trap 'kill "$FAUX" 2>/dev/null; rm -f "$SOCK"' EXIT
for _ in $(seq 1 30); do [ -S "$SOCK" ] && break; sleep 0.1; done

GREETD_SOCK="$SOCK" CONNEXION_ESSAI=1 CONNEXION_DONNEES="$DONNEES" timeout 180 qs -p "$ICI"
echo "— journal du faux greetd —"
cat "$JOURNAL"
