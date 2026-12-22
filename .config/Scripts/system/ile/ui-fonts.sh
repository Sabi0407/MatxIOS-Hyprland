#!/usr/bin/env bash
# ui-fonts.sh material|classic — police d'interface des applis selon le style (22/12/2026) : GTK 3/4 (gsettings et
# settings.ini), Qt (qt5ct / qt6ct) et applis X11 (xsettingsd) ; l'OSD de mpv est réglé par ui-style.sh. Material : Roboto Flex, comme Android ;
# verre liquide : Inter Display (équivalent libre de SF Pro, Apple). Police à chasse fixe inchangée (JetBrains Mono). Appelé par ui-style.sh.
set -u
style="${1:-material}"
if [[ "$style" == "material" ]]; then font="Roboto Flex"; else font="Inter Display"; fi
size=11

command -v gsettings >/dev/null && gsettings set org.gnome.desktop.interface font-name "$font $size"

for f in "$HOME/.config/gtk-3.0/settings.ini" "$HOME/.config/gtk-4.0/settings.ini"; do
    [[ -f "$f" ]] || continue
    if grep -q '^gtk-font-name=' "$f"; then
        sed -i "s|^gtk-font-name=.*|gtk-font-name=$font $size|" "$f"
    else
        sed -i "/^\[Settings\]/a gtk-font-name=$font $size" "$f"
    fi
done

# Qt : seule la police générale change (elle était en JetBrains Mono, une police à chasse fixe pour toute l'interface).
for f in "$HOME/.config/qt5ct/qt5ct.conf" "$HOME/.config/qt6ct/qt6ct.conf"; do
    [[ -f "$f" ]] && sed -i "s|^general=.*|general=\"$font,$size,-1,5,50,0,0,0,0,0\"|" "$f"
done

# Applis X11 : police, et icônes / curseur alignés sur GTK (il restait Papirus-Dark et le curseur Catppuccin).
xs="$HOME/.config/xsettingsd/xsettingsd.conf"
if [[ -f "$xs" ]]; then
    icons="$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'")"
    cursor="$(gsettings get org.gnome.desktop.interface cursor-theme 2>/dev/null | tr -d "'")"
    grep -q '^Gtk/FontName ' "$xs" && sed -i "s|^Gtk/FontName .*|Gtk/FontName \"$font $size\"|" "$xs" || echo "Gtk/FontName \"$font $size\"" >>"$xs"
    [[ -n "$icons" ]] && sed -i "s|^Net/IconThemeName .*|Net/IconThemeName \"$icons\"|" "$xs"
    [[ -n "$cursor" ]] && sed -i "s|^Gtk/CursorThemeName .*|Gtk/CursorThemeName \"$cursor\"|" "$xs"
    pkill -HUP -x xsettingsd 2>/dev/null || true
fi

exit 0
