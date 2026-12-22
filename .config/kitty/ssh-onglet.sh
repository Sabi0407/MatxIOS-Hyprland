#!/bin/sh
# Un onglet de la session homelab : connexion SSH, puis un shell local après la déconnexion.
TERM=xterm-256color ssh "$1"
exec "${SHELL:-zsh}"
