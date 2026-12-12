#!/usr/bin/env bash
# mpv-reprendre.sh — rouvre la vidéo à reprendre (logique dans mpv-reprendre.py : jamais de vidéo au hasard).
exec python3 "$(dirname "$(readlink -f "$0")")/mpv-reprendre.py" "$@"
