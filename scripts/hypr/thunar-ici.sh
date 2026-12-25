#!/usr/bin/env bash
# thunar-ici.sh — fenêtres Thunar.
#   (sans argument) Mod+E     : ramène au premier plan, centré sur le bureau
#                               courant, le Thunar utilisé en dernier ; n'en
#                               ouvre un (Téléchargements) que s'il n'y en a aucun.
#   --cote          Mod+Alt+E : ouvre un NOUVEAU Thunar et place les deux côte
#                               à côte, centrés (900×600 chacun), au lieu de
#                               les empiler au centre.
# Thunar retient la largeur du panneau latéral de la DERNIÈRE fenêtre fermée :
# une fenêtre étroite la rétrécit pour toutes les suivantes. On la remet donc
# à une largeur fixe avant chaque ouverture.
set -u
SIDE=250
W=900 H=600 GAP=20
DIR="$HOME/Téléchargements"

ev() { hyprctl eval "hl.dispatch($1)" >/dev/null 2>&1 || true; }

# Fenêtres principales de Thunar (pas les petites boîtes de copie/propriétés),
# de la plus récemment utilisée à la plus ancienne.
thunars() {
  # Fenêtre principale = titre « <dossier> - Thunar » (la taille ne suffit pas : la boîte
  # de transfert, une fois agrandie par place(), passait pour une fenêtre principale).
  hyprctl -j clients 2>/dev/null | jq -r '[.[] | select((.class | test("^[Tt]hunar$")) and (.title | test("Thunar$")))]
    | sort_by(.focusHistoryID) | .[].address'
}

open_new() {
  xfconf-query -c thunar -p /last-separator-position -n -t int -s "$SIDE" 2>/dev/null
  thunar "$DIR" >/dev/null 2>&1 &
}

# Attend une fenêtre Thunar absente de la liste $1 (max 5 s).
wait_new() {
  local before="$1" a i
  for ((i = 0; i < 50; i++)); do
    sleep 0.1
    for a in $(thunars); do
      [[ " $before " == *" $a "* ]] || { echo "$a"; return 0; }
    done
  done
  return 1
}

ws="$(hyprctl -j activeworkspace | jq -r '.id')"
mon="$(hyprctl -j monitors | jq -c '.[] | select(.focused)')"
mx=$(jq -r '.x' <<<"$mon"); my=$(jq -r '.y' <<<"$mon")
mw=$(jq -r '.width' <<<"$mon"); mh=$(jq -r '.height' <<<"$mon")
cy=$(( my + (mh - H) / 2 ))

place() {  # $1=adresse $2=x : ramène sur ce bureau, flottante, 900×600, à x
  ev "hl.dsp.window.move({ workspace = '$ws', window = 'address:$1', follow = false })"
  ev "hl.dsp.window.float({ action = 'on', window = 'address:$1' })"
  ev "hl.dsp.window.resize({ window = 'address:$1', x = $W, y = $H, relative = false })"
  ev "hl.dsp.window.move({ window = 'address:$1', x = $2, y = $cy })"
}

existing=($(thunars))

# Scratchpad affiché (Telegram…) : Thunar se pose à côté de l'appli, sortie du scratchpad (scratchpad-comms.sh cote).
# Un Thunar neuf est pris en charge par le crochet window.open de windowrules.lua.
if [[ -n "$(jq -r '.specialWorkspace.name // empty' <<<"$mon")" ]]; then
  if [[ "${1:-}" == "--cote" || ${#existing[@]} -eq 0 ]]; then
    open_new
  else
    "$HOME/.config/Scripts/hypr/scratchpad-comms.sh" cote "${existing[0]}" restore
  fi
  exit 0
fi

if [[ "${1:-}" == "--cote" ]]; then
  open_new
  new="$(wait_new "${existing[*]:-}")" || exit 0
  if [[ ${#existing[@]} -eq 0 ]]; then
    place "$new" $(( mx + (mw - W) / 2 ))          # seule : au centre
  else
    left=$(( mx + (mw - 2 * W - GAP) / 2 ))
    place "${existing[0]}" "$left"                 # la précédente à gauche
    place "$new" $(( left + W + GAP ))             # la nouvelle à droite
  fi
  ev "hl.dsp.focus({ window = 'address:$new' })"
  exit 0
fi

if [[ ${#existing[@]} -eq 0 ]]; then
  open_new
  exit 0
fi
a="${existing[0]}"
place "$a" $(( mx + (mw - W) / 2 ))
ev "hl.dsp.focus({ window = 'address:$a' })"
