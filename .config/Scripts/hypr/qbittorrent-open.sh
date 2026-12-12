#!/usr/bin/env bash
# qbittorrent-open.sh <fichier.torrent|magnet:...>...
# Gestionnaire des .torrent et liens magnet (qbittorrent-scratchpad.desktop) :
# transmet le torrent a qBittorrent puis affiche son scratchpad. Sans ca, la
# fenetre "Ajouter un torrent" s'ouvre dans special:qbittorrent, cache par la
# regle "silent" de windowrules.lua, et on ne la voit jamais.
set -u
SCRATCH="$HOME/.config/Scripts/hypr/scratchpad-comms.sh"
CLASS_RE='^(org\.qbittorrent\.qBittorrent|qBittorrent|qbittorrent)$'

qbt_window_count() {
  hyprctl -j clients 2>/dev/null \
    | jq --arg re "$CLASS_RE" '[.[]? | select((.class // "") | test($re))] | length' 2>/dev/null \
    || echo 0
}

before=$(qbt_window_count)

if pgrep -x qbittorrent >/dev/null 2>&1; then
  # Instance deja lancee (meme reduite dans le tray) : qbittorrent transmet
  # les arguments a celle-ci par son socket IPC puis rend la main.
  qbittorrent "$@" >/dev/null 2>&1
else
  setsid -f qbittorrent "$@" >/dev/null 2>&1
fi

# Attend la nouvelle fenetre (dialogue d'ajout, ou fenetre principale au
# premier lancement) avant d'afficher le scratchpad : montre trop tot, il
# serait vide et la fenetre arriverait ensuite dans un special deja cache.
for _ in $(seq 1 50); do
  [ "$(qbt_window_count)" -gt "$before" ] && break
  sleep 0.1
done

exec "$SCRATCH" reveal qbittorrent
