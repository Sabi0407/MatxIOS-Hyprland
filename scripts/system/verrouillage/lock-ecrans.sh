#!/usr/bin/env bash
# lock-ecrans.sh off|on — pendant le verrouillage, éteint l'écran externe (DPMS) quand le portable est aussi allumé, et le rallume ensuite.
#   off : mémorise l'écran où l'on travaillait (focus) et éteint les externes. Sans portable allumé (externe seul), ne fait rien :
#         jamais d'écran noir sans issue.
#   on  : rallume les externes ; l'écran de travail en premier, l'autre 0,3 s après (état dans $XDG_RUNTIME_DIR/lock-ecrans.json).
#   focus : affiche le nom de l'écran de travail mémorisé (lock-wake.sh s'en sert pour l'ordre de réveil).
# Appelé par lock-dpms-off-timer.sh (3 s après le verrou) et lock-wake.sh. Idempotent.
set -u
PORTABLE="eDP-1"
ETAT="${XDG_RUNTIME_DIR:-/tmp}/lock-ecrans.json"
DPMS="$HOME/.config/Scripts/system/alimentation/hypr-dpms.sh"
command -v jq >/dev/null 2>&1 || exit 0

case "${1:-}" in
  off)
    [[ -e "$ETAT" ]] && exit 0
    mons="$(hyprctl -j monitors 2>/dev/null)" || exit 0
    jq -e --arg p "$PORTABLE" 'any(.[]; .name == $p and .disabled == false)' <<<"$mons" >/dev/null || exit 0
    exts="$(jq -c --arg p "$PORTABLE" '[.[] | select(.name != $p and .disabled == false and (.name | startswith("HEADLESS") | not)) | .name]' <<<"$mons")"
    [[ "$exts" != "[]" ]] || exit 0
    foc="$(jq -r '.[] | select(.focused) | .name' <<<"$mons" | head -n1)"
    jq -cn --arg f "$foc" --argjson e "$exts" '{focus: $f, exts: $e}' > "$ETAT"
    for n in $(jq -r '.[]' <<<"$exts"); do "$DPMS" off "$n" >/dev/null 2>&1; done
    ;;
  on)
    [[ -s "$ETAT" ]] || exit 0
    for n in $(jq -r '.exts[]' "$ETAT"); do "$DPMS" on "$n" >/dev/null 2>&1; sleep 0.3; done
    rm -f "$ETAT"
    ;;
  focus)
    [[ -s "$ETAT" ]] && jq -r '.focus' "$ETAT"
    ;;
  *) echo "usage: $0 off|on|focus" >&2; exit 2 ;;
esac
exit 0
