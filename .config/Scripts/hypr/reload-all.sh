#!/bin/bash
# Recharge Hyprland (Super+Ctrl+R) en vérifiant d'abord la syntaxe ; si le rechargement échoue, la dernière bonne
# configuration est remise (hypr-safe-reload.sh).
exec "$HOME/.config/Scripts/hypr/hypr-safe-reload.sh" reload
