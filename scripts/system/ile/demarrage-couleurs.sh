#!/usr/bin/env bash
# demarrage-couleurs.sh — à lancer en sudo : donne à l'écran de connexion (ly) et à l'animation de démarrage (plymouth) la couleur
# d'accent du fond d'écran du moment. Originaux gardés en .avant-couleurs ; reconstruit l'initramfs (plymouth y est embarqué).
set -euo pipefail

[ "$(id -u)" = 0 ] || { echo "À lancer avec sudo." >&2; exit 1; }
maison="$(getent passwd "${SUDO_USER:?lancer avec sudo depuis ta session}" | cut -d: -f6)"
accent="$(jq -r '.primary // empty' "$maison/.cache/dynamique-island/colors.json")"
[[ "$accent" =~ ^#[0-9a-fA-F]{6}$ ]] || { echo "Couleur d'accent introuvable." >&2; exit 1; }
hex="${accent#\#}"

ly=/etc/ly/config.ini
ply=/usr/share/plymouth/themes/hyprland-mac-style/hyprland-mac-style.plymouth

garder() { [ -e "$1.avant-couleurs" ] || cp -p "$1" "$1.avant-couleurs"; }

garder "$ly"
sed -i -E "s|^border_fg = .*|border_fg = 0x00$hex|" "$ly"
echo "Écran de connexion : bordure $accent"

garder "$ply"
sed -i -E "s|^ProgressBarForegroundColor=.*|ProgressBarForegroundColor=0x$hex|" "$ply"
echo "Démarrage : barre de progression $accent (reconstruction de l'initramfs…)"
mkinitcpio -P
