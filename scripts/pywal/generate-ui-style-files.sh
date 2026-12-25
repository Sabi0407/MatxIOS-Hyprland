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
# Verre liquide : fond de Thunar opaque à la teinte de l'île, la transparence vient d'Hyprland (comme VSCodium).
if [[ "$(jq -r 'if .glassEffect == false then "off" else "on" end' "$FLAGS" 2>/dev/null)" == "on" ]]; then
cat > "$HOME/.config/gtk-3.0/gtk-style.css" <<T
/* Verre liquide (généré par generate-ui-style-files.sh) : Thunar à la teinte de l'île. */
window.thunar, window.thunar.background,
window.thunar:backdrop, window.thunar.background:backdrop { background-color: rgb($ISL_RGB); }
window.thunar toolbar, window.thunar notebook > header { background-color: transparent; }
window.thunar .sidebar { background-color: rgba(255, 255, 255, 0.05); }
window.thunar .view, window.thunar iconview, window.thunar scrolledwindow, window.thunar paned { background-color: transparent; }
/* Barre d'état en pilule détachée des bords (23/12/2026) : verre un peu plus clair, contour discret. */
window.thunar statusbar { margin: 0 12px 10px 12px; padding: 1px 16px; min-height: 24px; border-radius: 999px; opacity: 1;
    background-color: rgba(255, 255, 255, 0.05); box-shadow: inset 0 0 0 1px alpha(@theme_fg_color, 0.08); color: alpha(@theme_fg_color, 0.72); }
/* Sélection aux couleurs de l'île (23/12/2026) : verre teinté d'accent et contour d'accent discret (pas de bord lumineux). */
window.thunar iconview:hover { background-color: alpha(@theme_fg_color, 0.06); border-radius: 16px; }
window.thunar iconview:selected, window.thunar iconview:selected:focus { background-color: alpha(@accent_color, 0.20);
    box-shadow: inset 0 0 0 1px alpha(@accent_color, 0.45); border-radius: 16px; color: @theme_fg_color; }
window.thunar treeview.view:hover { background-color: alpha(@theme_fg_color, 0.05); }
window.thunar treeview.view:selected, window.thunar treeview.view:selected:focus { background-color: alpha(@accent_color, 0.20); color: @theme_fg_color; }
/* Menus du clic droit en verre (le flou derrière vient d'Hyprland : decoration.blur.popups). */
window.background.popup { background-color: transparent; }
window.popup > menu, window.popup > menu.context-menu { background-color: rgba($ISL_RGB, $ISL_A); }
/* « Ouvrir » et « Enregistrer sous » : même verre que Thunar. « :not(:selected) » garde la sélection visible. */
dialog.background { background-color: rgba($ISL_RGB, $ISL_A); }
dialog.background filechooser, dialog.background filechooser box, dialog.background filechooser stack, dialog.background filechooser paned,
dialog.background filechooser scrolledwindow, dialog.background filechooser .view:not(:selected), dialog.background filechooser iconview:not(:selected),
dialog.background filechooser placessidebar, dialog.background filechooser placessidebar list, dialog.background .dialog-vbox,
dialog.background actionbar > revealer > box { background-color: transparent; background-image: none; }
dialog.background filechooser actionbar, dialog.background filechooser toolbar { background-color: rgba(255, 255, 255, 0.04); border: none; }
dialog.background headerbar { background-color: rgba($ISL_RGB, $ISL_A); background-image: none; border: none; box-shadow: none; }
dialog.background filechooser treeview.view header button { background-color: transparent; background-image: none; }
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
window.thunar .sidebar, window.thunar .sidebar .view { background-color: SIDEBAR_PLACEHOLDER; }
window.thunar toolbar, .thunar toolbar { background-color: transparent; border: none; }
.thunar .sidebar row, .thunar placessidebar row { border-radius: 12px; }
.thunar .path-bar button, .thunar pathbar button { border-radius: 999px; }
/* Barre d'état en pilule détachée des bords (23/12/2026) : surface tonale unie. */
window.thunar statusbar { margin: 0 12px 10px 12px; padding: 1px 16px; min-height: 24px; border-radius: 999px; opacity: 1;
    background-color: alpha(@theme_fg_color, 0.06); color: alpha(@theme_fg_color, 0.75); }
/* Sélection aux couleurs de l'île (23/12/2026) : conteneur d'accent uni, survol tonal. */
window.thunar iconview:hover { background-color: alpha(@accent_color, 0.10); border-radius: 16px; }
window.thunar iconview:selected, window.thunar iconview:selected:focus { background-color: alpha(@accent_color, 0.32); border-radius: 16px;
    color: @theme_fg_color; box-shadow: none; }
window.thunar treeview.view:hover { background-color: alpha(@accent_color, 0.08); }
window.thunar treeview.view:selected, window.thunar treeview.view:selected:focus { background-color: alpha(@accent_color, 0.30); color: @theme_fg_color; }
T
CSS="${CSS//ISL_HEX_PLACEHOLDER/$ISL_HEX}"
# Noir pur : la barre latérale de Thunar ne s'éclaircit pas non plus.
SIDEBAR_BG="alpha(@theme_fg_color, 0.04)"; [[ $ISL_HEX == "#000000" ]] && SIDEBAR_BG=transparent
CSS="${CSS//SIDEBAR_PLACEHOLDER/$SIDEBAR_BG}"
for d in gtk-3.0 gtk-4.0; do printf '%s\n' "$CSS" > "$HOME/.config/$d/gtk-style.css"; done
fi
# GTK ne relit pas son CSS dans un processus déjà lancé : si le style de Thunar a changé, on relance son démon.
if [[ "$(md5sum "$HOME/.config/gtk-3.0/gtk-style.css" 2>/dev/null | cut -d" " -f1)" != "$GTKCSS_OLD" ]]; then
    ( "$HOME/.config/Scripts/system/fichiers/thunar-reload.sh" >/dev/null 2>&1 & )
fi
# Firefox : même verre que Thunar sur sa barre (pris en compte à son prochain lancement).
"$(dirname "${BASH_SOURCE[0]}")/firefox-glass.sh" || true
echo "[ui-style-files] style=$style"
