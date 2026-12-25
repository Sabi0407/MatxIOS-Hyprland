#!/bin/sh
# spotify-visible.sh — affiche « true » si une fenêtre Spotify est à l'écran (bureau affiché ou scratchpad ouvert), sinon « false ».
jq -n --argjson m "$(hyprctl -j monitors)" --argjson c "$(hyprctl -j clients)" \
    '([$m[] | .activeWorkspace.id, (.specialWorkspace.id // 0)] | map(select(. != 0))) as $seen
     | any($c[]; (.class | ascii_downcase | test("^(spotify|com\\.spotify\\.client)$")) and (.workspace.id as $w | $seen | index($w) != null))'
