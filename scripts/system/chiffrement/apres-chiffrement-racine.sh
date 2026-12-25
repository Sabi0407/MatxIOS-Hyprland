#!/usr/bin/env bash
# apres-chiffrement-racine.sh — après le premier démarrage chiffré : vérifie que /, /home et la swap sont chiffrés,
# retire le script de /boot et refait les copies des en-têtes LUKS sur SCoffre (celui de /home a changé : nouvelle clé).
set -u
R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; B=$'\e[1m'; N=$'\e[0m'
stop() { echo; echo "${R}${B}ARRÊT : $*${N}"; exit 1; }
ok()   { echo "${G}✓ $*${N}"; }
info() { echo; echo "${B}== $*${N}"; }
S=/run/media/your-user/s

info "Vérification"
lsblk -o NAME,TYPE,FSTYPE,MOUNTPOINTS /dev/nvme0n1
[ "$(findmnt -no SOURCE /)" = /dev/mapper/racine ] || stop "/ n'est pas sur /dev/mapper/racine : le chiffrement de / n'est pas actif"
[ "$(findmnt -no SOURCE /home)" = /dev/mapper/home ] || stop "/home n'est pas sur /dev/mapper/home"
swapon --show=NAME --noheadings | grep -q '^/dev/dm-' || stop "la swap n'est pas chiffrée"
ok "/, /home et la swap sont chiffrés"
[ -f /etc/systemd/coredump.conf.d/off.conf ] && ok "vidages mémoire coupés" || echo "   ${Y}vidages mémoire encore actifs (étape 1 du script de préparation)${N}"

info "Retirer le script de /boot"
for sc in chiffrer-racine.sh image-racine.sh; do [ -f "/boot/$sc" ] && sudo rm "/boot/$sc"; done; ok "scripts retirés de /boot"

info "Copies des en-têtes sur SCoffre"
mountpoint -q "$S" || stop "SCoffre n'est pas ouverte : ouvre-la puis relance ce script"
sudo cryptsetup luksHeaderBackup /dev/nvme0n1p2 --header-backup-file "$S/luks-header-racine.img.new" \
  && sudo mv -f "$S/luks-header-racine.img.new" "$S/luks-header-racine.img" || stop "copie de l'en-tête de / impossible"
sudo cryptsetup luksHeaderBackup /dev/nvme0n1p4 --header-backup-file "$S/luks-header-home.img.new" \
  && sudo mv -f "$S/luks-header-home.img.new" "$S/luks-header-home.img" || stop "copie de l'en-tête de /home impossible"
ok "luks-header-racine.img et luks-header-home.img à jour sur SCoffre"

info "Terminé"
[ -f "$S/racine-avant-chiffrement.img" ] && echo "Dans quelques jours, si tout va bien : sudo rm $S/racine-avant-chiffrement.img"
