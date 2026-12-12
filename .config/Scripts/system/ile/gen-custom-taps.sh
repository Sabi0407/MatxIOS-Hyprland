#!/bin/bash
# gen-custom-taps.sh — écrit hypr/configs/runtime/custom-taps.lua depuis le flag customTaps
# (JSON [{id, mods, key}], géré dans Réglages › Raccourcis › Multi-appuis) puis recharge Hyprland si le fichier change.
set -u
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
OUT="$HOME/.config/hypr/configs/runtime/custom-taps.lua"
new=$(mktemp)
{
    echo "-- Généré par gen-custom-taps.sh (Réglages › Raccourcis › Multi-appuis) : ne pas éditer."
    jq -r '(.customTaps // "[]") | fromjson | .[]
        | select((.id // "") | test("^c[0-9]+$"))
        | select((.key // "") | test("^[A-Za-z0-9_]+$"))
        | select((.mods // "") | test("^[A-Z]+( \\+ [A-Z]+)*$"))
        | "hl.bind(\"\(.mods) + \(.key)\", hl.dsp.exec_cmd(\"~/.config/Scripts/system/ile/multi-tap.sh \(.id)\"))"' "$FLAGS" 2>/dev/null
} > "$new"
if ! cmp -s "$new" "$OUT" 2>/dev/null; then
    mv -f "$new" "$OUT"
    hyprctl reload >/dev/null 2>&1
else
    rm -f "$new"
fi
