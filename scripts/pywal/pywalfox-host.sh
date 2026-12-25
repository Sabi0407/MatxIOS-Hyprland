#!/usr/bin/env bash
# Hôte natif Pywalfox (lancé par Firefox via ~/.mozilla/native-messaging-hosts/pywalfox.json).
# Pywalfox lit ses couleurs dans $XDG_CACHE_HOME/wal/colors.json : on le pointe sur ~/.cache/pywalfox-island, où
# update-pywalfox.sh écrit la palette de l'île (accent matugen, fond, texte). Il ne lit donc plus le cache wal du terminal
# (rouge/vert/bleu ANSI), ce qui laissait les dossiers de favoris et les icônes de Firefox figés sur une teinte verte.
export XDG_CACHE_HOME="$HOME/.cache/pywalfox-island"
mkdir -p "$XDG_CACHE_HOME/wal"
# Premier lancement : pas encore de palette de l'île → on la génère (sinon Pywalfox n'aurait rien à lire).
[ -s "$XDG_CACHE_HOME/wal/colors.json" ] || "$HOME/.config/Scripts/pywal/update-pywalfox.sh" >/dev/null 2>&1 || true
# Mode cours : le profil perso est verrouillé, et Pywalfox y créait son dossier « chrome » puis plantait (« Connection error »).
# On lui donne un dossier de profils qui ne contient que le profil Cours.
if [ "$(cat /var/lib/cours/state 2>/dev/null)" = on ]; then
    CP="$HOME/.cache/pywalfox-cours-profiles"; mkdir -p "$CP" "$HOME/.mozilla/firefox-cours/chrome"
    printf '[Profile0]\nName=Cours\nIsRelative=0\nPath=%s\nDefault=1\n\n[General]\nVersion=2\n' "$HOME/.mozilla/firefox-cours" > "$CP/profiles.ini"
    exec pywalfox start --profile-path "$CP"
fi
exec /usr/lib/python3.14/site-packages/pywalfox/bin/main.sh "$@"
