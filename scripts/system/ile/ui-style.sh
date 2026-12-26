#!/bin/bash
# ui-style.sh material|classic — applique le style d'interface hors Quickshell :
# opacité des fenêtres (Hyprland), bordures, kitty, uosc (mpv), btop,
# yazi, zathura. La partie Quickshell se règle seule via Flags.uiStyle (l'île la relit).
set -uo pipefail
style="${1:-material}"
[[ "$style" == "material" || "$style" == "classic" ]] || { echo "usage: $0 material|classic" >&2; exit 2; }
# Une seule bascule à la fois : deux lancements rapprochés se mélangeaient (Glass, plus lent, finissait après Material).
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/ui-style.lock"
flock -w 60 9 || exit 1
PY="$HOME/.config/Scripts/pywal"
RULES="$HOME/.config/hypr/configs/windowrules.lua"
UOSC="$HOME/.config/mpv/script-opts/uosc.conf"

# Quickshell : s'assure que le flag est bien posé (appel en ligne de commande).
FLAGS="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/flags.json"
[[ -f "$FLAGS" ]] && command -v jq >/dev/null && [[ "$(jq -r '.uiStyle // empty' "$FLAGS")" != "$style" ]] && { tmp="$(mktemp)"; jq --arg s "$style" '.uiStyle=$s' "$FLAGS" >"$tmp" && cat "$tmp" >"$FLAGS"; rm -f "$tmp"; }

if [[ "$style" == "material" ]]; then
    dim='1 1'; radius=16; tborder=0; menu=1; sub=0.7; tip=1; curtain=0.6; csize=32; tl=1
    btheme=material; osdfont="Roboto Flex"
else
    dim='0.78 0.78'; radius=14; tborder=1; menu=0.94; sub=0.5; tip=0.94; curtain=0.75; csize=30; tl=0.85
    btheme=material; osdfont="Inter Display"
fi

# Verre liquide : transparence et flou du style Glass (le verre « par défaut » d'origine a été supprimé le 14/11/2026).
if [[ "$style" == "classic" ]]; then
    "$HOME/.config/Scripts/system/ile/glass-preset.sh" liquid quiet >/dev/null 2>&1
else
    # Material : flou lisse d'origine (le givre est réservé au verre liquide).
    sed -i -E "s|^( +variant +)= \"[a-z_]+\",|\1= \"kawase\",|" "$HOME/.config/hypr/configs/look.lua"
    python3 "$HOME/.config/Scripts/quickshell/hypr-look-set.py" set-many blur_size=14 blur_passes=3 >/dev/null 2>&1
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
# Navigateurs et VSCodium : translucides en verre liquide seulement.
sed -i -E "s|^local CODEREAD( +)= \"[0-9. ]+\"|local CODEREAD\1= \"$([[ "$style" == material ]] && echo "1.0 1.0 1.0" || echo "0.80 0.80 1.0")\"|" "$RULES"
# Flou de l'île : insensible aux pixels de bord en Material (liseré orange), seuil d'origine en verre liquide.
sed -i -E "s|^local ILE_ALPHA( +)= [0-9.]+|local ILE_ALPHA\1= $([[ "$style" == material ]] && echo 0.99 || echo 0.3)|" "$RULES"
# Fenêtre sans focus assombrie en Material seulement : en verre, l'ombre s'ajoutait à la transparence (la bordure suffit).
sed -i -E "s|^( +dim_inactive +)= (true\|false),|\1= $([[ "$style" == material ]] && echo true || echo false),|" "$HOME/.config/hypr/configs/look.lua"
# Material façon Android (22/12/2026) : coins circulaires (rounding_power 2), fenêtres flottantes à 28 px (« extra-large »
# de Material 3), fond assombri à 32 % derrière les dialogues. La bordure de la fenêtre active reste dans les deux styles
# (demande de l'utilisateur : il en a besoin pour voir la fenêtre active). Les valeurs du verre liquide sont mémorisées au passage en Material et rétablies au retour.
style_val() {  # style_val NOM FICHIER AVANT APRÈS VALEUR_MATERIAL DÉFAUT_VERRE (AVANT / APRÈS : regex autour du nombre)
    local name="$1" file="$2" pre="$3" post="$4" mval="$5" gdef="$6" cur new
    local save="${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island/${name}-verre"
    cur="$(sed -n -E "s#^(${pre})([0-9.]+)(${post}).*#\2#p" "$file" | head -1)"
    if [[ "$style" == "material" ]]; then
        [[ -n "$cur" && "$cur" != "$mval" ]] && echo "$cur" > "$save"
        new="$mval"
    else
        new="$(cat "$save" 2>/dev/null || echo "$gdef")"
    fi
    sed -i -E "s#^(${pre})([0-9.]+)(${post})#\1${new}\3#" "$file"
}
LOOK="$HOME/.config/hypr/configs/look.lua"
style_val puissance-coins "$LOOK" ' +rounding_power += +' ',' 2.0 2.5
style_val voile-dialogues "$LOOK" ' +dim_around += +' ',' 0.32 0.45
style_val coins-flottants "$RULES" 'hl\.window_rule\(\{ name = "float-arrondi", match = \{ float = true \}, rounding = ' ' \}\)' 28 24
# Mouvement d'Hyprland selon le style (22/12/2026). Material : ressort amorti à 0,9 et courbes « emphasized » de Material 3 ;
# verre liquide : ressort à 0,8 (léger rebond façon Apple) et les courbes d'avant pour les fondus.
style_val ressort "$LOOK" 'hl\.curve\("ressort", \{ type = "spring", mass = [0-9.]+, stiffness = [0-9.]+, damping = ' ' \}\)' 27.78 24.69
if [[ "$style" == "material" ]]; then
    pts_in='{0.3,  0.0},  {0.8,  0.15}'; pts_out='{0.05, 0.7},  {0.1,  1.0} '
