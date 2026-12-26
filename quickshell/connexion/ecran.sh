#!/bin/bash
# Lancé par hyprland.lua au démarrage du Hyprland de l'écran de connexion : affiche l'écran Quickshell, puis ferme ce Hyprland.
# Le code de sortie de Quickshell est noté pour lancer.sh (0 = session lancée ; sinon plantage, compté pour l'écran de secours).
#
# Sortie rapide après une connexion réussie : Hyprland est arrêté net (SIGKILL) au lieu de quitter proprement. En quittant
# proprement, il éteint l'écran interne et la console le rallume aussitôt : la dalle OLED se coupe puis se rallume (~1,5 s
# mesurées le 26/12/2026) avant que la session puisse s'ouvrir. Arrêté net, l'écran reste allumé sur la dernière image et la
# session reprend l'affichage sans changement de mode complet. start-hyprland est arrêté d'abord, sinon il relancerait
# Hyprland en le croyant planté. Seulement pour l'utilisateur greeter : un banc d'essai lancé sous un autre compte quitte
# proprement. CONNEXION_SORTIE_PROPRE=1 force la sortie propre.
ici=$(dirname "$(readlink -f "$0")")
qs -p "$ici"
rc=$?
echo "$rc" > "$XDG_RUNTIME_DIR/connexion-qs.rc"

if [[ $rc == 0 && $(id -un) == greeter && -z ${CONNEXION_SORTIE_PROPRE:-} && -n ${HYPRLAND_INSTANCE_SIGNATURE:-} ]]; then
    pid=$(head -n 1 "$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/hyprland.lock" 2>/dev/null)
    if [[ $pid =~ ^[0-9]+$ ]]; then
        parent=$(ps -o ppid= -p "$pid" 2>/dev/null | tr -d ' ')
        [[ -n $parent && $(ps -o comm= -p "$parent" 2>/dev/null) == start-hyprland ]] && kill -KILL "$parent"
        kill -KILL "$pid" 2>/dev/null && exit 0
    fi
fi
hyprctl dispatch "hl.dsp.exit()"
