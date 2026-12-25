#!/usr/bin/env bash
# caches.sh — caches par application (Réglages › MAJ › Nettoyage).
#   caches.sh list         JSON [{"id","octets","ouvert"}]
#   caches.sh clear <id>   vide le cache (refus avec le code 2 si l'application est ouverte)
#   caches.sh clear tout   vide tous les caches des applications fermées
# Seuls des fichiers que l'application sait retélécharger ou refaire sont effacés.
set -u
shopt -s nullglob

CACHE="${XDG_CACHE_HOME:-$HOME/.cache}"
CONF="$HOME/.config"
TG="$HOME/.local/share/TelegramDesktop/tdata"
IDS=(spotify brave firefox telegram obsidian divers plantages)

dossiers() {
    case "$1" in
        spotify)   D=("$CACHE/spotify") ;;
        brave)     D=("$CACHE/BraveSoftware" "$CONF"/BraveSoftware/*/*/"Service Worker/CacheStorage") ;;
        firefox)   D=("$CACHE/mozilla") ;;
        telegram)  D=("$TG"/user_data*/cache "$TG"/user_data*/media_cache) ;;
        obsidian)  D=("$CONF/obsidian/Cache" "$CONF/obsidian/Code Cache" "$CONF/obsidian/GPUCache") ;;
        divers)    D=("$CACHE/thumbnails" "$CACHE/yay" "$CONF/VSCodium/CachedExtensionVSIXs" "$CONF/vesktop/sessionData/Cache") ;;
        plantages) D=(/var/lib/systemd/coredump) ;;
        *) return 1 ;;
    esac
}

ouvert() {
    case "$1" in
        spotify)  pgrep -x spotify >/dev/null ;;
        brave)    pgrep -x brave >/dev/null || pgrep -x brave-origin >/dev/null ;;
        firefox)  pgrep -x firefox >/dev/null ;;
        telegram) pgrep -x Telegram >/dev/null ;;
        obsidian) pgrep -x obsidian >/dev/null || pgrep -f 'obsidian/app\.asar' >/dev/null ;;
        *) return 1 ;;
    esac
}

case "${1:-}" in
    list)
        sortie=""
        for id in "${IDS[@]}"; do
            dossiers "$id"
            octets=0
            for d in "${D[@]}"; do
                [ -d "$d" ] || continue
                n="$(du -sb "$d" 2>/dev/null | cut -f1)"
                octets=$((octets + ${n:-0}))
            done
            if ouvert "$id"; then o=true; else o=false; fi
            sortie+="{\"id\":\"$id\",\"octets\":$octets,\"ouvert\":$o},"
        done
        printf '[%s]\n' "${sortie%,}"
        ;;
    clear)
        if [ "${2:-}" = tout ]; then
            for id in "${IDS[@]}"; do
                [ "$id" = plantages ] && continue
                "$0" clear "$id" || true      # application ouverte : sautée
            done
            # En dernier : demande un mot de passe, les autres sont déjà vidés même s'il est refusé.
            exec "$0" clear plantages
        fi
        dossiers "${2:-}" || { echo "inconnu : ${2:-}" >&2; exit 1; }
        ouvert "$2" && exit 2
        # Rapports de plantage : dossier système, mot de passe demandé dans l'île.
        [ "$2" = plantages ] && exec pkexec /usr/bin/find /var/lib/systemd/coredump -type f -delete
        for d in "${D[@]}"; do
            [ -d "$d" ] && find "$d" -mindepth 1 -delete 2>/dev/null
        done
        exit 0
        ;;
    *)
        echo "usage : caches.sh list | clear <id>" >&2
        exit 1
        ;;
esac