else
    pts_in='{0.55, 0.0},  {1.0,  1.0} '; pts_out='{0.23, 1.0},  {0.32, 1.0} '
fi
sed -i -E "s#^(hl\.curve\(\"smooth_in\", +\{ type = \"bezier\", points = \{ ).*( \} \}\))#\1${pts_in}\2#" "$LOOK"
sed -i -E "s#^(hl\.curve\(\"ease_out_quint\", +\{ type = \"bezier\", points = \{ ).*( \} \}\))#\1${pts_out}\2#" "$LOOK"
# Opacités du terminal et du PDF : opaques en Material (aucun cas isolé translucide), valeurs
# d'origine rétablies en Glass (mémorisées avant le passage en Material, sinon défauts).
for entry in "TERM:0.95 0.95" "WEB:0.95 0.95"; do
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
    # btop garde le thème de la palette, sans fond ; yazi reste aux couleurs du terminal.
    "$PY/generate-material-apps.sh" >/dev/null 2>&1
    [[ -f "$HOME/.config/yazi/theme.toml" ]] && mv -f "$HOME/.config/yazi/theme.toml" "$HOME/.config/yazi/theme.toml.material"
fi
# Générateurs dépendants du style : bordures Hyprland, kitty
"$PY/generate-hyprland-colors.sh" >/dev/null 2>&1
"$PY/generate-kitty-colors.sh" >/dev/null 2>&1
"$PY/generate-ui-style-files.sh" >/dev/null 2>&1
# Discord : son fond dépend aussi du style.
"$PY/walcord-sync.sh" >/dev/null 2>&1
# Spotify aussi (appliqué à sa prochaine ouverture, il n'est jamais redémarré).
"$PY/generate-spicetify-colors.sh" >/dev/null 2>&1
hyprctl reload >/dev/null 2>&1
# Curseur du style (après le rechargement).
"$HOME/.config/Scripts/system/appareils/apply-current-cursor.sh" "$style" >/dev/null 2>&1
# Police d'interface des applis (GTK, Qt, X11) : Roboto Flex en Material, Adwaita Sans en verre liquide.
"$HOME/.config/Scripts/system/ile/ui-fonts.sh" "$style" >/dev/null 2>&1
# Écran de connexion (greetd) : son style suit celui de l'île. Sans ça il gardait l'ancien jusqu'au prochain changement de fond
# (seul generate-hyprlock-colors.sh relançait la copie). En arrière-plan, comme là-bas.
if [ -w /var/lib/connexion ] && [ -x "$HOME/.config/quickshell/connexion/outils/synchro.sh" ]; then
    ( "$HOME/.config/quickshell/connexion/outils/synchro.sh" /var/lib/connexion >/dev/null 2>&1 & )
fi

if [[ "$style" == "material" ]]; then
    notify-send -a "Style" -i preferences-desktop-theme-symbolic "Style Material"
else
    if [[ -f "$FLAGS" ]] && [[ "$(jq -r 'if .glassEffect == false then "off" else "on" end' "$FLAGS" 2>/dev/null)" == "off" ]]; then gl="Verre liquide désactivé"; else gl="Verre liquide activé"; fi
    notify-send -a "Style" -i preferences-desktop-theme-symbolic "Style Glass" "$gl"
fi
