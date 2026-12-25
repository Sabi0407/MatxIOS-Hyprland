#!/bin/bash
# firefox-glass.sh — Verre liquide pour Firefox : onglets, barre latérale et barre d'adresse en noir, comme Brave.
# En Material : barres au fond de l'île.
# Sans argument : tous les profils. Avec arguments : seulement ces dossiers de profil. Pris en compte au lancement de Firefox.
set -uo pipefail
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
style="$(jq -r '.uiStyle // "material"' "$FLAGS" 2>/dev/null || echo material)"
glass="$(jq -r 'if .glassEffect == false then "off" else "on" end' "$FLAGS" 2>/dev/null || echo on)"
# Noir pur, comme Brave : les deux navigateurs côte à côte doivent avoir le même fond.
RGB="0, 0, 0"
# La transparence vient d’Hyprland, sur toute la fenêtre, comme pour VSCodium : le fond de Firefox reste opaque.
A=1

if [[ "$style" == "classic" && "$glass" == "on" ]]; then
    CSS="/* Généré par firefox-glass.sh */
:root {
  background-color: rgba($RGB, $A) !important;
  --lwt-accent-color: transparent !important;
  --lwt-accent-color-inactive: transparent !important;
  --toolbox-bgcolor: transparent !important;
  --toolbox-bgcolor-inactive: transparent !important;
  --toolbar-bgcolor: transparent !important;
  --toolbar-field-background-color: rgba(255, 255, 255, 0.07) !important;
  --toolbar-field-focus-background-color: rgb($RGB) !important;
  --tab-selected-bgcolor: rgba(255, 255, 255, 0.11) !important;
  --chrome-content-separator-color: rgba(255, 255, 255, 0.08) !important;
  --sidebar-background-color: transparent !important;
}
body, #browser, #navigator-toolbox, #nav-bar, #TabsToolbar, #PersonalToolbar,
#sidebar-main, sidebar-main, #sidebar-box, #vertical-tabs {
  background: transparent !important;
}
#urlbar-background { background-color: var(--toolbar-field-background-color) !important; }
/* Liste de suggestions ouverte : opaque, pour rester lisible par-dessus la page. */
#urlbar[open] > #urlbar-background, #urlbar[open] .urlbar-background { background-color: rgb($RGB) !important; }"
else
    # Material : barres au même fond que l'île (noir pur avec « Noir profond »).
    read -r M _ < <(python3 "$(dirname "${BASH_SOURCE[0]}")/island-surface.py" 2>/dev/null || echo "#000000 1")
    CSS="/* Généré par firefox-glass.sh (Material) */
:root {
  --lwt-accent-color: $M !important;
  --lwt-accent-color-inactive: $M !important;
  --toolbox-bgcolor: $M !important;
  --toolbox-bgcolor-inactive: $M !important;
  --toolbar-bgcolor: $M !important;
  --toolbar-field-background-color: $M !important;
  --toolbar-field-focus-background-color: $M !important;
  --tab-selected-bgcolor: $M !important;
  --sidebar-background-color: $M !important;
}"
fi

LINE='@import url("verre-liquide.css");'
if [[ $# -gt 0 ]]; then profiles=("$@"); else profiles=("$HOME"/.mozilla/firefox/*/ "$HOME"/.mozilla/firefox-cours/ "$HOME"/.librewolf/*/); fi
for p in "${profiles[@]}"; do
    c="${p%/}/chrome"
    # Profil sans feuille de style, ou verrouillé par le mode cours : on passe.
    [[ -f "$c/userChrome.css" && -w "$c" && -w "$c/userChrome.css" ]] || continue
    printf '%s\n' "$CSS" > "$c/verre-liquide.css"
    grep -qxF "$LINE" "$c/userChrome.css" && continue
    # L'import doit suivre les autres @import, avant toute règle.
    new="$(awk -v l="$LINE" '{ a[NR] = $0 } /^@import/ { last = NR } END { if (!last) print l; for (i = 1; i <= NR; i++) { print a[i]; if (i == last) print l } }' "$c/userChrome.css")"
    printf '%s\n' "$new" > "$c/userChrome.css"
done
