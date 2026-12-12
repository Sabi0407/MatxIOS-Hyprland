#!/bin/bash
# Script pour basculer entre les layouts Dwindle et Master

CURRENT_LAYOUT=$(hyprctl getoption general:layout | grep "^str:" | awk '{print $2}')

if [ "$CURRENT_LAYOUT" = "dwindle" ]; then
    # Passer à Master
    hyprctl keyword general:layout master
else
    # Passer à Dwindle
    hyprctl keyword general:layout dwindle
fi
