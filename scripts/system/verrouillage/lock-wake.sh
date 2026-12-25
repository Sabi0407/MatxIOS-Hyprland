#!/usr/bin/env bash
# Réveil de l'écran verrouillé : rend le rétroéclairage que lock-dpms-off-timer.sh a mis à 0 pendant le verrou.
# Appelé à l'ouverture du capot, à la reprise de hypridle et à la première touche / mouvement sur l'écran de verrouillage.
# Sans lui, l'écran restait noir tant que le curseur ne bougeait pas : au clavier, sans YubiKey à toucher, on ne voyait rien.
BACKLIGHT="intel_backlight"
F="${XDG_RUNTIME_DIR:-/tmp}/lock-saved-brightness"
ECRANS="$HOME/.config/Scripts/system/verrouillage/lock-ecrans.sh"
FOCUS="$("$ECRANS" focus 2>/dev/null)"
# Écran de travail = l'externe : on le rallume d'abord, puis le portable (rétroéclairage plus bas). Sinon l'inverse.
if [[ -n "$FOCUS" && "$FOCUS" != "eDP-1" ]]; then "$ECRANS" on; fi
[[ -s "$F" ]] || { "$ECRANS" on; exit 0; }
SAVED=$(cat "$F" 2>/dev/null)
rm -f "$F"
[[ "$SAVED" =~ ^[0-9]+$ ]] || exit 0
CUR=$(brightnessctl -d "$BACKLIGHT" get 2>/dev/null || echo "")
[[ "$CUR" == "0" || -z "$CUR" ]] && brightnessctl -d "$BACKLIGHT" s "$SAVED" >/dev/null 2>&1
"$ECRANS" on
exit 0
