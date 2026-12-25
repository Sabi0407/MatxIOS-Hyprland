#!/bin/sh
# Lance l'écran de connexion (commande de /etc/greetd/config.toml et essai.toml). greetd branche la sortie sur le tty : on
# efface le texte resté du démarrage, et Hyprland écrit dans un journal du dossier d'exécution au lieu de la console
# (sinon son logo « Welcome to Hyprland! » et ses lignes DEBUG s'affichent avant l'écran et après la connexion).
ici=$(dirname "$(readlink -f "$0")")
journal=/dev/null
[ -n "${XDG_RUNTIME_DIR:-}" ] && [ -w "$XDG_RUNTIME_DIR" ] && journal="$XDG_RUNTIME_DIR/connexion.log"
printf '\033[2J\033[3J\033[H'
exec start-hyprland -- -c "$ici/hyprland.lua" >"$journal" 2>&1
