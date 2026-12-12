#!/bin/bash
# Script pour recharger tous les composants de l'environnement Hyprland

# Recharger Hyprland
echo "Rechargement de Hyprland..."
hyprctl reload

# Notification de confirmation
ICON_PATH="/usr/share/icons/Papirus/32x32/apps/system-restart.svg"
[ -f "$ICON_PATH" ] || ICON_PATH="system-restart"

echo "Tous les composants ont ete recharges avec succes"
