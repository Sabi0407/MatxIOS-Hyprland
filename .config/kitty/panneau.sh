#!/bin/sh
# Ouvre ou ferme le petit terminal ancré en bas de l'onglet (Ctrl+Shift+Espace dans kitty).
m='var:panneau=bas and state:parent_active'
if kitten @ ls --match "$m" >/dev/null 2>&1; then
    kitten @ close-window --match "$m"
else
    kitten @ launch --type=tab-dock --dock-edge=bottom --dock-size=30% --cwd=current --var panneau=bas --env KITTY_PANNEAU=1 >/dev/null
fi
