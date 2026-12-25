#!/bin/bash
# Applique le curseur choisi dans Réglages › Apparence ; « selon le style » : Material = material_dark_cursors, Glass = macOS.
# Appelé au démarrage (autostart.lua), au branchement d'un écran, par ui-style.sh et par Réglages › Apparence.
# $1 (facultatif) = material|classic ; $2 (facultatif) = taille, sinon celle des Réglages (cursorSize), sinon 40.
# $3 (facultatif) = thème ou « auto », sinon celui des Réglages (cursorTheme).
set -euo pipefail

CURSOR_MATERIAL="material_dark_cursors"
CURSOR_GLASS="macOS"
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
style="${1:-}"
[[ -n "$style" ]] || style="$(jq -r '.uiStyle // "material"' "$FLAGS" 2>/dev/null || echo material)"
SIZE="${2:-}"
[[ -n "$SIZE" ]] || SIZE="$(jq -r '.cursorSize // 40' "$FLAGS" 2>/dev/null || echo 40)"
[[ "$SIZE" =~ ^[0-9]+$ ]] || SIZE=40
if [[ "$style" == "classic" ]]; then cursor="$CURSOR_GLASS"; else cursor="$CURSOR_MATERIAL"; fi
# Thème imposé dans les Réglages (s'il est toujours installé). Chaque style a son propre choix.
key=cursorTheme
[[ "$style" == "classic" ]] && key=cursorThemeGlass
theme="${3:-}"
[[ -n "$theme" ]] || theme="$(jq -r --arg k "$key" '.[$k] // ""' "$FLAGS" 2>/dev/null || true)"
if [[ -n "$theme" && "$theme" != "auto" ]] && [[ -d "$HOME/.local/share/icons/$theme/cursors" || -d "$HOME/.icons/$theme/cursors" ]]; then
    cursor="$theme"
fi

# Relu par configs/env.lua à chaque rechargement de Hyprland.
echo "$cursor $SIZE" > "$HOME/.cache/current-cursor"

hyprctl setcursor "$cursor" "$SIZE" >/dev/null 2>&1 || true
hyprctl setoption cursor inactive_timeout 0 >/dev/null 2>&1 || true
# Les applis lancées ensuite héritent du bon thème.
for v in HYPRCURSOR_THEME XCURSOR_THEME; do
    hyprctl eval "hl.env('$v', '$cursor')" >/dev/null 2>&1 || true
done
for v in HYPRCURSOR_SIZE XCURSOR_SIZE; do
    hyprctl eval "hl.env('$v', '$SIZE')" >/dev/null 2>&1 || true
done

if command -v gsettings >/dev/null 2>&1; then
    gsettings set org.gnome.desktop.interface cursor-theme "$cursor" >/dev/null 2>&1 || true
    gsettings set org.gnome.desktop.interface cursor-size "$SIZE" >/dev/null 2>&1 || true
fi

for f in "$HOME/.config/gtk-3.0/settings.ini" "$HOME/.config/gtk-4.0/settings.ini" "$HOME/.gtkrc-2.0"; do
    [[ -f "$f" ]] && sed -i "s/^gtk-cursor-theme-name=.*/gtk-cursor-theme-name=$cursor/; s/^gtk-cursor-theme-size=.*/gtk-cursor-theme-size=$SIZE/" "$f"
done
for f in "$HOME/.icons/default/index.theme" "$HOME/.local/share/icons/default/index.theme"; do
    [[ -f "$f" ]] && sed -i "s/^Inherits=.*/Inherits=$cursor/" "$f"
done
