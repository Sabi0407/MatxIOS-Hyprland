#!/bin/bash
# generate-ui-style-files.sh — fichiers de style dépendant de Flags.uiStyle (material | classic = « par défaut ») :
#   ~/.config/gtk-3.0/gtk-style.css, ~/.config/gtk-4.0/gtk-style.css  (importés par gtk.css : GTK 3/4, Thunar)
set -euo pipefail
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
style="$(jq -r '.uiStyle // "material"' "$FLAGS" 2>/dev/null || echo material)"
GTKCSS_OLD="$(md5sum "$HOME/.config/gtk-3.0/gtk-style.css" 2>/dev/null | cut -d" " -f1)"
# Fond de l'île (même couleur / même opacité pour kitty et Thunar) : island-surface.py.
read -r ISL_HEX ISL_A _ < <(python3 "$(dirname "${BASH_SOURCE[0]}")/island-surface.py" 2>/dev/null || echo "#111319 0.42")
ISL_RGB="$((16#${ISL_HEX:1:2})), $((16#${ISL_HEX:3:2})), $((16#${ISL_HEX:5:2}))"

if [[ "$style" == "classic" ]]; then
for d in gtk-3.0 gtk-4.0; do echo "/* Style par défaut : aucune surcharge. */" > "$HOME/.config/$d/gtk-style.css"; done
# (les variantes :backdrop évitent que la règle globale « window:backdrop » de gtk.css rende Thunar noir sans focus)
# Verre liquide : Thunar translucide (fond propre à l'appli, texte net ; opacité Hyprland à 1 via glass-preset.sh).
if [[ "$(jq -r 'if .glassEffect == false then "off" else "on" end' "$FLAGS" 2>/dev/null)" == "on" ]]; then
cat > "$HOME/.config/gtk-3.0/gtk-style.css" <<T
/* Verre liquide (généré par generate-ui-style-files.sh) : Thunar translucide, fond = fond de l'île. */
window.thunar, window.thunar.background,
window.thunar:backdrop, window.thunar.background:backdrop { background-color: rgba($ISL_RGB, $ISL_A); }
window.thunar toolbar, window.thunar statusbar, window.thunar notebook > header { background-color: rgba(255, 255, 255, 0.04); }
window.thunar .sidebar, window.thunar .sidebar .view { background-color: rgba(255, 255, 255, 0.03); }
window.thunar .view, window.thunar iconview, window.thunar scrolledwindow, window.thunar paned { background-color: transparent; }
T
fi
else
read -r -d '' CSS <<'T' || true
/* Style Material : surfaces unies, formes arrondies, ombres douces (généré par generate-ui-style-files.sh). */
button {
    border-radius: 999px; border: none; box-shadow: none; background-image: none;
    background-color: alpha(@theme_fg_color, 0.08); padding: 4px 16px; min-height: 32px;
}
button:hover { background-color: alpha(@theme_fg_color, 0.14); }
button:active, button:checked { background-color: alpha(@theme_fg_color, 0.2); }
button.suggested-action, button.default {
    background-color: @theme_selected_bg_color; color: @theme_selected_fg_color;
}
button.flat, headerbar button, toolbar button { background-color: transparent; }
button.flat:hover, headerbar button:hover, toolbar button:hover { background-color: alpha(@theme_fg_color, 0.1); }
entry, spinbutton, .search, searchentry {
    border-radius: 14px; border: none; box-shadow: none; min-height: 36px;
    background-image: none; background-color: alpha(@theme_fg_color, 0.07);
}
entry:focus-within, spinbutton:focus-within { box-shadow: inset 0 0 0 2px @theme_selected_bg_color; }
frame, .frame, scrolledwindow, viewport { border: none; box-shadow: none; }
headerbar, .titlebar { box-shadow: none; border-bottom: none; }
menu, .menu, .context-menu, popover, popover.background, popover > contents {
    border-radius: 16px; border: none; box-shadow: 0 6px 20px alpha(black, 0.35);
}
menuitem, modelbutton { border-radius: 10px; }
list row, listview row, row { border-radius: 12px; }
tooltip, tooltip.background { border-radius: 12px; border: none; box-shadow: 0 4px 14px alpha(black, 0.3); }
scrollbar slider { border-radius: 999px; }
switch { border-radius: 999px; border: none; box-shadow: none; }
switch slider { border-radius: 999px; }
progressbar trough, progressbar progress, scale trough, scale highlight { border-radius: 999px; }
tab, notebook > header > tabs > tab { border-radius: 12px; border: none; }
/* Thunar : fond = fond de l'île (surface Material) */
window.thunar, window.thunar.background,
window.thunar:backdrop, window.thunar.background:backdrop { background-color: ISL_HEX_PLACEHOLDER; }
window.thunar .view, window.thunar iconview, window.thunar scrolledwindow, window.thunar paned { background-color: transparent; }
window.thunar .sidebar, window.thunar .sidebar .view { background-color: alpha(@theme_fg_color, 0.04); }
window.thunar toolbar, .thunar toolbar { background-color: transparent; border: none; }
.thunar .sidebar row, .thunar placessidebar row { border-radius: 12px; }
.thunar .path-bar button, .thunar pathbar button { border-radius: 999px; }
T
CSS="${CSS//ISL_HEX_PLACEHOLDER/$ISL_HEX}"
for d in gtk-3.0 gtk-4.0; do printf '%s\n' "$CSS" > "$HOME/.config/$d/gtk-style.css"; done
fi
# GTK ne relit pas son CSS dans un processus déjà lancé : si le style de Thunar a changé, on relance son démon.
if [[ "$(md5sum "$HOME/.config/gtk-3.0/gtk-style.css" 2>/dev/null | cut -d" " -f1)" != "$GTKCSS_OLD" ]]; then
    ( "$HOME/.config/Scripts/system/fichiers/thunar-reload.sh" >/dev/null 2>&1 & )
fi
echo "[ui-style-files] style=$style"
