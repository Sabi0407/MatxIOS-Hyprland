#!/usr/bin/env bash
# inhibit-appel.sh — pas d'extinction d'écran ni de verrouillage automatique pendant un appel.
# Un appel = une appli qui capte le microphone en ce moment (flux de capture PipeWire non en pause, source qui n'est pas un
# « .monitor »). Tant que c'est le cas, un inhibiteur systemd « idle » est tenu (hypridle le respecte) ; 20 s après la fin de
# la capture, il est relâché. Le partage d'écran est déjà géré par le mode présentation de l'île.
# Exclus : le filtre anti-bruit (« Micro anti-bruit ») et l'île elle-même (jauges de niveau).
# Lancé au démarrage par hypr/configs/autostart.lua ; un seul exemplaire (verrou flock).
set -u

PAUSE=5          # secondes entre deux vérifications
GRACE=20         # secondes avec micro inactif avant de relâcher l'inhibiteur
EXCLUS='quickshell|^qs$|pavucontrol|wireplumber|pipewire'

exec 9>"${XDG_RUNTIME_DIR:-/tmp}/inhibit-appel.lock"
flock -n 9 || exit 0

inhibiteur=""
inactif_depuis=-1

micro_actif() {
    local sources
    sources="$(pactl --format=json list sources 2>/dev/null)" || return 1
    pactl --format=json list source-outputs 2>/dev/null | jq -e --argjson src "$sources" --arg ex "$EXCLUS" '
        ($src | map(select(.name | endswith(".monitor")) | .index)) as $monitors
        | any(.[];
            (.corked | not)
            and ((.source | IN($monitors[])) | not)
            and ((.properties["media.name"] // "") != "Micro anti-bruit")
            and (((.properties["application.process.binary"] // "") | test($ex)) | not))' >/dev/null 2>&1
}

relacher() {
    if [[ -n "$inhibiteur" ]]; then
        pkill -P "$inhibiteur" 2>/dev/null     # le « sleep infinity » fils, sinon il resterait orphelin
        kill "$inhibiteur" 2>/dev/null
    fi
    inhibiteur=""
}
trap 'relacher; exit 0' INT TERM EXIT

while true; do
    if micro_actif; then
        inactif_depuis=-1
        if [[ -z "$inhibiteur" ]] || ! kill -0 "$inhibiteur" 2>/dev/null; then
            systemd-inhibit --what=idle --who="Appel" --why="Micro actif : écran gardé allumé" --mode=block sleep infinity &
            inhibiteur=$!
        fi
    elif [[ -n "$inhibiteur" ]]; then
        (( inactif_depuis < 0 )) && inactif_depuis=$SECONDS
        (( SECONDS - inactif_depuis >= GRACE )) && { relacher; inactif_depuis=-1; }
    fi
    sleep "$PAUSE"
done
