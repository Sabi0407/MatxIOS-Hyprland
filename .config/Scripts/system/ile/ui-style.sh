#!/bin/bash
# ui-style.sh material|classic — applique le style d'interface hors Quickshell :
# opacité des fenêtres (Hyprland), bordures, kitty, uosc (mpv), btop,
# yazi, zathura. La partie Quickshell se règle seule via Flags.uiStyle (l'île la relit).
set -uo pipefail
style="${1:-material}"
[[ "$style" == "material" || "$style" == "classic" ]] || { echo "usage: $0 material|classic" >&2; exit 2; }
PY="$HOME/.config/Scripts/pywal"
RULES="$HOME/.config/hypr/configs/windowrules.lua"
UOSC="$HOME/.config/mpv/script-opts/uosc.conf"

# Quickshell : s'assure que le flag est bien posé (appel en ligne de commande).
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
[[ -f "$FLAGS" ]] && command -v jq >/dev/null && [[ "$(jq -r '.uiStyle // empty' "$FLAGS")" != "$style" ]] && { tmp="$(mktemp)"; jq --arg s "$style" '.uiStyle=$s' "$FLAGS" >"$tmp" && cat "$tmp" >"$FLAGS"; rm -f "$tmp"; }

if [[ "$style" == "material" ]]; then
    dim='1 1'; radius=16; tborder=0; menu=1; sub=0.7; tip=1; curtain=0.6; csize=32; tl=1
    btheme=material; zath=1; osdfont="Adwaita Sans"
else
    dim='0.78 0.78'; radius=14; tborder=1; menu=0.94; sub=0.5; tip=0.94; curtain=0.75; csize=30; tl=0.85
    btheme=Default; zath=0; osdfont="Adwaita Sans"
fi

# Verre liquide : transparence et flou du style Glass (le verre « par défaut » d'origine a été supprimé le 14/11/2026).
if [[ "$style" == "classic" ]]; then
    "$HOME/.config/Scripts/system/ile/glass-preset.sh" liquid quiet >/dev/null 2>&1
fi
# Hyprland : opacité des fenêtres d'apps secondaires. En passant à Material on mémorise l'opacité
# choisie pour le style par défaut, et on la rétablit au retour.
DIMSAVE="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/dim-default"
cur="$(sed -n -E 's|^local DIM +\= \"([0-9. ]+)\".*|\1|p' "$RULES" | head -1)"
if [[ "$style" == "material" ]]; then
    [[ -n "$cur" && "$cur" != "1 1" ]] && echo "$cur" > "$DIMSAVE"
else
    [[ -n "$cur" ]] && dim="$cur"
fi
sed -i -E "s|^local DIM( +)= \"[0-9. ]+\"|local DIM\1= \"$dim\"|" "$RULES"
# Opacités du terminal et du navigateur/PDF : opaques en Material (aucun cas isolé translucide), valeurs
# d'origine rétablies en Glass (mémorisées avant le passage en Material, sinon défauts).
for entry in "TERM:0.95 0.95" "WEB:0.95 0.95" "BROWSER:0.85 0.80"; do
    var="${entry%%:*}"; defv="${entry#*:}"
    save="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/${var,,}-default"
    curv="$(sed -n -E "s|^local $var +\= \"([0-9. ]+)\".*|\1|p" "$RULES" | head -1)"
    if [[ "$style" == "material" ]]; then
        [[ -n "$curv" && "$curv" != "1 1" ]] && echo "$curv" > "$save"
        newv="1 1"
    else
        newv="$(cat "$save" 2>/dev/null || echo "$defv")"
    fi
    sed -i -E "s|^local $var( +)= \"[0-9. ]+\"|local $var\1= \"$newv\"|" "$RULES"
done
# mpv / uosc
sed -i -E "s|^border_radius=.*|border_radius=$radius|; s|^text_border=.*|text_border=$tborder|; s|^controls_size=.*|controls_size=$csize|" "$UOSC"
# Volume uosc : piste Material (pilule + poignée) en Material, barre uosc d'origine en Glass.
grep -q '^volume_style=' "$UOSC" || echo 'volume_style=classic' >> "$UOSC"
sed -i -E "s|^volume_style=.*|volume_style=$([[ "$style" == material ]] && echo material || echo glass)|" "$UOSC"
sed -i -E "s|^timeline_style=.*|timeline_style=$([[ "$style" == material ]] && echo material || echo glass)|" "$UOSC"
# Boutons ronds, entrées de menu en pilule, entrée active « tonale » (patch local d'uosc) : Material seulement.
grep -q '^material_ui=' "$UOSC" || echo 'material_ui=no' >> "$UOSC"
sed -i -E "s|^material_ui=.*|material_ui=$([[ "$style" == material ]] && echo yes || echo no)|" "$UOSC"
grep -q '^menu_item_height=' "$UOSC" || echo 'menu_item_height=36' >> "$UOSC"
sed -i -E "s|^menu_item_height=.*|menu_item_height=$([[ "$style" == material ]] && echo 40 || echo 36)|" "$UOSC"
"$PY/generate-mpv-colors.sh" >/dev/null 2>&1
sed -i -E "s|menu=[0-9.]+,submenu=[0-9.]+,title=1,tooltip=[0-9.]+|menu=$menu,submenu=$sub,title=1,tooltip=$tip|; /^opacity=/ s|curtain=[0-9.]+$|curtain=$curtain|; s|timeline=[0-9.]+,position|timeline=$tl,position|" "$UOSC"
sed -i "s|^osd-font=.*|osd-font=$osdfont|" "$HOME/.config/mpv/mpv.conf"
# btop / yazi / zathura
sed -i "s|^color_theme = .*|color_theme = \"$btheme\"|" "$HOME/.config/btop/btop.conf" 2>/dev/null
if [[ "$style" == "material" ]]; then
    rm -f "$HOME/.config/yazi/theme.toml.material"
    "$PY/generate-material-apps.sh" >/dev/null 2>&1
else
    [[ -f "$HOME/.config/yazi/theme.toml" ]] && mv -f "$HOME/.config/yazi/theme.toml" "$HOME/.config/yazi/theme.toml.material"
fi
zr="$HOME/.config/zathura/zathurarc"
if [[ -f "$zr" ]]; then
    sed -i '/^#\? *include colors$/d' "$zr"
    [[ "$zath" == 1 ]] && echo 'include colors' >>"$zr" || echo '# include colors' >>"$zr"
fi
# Générateurs dépendants du style : bordures Hyprland, kitty
"$PY/generate-hyprland-colors.sh" >/dev/null 2>&1
"$PY/generate-kitty-colors.sh" >/dev/null 2>&1
"$PY/generate-ui-style-files.sh" >/dev/null 2>&1
hyprctl reload >/dev/null 2>&1

if [[ "$style" == "material" ]]; then
    notify-send -a "Style" -i preferences-desktop-theme-symbolic "Style Material"
else
    if [[ -f "$FLAGS" ]] && [[ "$(jq -r 'if .glassEffect == false then "off" else "on" end' "$FLAGS" 2>/dev/null)" == "off" ]]; then gl="Verre liquide désactivé"; else gl="Verre liquide activé"; fi
    notify-send -a "Style" -i preferences-desktop-theme-symbolic "Style Glass" "$gl"
fi
