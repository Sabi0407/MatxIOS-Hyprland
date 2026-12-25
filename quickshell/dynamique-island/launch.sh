#!/usr/bin/env sh
# Launch Dynamique-island with jemalloc decay settings. Quickshell links jemalloc; by
# default the allocator keeps freed pages around, so resident memory rides at
# the session's peak instead of the live working set. Turning decay on returns
# unused pages to the OS as the shell churns, which keeps RSS near the live
# working set. This script resolves its own location, so it works from any
# install path (just point your autostart at it).
# Pas de bandeau « Reloaded / Reload failed » de Quickshell à chaque modification du code (les erreurs restent dans `qs log`).
export QS_NO_RELOAD_POPUP=1
export MALLOC_CONF="background_thread:true,dirty_decay_ms:100,muzzy_decay_ms:100"
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)

# Surveillances du presse-papier (wl-paste --watch) restées d'une île
# précédente tuée : rattachées à init (PPID 1), elles s'accumulaient à chaque
# redémarrage. On les arrête avant de relancer.
# Même fuite pour les autres surveillances de l'île (inotifywait, dbus-monitor --system, nmcli monitor) : ~23 orphelins de chaque
# s'étaient accumulés au fil des redémarrages. Seuls les processus de l'utilisateur, déjà rattachés à init, sont arrêtés.
ps -u "$(id -u)" -o pid=,ppid=,args= 2>/dev/null \
  | awk '$2 == 1 && (/wl-paste --(type (text|image) --)?watch (sh|echo)/ || /inotifywait -m -q/ || /dbus-monitor --system/ || /nmcli monitor/) {print $1}' \
  | xargs -r kill 2>/dev/null

# Fichiers d'état (flags.json…) : vérifiés avant le démarrage, instantanés tournants, restauration si corrompus.
[ -x "$HOME/.config/Scripts/system/ile/config-guard.sh" ] && timeout 10 "$HOME/.config/Scripts/system/ile/config-guard.sh" 2>/dev/null

if command -v quickshell >/dev/null 2>&1; then
  exec quickshell --config "$DIR" "$@"
elif command -v qs >/dev/null 2>&1; then
  exec qs -c "$DIR" "$@"
fi

echo "launch.sh: quickshell not found in PATH" >&2
exit 127