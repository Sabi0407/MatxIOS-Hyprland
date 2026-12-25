#!/usr/bin/env bash
set -uo pipefail
export LC_ALL=C

# Partitions locales pour le panneau Système de l'île : Home, Racine, Boot, et
# les volumes amovibles montés (clé chiffrée…). Sortie : JSON
# [{ key, label, mount, avail_gb, total_gb, pct }].
# Aucune lecture réseau : df sur des systèmes de fichiers locaux uniquement.

timeout 3 df -B1 --output=target,avail,size,pcent -x tmpfs -x devtmpfs -x efivarfs -x squashfs -x overlay -x fuse -x fuse.gvfsd-fuse -x cifs -x nfs 2>/dev/null \
  | tail -n +2 \
  | awk '
      function gb(b) { return sprintf("%.1f", b / 1073741824) }
      {
        t = $1; pct = $4; sub(/%/, "", pct)
        label = ""; key = ""
        if (t == "/home")      { key = "home"; label = "Home" }
        else if (t == "/")     { key = "root"; label = "Racine" }
        else if (t == "/boot") { key = "boot"; label = "Boot" }
        else if (t ~ /^\/run\/media\// || t ~ /^\/mnt\//) { n = split(t, p, "/"); key = "ext:" t; label = p[n] }
        else next
        printf "%s\t%s\t%s\t%s\t%s\t%s\n", key, label, t, gb($2), gb($3), pct
      }' \
  | jq -Rn '[inputs | split("\t") | { key: .[0], label: .[1], mount: .[2], avail_gb: (.[3]|tonumber), total_gb: (.[4]|tonumber), pct: (.[5]|tonumber) }]'
