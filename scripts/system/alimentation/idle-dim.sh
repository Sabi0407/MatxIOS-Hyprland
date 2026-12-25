#!/usr/bin/env bash
# Assombrissement progressif de l'écran avant l'extinction (appelé par hypridle).
#   idle-dim.sh dim      : baisse le gamma (tous les écrans) de 100 % à DIM_TO % en DIM_SECS secondes ;
#   idle-dim.sh restore  : annule tout de suite et remet le gamma d'origine (au moindre mouvement / réveil).
# Passe par hyprsunset (hyprctl hyprsunset gamma) : fonctionne sur tous les écrans, sans toucher au
# rétroéclairage ni à la température de couleur. Sans hyprsunset, ne fait rien (l'écran s'éteint comme avant).
set -u
DIM_TO=${DIM_TO:-35}
DIM_SECS=${DIM_SECS:-12}
STEPS=${STEPS:-24}
RT=${XDG_RUNTIME_DIR:-/tmp}
PIDF=$RT/idle-dim.pid
SAVED=$RT/idle-dim.gamma

gamma_get() { hyprctl hyprsunset gamma 2>/dev/null | tr -dc '0-9.' ; }
gamma_set() { hyprctl hyprsunset gamma "$1" >/dev/null 2>&1; }
stop_ramp() {
    if [ -f "$PIDF" ]; then
        local p; p=$(cat "$PIDF" 2>/dev/null)
        [ -n "$p" ] && kill "$p" 2>/dev/null
        rm -f "$PIDF"
    fi
}

case "${1:-}" in
dim)
    pgrep -x hyprsunset >/dev/null || exit 0
    stop_ramp
    cur=$(gamma_get); cur=${cur:-100}
    [ -f "$SAVED" ] || echo "$cur" > "$SAVED"          # ne jamais écraser l'original par un gamma déjà baissé
    (
        trap 'exit 0' TERM
        base=$(cat "$SAVED"); i=1
        while [ "$i" -le "$STEPS" ]; do
            # interpolation linéaire base → DIM_TO (arrondi)
            v=$(awk -v b="$base" -v t="$DIM_TO" -v i="$i" -v n="$STEPS" 'BEGIN{printf "%d", b+(t-b)*i/n+0.5}')
            gamma_set "$v"
            sleep "$(awk -v d="$DIM_SECS" -v n="$STEPS" 'BEGIN{printf "%.3f", d/n}')"
            i=$((i+1))
        done
    ) 9>&- &
    echo $! > "$PIDF"
    ;;
restore)
    stop_ramp
    if [ -f "$SAVED" ]; then
        gamma_set "$(cat "$SAVED")"
        rm -f "$SAVED"
    fi
    ;;
*)
    echo "usage: ${0##*/} dim|restore" >&2; exit 2 ;;
esac
