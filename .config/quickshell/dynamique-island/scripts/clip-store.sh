#!/bin/sh
# Remplace « cliphist store » dans le watcher wl-paste : stocke la copie, puis note
# quelle application avait le focus (id cliphist → classe de fenêtre) pour l'icône
# affichée dans l'historique de l'île. Rien n'est noté si cliphist n'a rien stocké
# (copie sensible, doublon ignoré…).
F="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/clip-sources.tsv"
# Journaux : au-delà de 300 lignes, on ne garde que les ids encore présents dans l'historique cliphist.
prune() {
  [ "$(wc -l < "$1")" -gt 300 ] || return 0
  cliphist list | cut -f1 > "$1.ids" \
    && awk -F'\t' 'NR==FNR { ids[$1]=1; next } ($1 in ids)' "$1.ids" "$1" > "$1.tmp" \
    && mv "$1.tmp" "$1"
  rm -f "$1.ids" "$1.tmp"
}
# ── Copies SECRÈTES (mots de passe) : jamais dans l'historique, et le presse-papier est vidé après N s
# (flag clipSecretSec, 0 = désactivé) si personne n'a rien copié d'autre entre-temps.
# Sont secrètes : copies annoncées « sensitive » par l'application (wl-paste : CLIPBOARD_STATE), copies faites depuis
# un gestionnaire de mots de passe (classe proton-pass / bitwarden / keepassxc / 1password) ou depuis une fenêtre
# dont le titre en est un (coffre Vaultwarden, Proton Pass dans le navigateur).
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
[ "${CLIPBOARD_STATE:-}" = "clear" ] && exit 0
win=$(hyprctl activewindow -j 2>/dev/null)
cls=$(printf '%s' "$win" | jq -r '.class // empty' | tr 'A-Z' 'a-z')
ttl=$(printf '%s' "$win" | jq -r '.title // empty' | tr 'A-Z' 'a-z')
secret=0
[ "${CLIPBOARD_STATE:-}" = "sensitive" ] && secret=1
case "$cls" in *proton-pass*|*protonpass*|*bitwarden*|*keepassxc*|*1password*) secret=1 ;; esac
case "$ttl" in *"proton pass"*|*vaultwarden*|*bitwarden*|*"web vault"*|*keepassxc*) secret=1 ;; esac
if [ "$secret" = 1 ]; then
  sec=$(jq -r '.clipSecretSec // 30' "$FLAGS" 2>/dev/null); sec=${sec:-30}
  if [ "$sec" -gt 0 ] 2>/dev/null; then
    h=$(sha256sum | cut -d' ' -f1)
    setsid -f sh -c '
      sleep "$1"
      [ "$(wl-paste --no-newline 2>/dev/null | sha256sum | cut -d" " -f1)" = "$2" ] && wl-copy --clear
    ' sh "$sec" "$h" >/dev/null 2>&1
  fi
  exit 0
fi
before=$(cliphist list 2>/dev/null | head -n 1 | cut -f1)
cliphist store
after=$(cliphist list 2>/dev/null | head -n 1 | cut -f1)
[ -n "$after" ] && [ "$after" != "$before" ] || exit 0
# Heure de la copie (en-têtes « Aujourd'hui / Hier » et « il y a 3 min » du presse-papiers de l'île).
T="$(dirname "$F")/clip-times.tsv"
mkdir -p "$(dirname "$T")"
printf '%s\t%s\n' "$after" "$(date +%s)" >> "$T"
prune "$T"
# Capture d'écran (scripts/shot-copy.sh a noté l'heure juste avant la copie) : l'OCR de l'historique n'est proposé que pour elles.
M="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/clip-shot-marker"
if [ -f "$M" ]; then
  now=$(date +%s); t=$(cat "$M" 2>/dev/null)
  rm -f "$M"   # une seule entrée par capture
  if [ -n "$t" ] && [ $((now - t)) -le 6 ] && cliphist list | head -n 1 | grep -q 'binary data'; then
    S="$(dirname "$F")/clip-screenshots.tsv"
    printf '%s\n' "$after" >> "$S"
    prune "$S"
  fi
fi
app=$(hyprctl activewindow -j 2>/dev/null | jq -r '.class // empty')
[ -n "$app" ] || exit 0
mkdir -p "$(dirname "$F")"
printf '%s\t%s\n' "$after" "$app" >> "$F"
prune "$F"
