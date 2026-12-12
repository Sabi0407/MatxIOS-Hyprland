#!/usr/bin/env bash
# sos-affichage.sh — remet l'affichage d'aplomb en un geste (Super+Ctrl+Échap), sans terminal : écran noir, rétroéclairage à 0,
# écrans éteints, ou plus aucun écran actif. Chaque réparation est annoncée dans un toast ; si tout allait bien, il le dit.
# N'agit jamais sur l'île (la redémarrer coupe l'agent polkit) ni sur le mode d'écrans choisi (étendu, externe seul…).
set -u
BL="intel_backlight"
PLANCHER_PCT=5      # en dessous, le portable est considéré comme noir
CIBLE_PCT=50        # luminosité rendue
RT="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
HERE="$HOME/.config/Scripts"
fait=()

# 1) Ce qui noircit l'écran : minuteur de verrouillage, assombrissement progressif, veille douce du portable.
if pkill -f lock-dpms-off-timer.sh 2>/dev/null; then fait+=("minuteur d'extinction arrêté"); fi
rm -f "$RT/lock-saved-brightness" "$RT/portable-dim-saved"
"$HERE/system/alimentation/idle-dim.sh" restore >/dev/null 2>&1 || true

# 2) Rétroéclairage du portable.
if [[ -r /sys/class/backlight/$BL/brightness ]]; then
  cur="$(cat /sys/class/backlight/$BL/brightness)"; max="$(cat /sys/class/backlight/$BL/max_brightness)"
  if (( cur * 100 / max < PLANCHER_PCT )); then
    brightnessctl -d "$BL" set "${CIBLE_PCT}%" >/dev/null 2>&1 && fait+=("luminosité remise à ${CIBLE_PCT} %")
  fi
  # Valeur « mise de côté » par brightnessctl --save : si elle vaut 0, la prochaine restauration rendrait un écran noir.
  sauve="$RT/brightnessctl/backlight/$BL"
  if [[ -f "$sauve" ]] && (( $(cat "$sauve" 2>/dev/null || echo 0) * 100 / max < PLANCHER_PCT )); then
    printf '%s\n' "$(( max * CIBLE_PCT / 100 ))" > "$sauve"
  fi
fi

# 3) Écrans éteints (DPMS) : on les rallume tous.
"$HERE/system/alimentation/hypr-dpms.sh" on >/dev/null 2>&1 || true

# 4) Plus aucun écran actif : le portable est rallumé (règle complète, sans miroir).
actifs="$(hyprctl -j monitors 2>/dev/null | jq '[.[] | select(.name != "FALLBACK" and (.name | startswith("HEADLESS") | not))] | length' 2>/dev/null || echo 1)"
if [[ "$actifs" == "0" ]]; then
  # shellcheck source=/dev/null
  source "$HERE/hypr/capot-wallpaper-common.sh" 2>/dev/null
  if declare -F hypr_monitor_apply >/dev/null; then
    hypr_monitor_apply "eDP-1" "preferred" "0x140" 1 "" >/dev/null 2>&1 && fait+=("portable rallumé (aucun écran n'était actif)")
  fi
fi

if (( ${#fait[@]} )); then
  corps="$(printf '%s\n' "${fait[@]}")"
  notify-send -a "Affichage" -t 3000 "Affichage réparé" "$corps" >/dev/null 2>&1 || true
else
  notify-send -a "Affichage" -t 3000 "Affichage vérifié" "Rien à réparer : luminosité et écrans sont normaux." >/dev/null 2>&1 || true
fi
printf '%s\n' "${fait[@]:-rien à réparer}"
