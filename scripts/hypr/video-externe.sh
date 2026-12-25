#!/usr/bin/env bash
# video-externe.sh [adresse] — envoie la fenêtre active (mpv, Jellyfin, navigateur…) sur l'écran externe en plein écran ; un second appel,
# sur la même fenêtre, la remet où elle était (bureau, flottante ou tuilée, position et taille) et quitte le plein écran.
# Raccourci : Super+Maj+F (hypr/configs/keybindings.lua). Sans écran externe actif, rien ne bouge.
set -u
PORTABLE="eDP-1"
ETAT="${XDG_RUNTIME_DIR:-/tmp}/video-externe.json"
dire() { command -v notify-send >/dev/null 2>&1 && notify-send -a "Écrans" -u low -t 2500 "Vidéo sur l'externe" "$1"; }
command -v jq >/dev/null 2>&1 || exit 1
d() { hyprctl eval "hl.dispatch($1)" >/dev/null 2>&1; }

addr="${1:-$(hyprctl -j activewindow 2>/dev/null | jq -r '.address // empty')}"
[[ -n "$addr" ]] || { dire "Aucune fenêtre active"; exit 1; }
win="$(hyprctl -j clients 2>/dev/null | jq -c --arg a "$addr" '.[] | select(.address == $a)')"
[[ -n "$win" ]] || exit 1
ext="$(hyprctl -j monitors 2>/dev/null | jq -c --arg p "$PORTABLE" '[.[] | select(.name != $p and (.name | startswith("HEADLESS") | not))][0] // empty')"
[[ -n "$ext" ]] || { dire "Aucun écran externe actif"; exit 1; }
w="address:${addr}"
ext_id="$(jq -r '.id' <<<"$ext")"; ext_ws="$(jq -r '.activeWorkspace.id' <<<"$ext")"
win_mon="$(jq -r '.monitor' <<<"$win")"

if [[ -s "$ETAT" ]] && [[ "$(jq -r '.address' "$ETAT" 2>/dev/null)" == "$addr" ]]; then
  # Retour : on quitte le plein écran, puis on remet la fenêtre comme elle était.
  ws="$(jq -r '.ws' "$ETAT")"; flottante="$(jq -r '.floating' "$ETAT")"
  d "hl.dsp.window.fullscreen_state({ internal = 0, client = 0, window = '${w}' })"
  sleep 0.15
  d "hl.dsp.window.move({ workspace = ${ws}, window = '${w}', follow = false })"
  if [[ "$flottante" == "true" ]]; then
    d "hl.dsp.window.float({ action = 'on', window = '${w}' })"
    d "hl.dsp.window.resize({ window = '${w}', x = $(jq -r '.w' "$ETAT"), y = $(jq -r '.h' "$ETAT"), relative = false })"
    d "hl.dsp.window.move({ x = $(jq -r '.x' "$ETAT"), y = $(jq -r '.y' "$ETAT"), window = '${w}' })"
  else
    d "hl.dsp.window.float({ action = 'off', window = '${w}' })"
  fi
  d "hl.dsp.focus({ window = '${w}' })"
  rm -f "$ETAT"
  exit 0
fi

[[ "$win_mon" == "$ext_id" ]] && jq -e '.fullscreen != 0' <<<"$win" >/dev/null && exit 0   # déjà en plein écran sur l'externe, origine inconnue
jq -c '{address, ws: .workspace.id, floating, x: .at[0], y: .at[1], w: .size[0], h: .size[1]}' <<<"$win" > "$ETAT"
d "hl.dsp.window.move({ workspace = ${ext_ws}, window = '${w}', follow = false })"
sleep 0.2
d "hl.dsp.focus({ window = '${w}' })"
d "hl.dsp.window.fullscreen({ mode = 'fullscreen', window = '${w}' })"
