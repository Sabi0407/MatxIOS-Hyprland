#!/usr/bin/env bash
# Attend N secondes après verrouillage puis noircit l'écran via brightnessctl.
# Le niveau d'origine est gardé dans $XDG_RUNTIME_DIR/lock-saved-brightness ; il est rendu à la moindre interaction :
# mouvement du curseur, déverrouillage, ou lock-wake.sh (ouverture du capot, première touche sur l'écran de verrouillage,
# reprise de hypridle), qui supprime ce fichier.

DELAY="${1:-10}"
BACKLIGHT="intel_backlight"
F="${XDG_RUNTIME_DIR:-/tmp}/lock-saved-brightness"

ECRANS="$HOME/.config/Scripts/system/verrouillage/lock-ecrans.sh"
# L'écran externe (si le portable est allumé aussi) s'éteint au bout de 3 s ; le rétroéclairage du portable, lui, après DELAY.
EXT_DELAY=3
if (( DELAY > EXT_DELAY )); then
    sleep "$EXT_DELAY"
    "$HOME/.config/Scripts/system/verrouillage/lock-active.sh" && "$ECRANS" off
    sleep "$(( DELAY - EXT_DELAY ))"
else
    sleep "$DELAY"
fi

"$HOME/.config/Scripts/system/verrouillage/lock-active.sh" || { "$ECRANS" on; exit 0; }

SAVED=$(brightnessctl -d "$BACKLIGHT" get 2>/dev/null)
[[ -z "$SAVED" || "$SAVED" == "0" ]] && { "$ECRANS" on; exit 0; }

printf '%s' "$SAVED" > "$F"
brightnessctl -d "$BACKLIGHT" s 0 >/dev/null 2>&1

sleep 0.2

LAST_POS=$(hyprctl -j cursorpos 2>/dev/null | tr -d ' \n')

while "$HOME/.config/Scripts/system/verrouillage/lock-active.sh" && [[ -e "$F" ]]; do
    CUR_POS=$(hyprctl -j cursorpos 2>/dev/null | tr -d ' \n')
    if [[ -n "$CUR_POS" && -n "$LAST_POS" && "$CUR_POS" != "$LAST_POS" ]]; then
        break
    fi
    sleep 0.5
done

# L'externe se rallume dans tous les cas (idempotent : lock-wake.sh a pu le faire avant).
"$ECRANS" on

# Rendu par lock-wake.sh ? (le fichier a déjà disparu) sinon on restaure ici.
if [[ -e "$F" ]]; then
    S=$(cat "$F" 2>/dev/null); rm -f "$F"
    [[ "$S" =~ ^[0-9]+$ ]] && brightnessctl -d "$BACKLIGHT" s "$S" >/dev/null 2>&1
fi
