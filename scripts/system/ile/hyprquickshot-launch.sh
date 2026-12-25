#!/usr/bin/env bash
set -euo pipefail

config_path="${HYPRQUICKSHOT_QML_PATH:-$HOME/.config/quickshell/capture/HyprQuickShot.qml}"

if ! command -v quickshell >/dev/null 2>&1; then
    echo "quickshell introuvable." >&2
    exit 1
fi

# Evite le cas où une ancienne instance bloque le bind avec --no-duplicate.
quickshell kill -p "$config_path" >/dev/null 2>&1 || true
exec quickshell -p "$config_path" -n
