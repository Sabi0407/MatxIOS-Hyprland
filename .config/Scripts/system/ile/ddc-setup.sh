#!/usr/bin/env bash
# ddc-setup.sh — prépare le réglage de la luminosité de l'écran externe par DDC/CI (à lancer UNE FOIS, avec sudo).
#   sudo ~/.config/Scripts/system/ile/ddc-setup.sh
# Installe ddcutil, charge le module i2c-dev (au démarrage aussi) et ajoute l'utilisateur au groupe i2c. Ensuite : se reconnecter.
set -eu
[ "$(id -u)" -eq 0 ] || { echo "À lancer avec sudo."; exit 1; }
USER_NAME="${SUDO_USER:-your-user}"
pacman -S --needed --noconfirm ddcutil
printf 'i2c-dev\n' > /etc/modules-load.d/i2c-dev.conf
modprobe i2c-dev
getent group i2c >/dev/null || groupadd i2c
usermod -aG i2c "$USER_NAME"
echo "OK : déconnecte-toi puis reconnecte-toi ; test avec « ddcutil detect » (écran externe branché)."
