#!/bin/bash
# test-micro.sh [pc|casque] — enregistre 5 s avec le micro choisi puis les rejoue dans la sortie active.
#   pc      micro intégré du PC ;   casque   micro du casque (jack, casque AVEC micro) ;   sans argument : le micro actuel.
# Affiche « rec », « play », « done » (suivi par la bulle Casque de l'île), ou « nocasque » si le casque n'a pas de micro branché.
# Le micro par défaut est un filtre (rnnoise) devant le micro physique : on change le port du micro physique le temps du test,
# on lève temporairement le mute de TOUTES les sources d'entrée, puis on restaure tout. Le verrou test-micro.lock empêche
# casque-watch.py de remettre le port d'origine pendant l'enregistrement.
set -u
KIND="${1:-auto}"
F="${XDG_RUNTIME_DIR:-/tmp}/test-micro.wav"
LOCK="${XDG_RUNTIME_DIR:-/tmp}/test-micro.lock"

jack_actif() {
  local n
  for n in 0 1 2 3; do
    if amixer -c "$n" controls 2>/dev/null | grep -q "Headphone Jack"; then
      amixer -c "$n" cget "iface=CARD,name='$1'" 2>/dev/null | grep -q ': values=on'; return $?
    fi
  done
  return 1
}

src="$(pactl list short sources | awk '$2 ~ /^alsa_input\./ && $2 !~ /monitor/ {print $2; exit}')"
port_avant=""
[ -n "$src" ] && port_avant="$(pactl list sources | awk -v s="$src" '$1=="Name:" {cur=$2} cur==s && /Active Port:/ {print $3; exit}')"

case "$KIND" in
  pc)     want="analog-input-internal-mic" ;;
  casque) want="analog-input-headset-mic"
          if ! { jack_actif "Headphone Jack" && jack_actif "Headset Mic Phantom Jack"; }; then echo nocasque; echo done; exit 0; fi ;;
  *)      want="" ;;
esac

muted=()
restaurer() {
  for s in "${muted[@]:-}"; do [ -n "$s" ] && pactl set-source-mute "$s" 1; done; muted=()
  [ -n "$want" ] && [ -n "$src" ] && [ -n "$port_avant" ] && pactl set-source-port "$src" "$port_avant" >/dev/null 2>&1
  rm -f "$F" "$LOCK"
}
trap restaurer EXIT
: > "$LOCK"
[ -n "$want" ] && [ -n "$src" ] && { pactl set-source-port "$src" "$want" >/dev/null 2>&1; sleep 0.4; }
while read -r s; do
  [ -z "$s" ] && continue
  pactl get-source-mute "$s" | grep -q yes && { muted+=("$s"); pactl set-source-mute "$s" 0; }
done < <(pactl list short sources | awk '$2 !~ /\.monitor$/ {print $2}')
echo rec
timeout 5 pw-record --channels 1 "$F"
for s in "${muted[@]:-}"; do [ -n "$s" ] && pactl set-source-mute "$s" 1; done; muted=()
echo play
pw-play "$F"
echo done
