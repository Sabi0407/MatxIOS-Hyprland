#!/usr/bin/env bash
# image-racine.sh — image de sauvegarde de / (nvme0n1p2) sur SCoffre, depuis la clé USB Arch. Ne chiffre RIEN.
# Copie seulement les blocs utilisés (e2image), vérifie l'image comme un vrai disque (e2fsck), referme SCoffre.
#   Depuis la clé USB Arch :  loqdkeys fr  ·  mount /dev/nvme0n1p1 /mnt  ·  bash /mnt/image-racine.sh
#   Restauration : voir la note « Chiffrer la racine (LUKS2 sur place) », section « Tout annuler ».
set -u
RACINE=/dev/nvme0n1p2; RACINE_UUID=4a7817d3-b45d-485e-bd89-9e4f415efb86
BOOT=/dev/nvme0n1p1
SCOFFRE=/dev/disk/by-uuid/4d100c52-719e-48ca-ad94-3e60f3eaac6f
S=/mnt/scoffre
IMAGE="$S/racine-avant-chiffrement.img"
R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; B=$'\e[1m'; N=$'\e[0m'
stop() { echo; echo "${R}${B}ARRÊT : $*${N}"; echo "${R}Prends cet écran en photo.${N}"; exit 1; }
ok()   { echo "${G}✓ $*${N}"; }
info() { echo; echo "${B}== $*${N}   ($(date +%H:%M:%S))"; }
lance() { echo "   ${Y}$*${N}"; read -r -p "   Entrée pour lancer… " _ </dev/tty; "$@" || stop "« $* » a échoué"; }

# Copie de soi dans /root, puis /boot démonté (il ne sert plus).
if [ "$(readlink -f "$0")" != /root/image-racine.sh ]; then cp -f "$0" /root/image-racine.sh && exec bash /root/image-racine.sh "$@"; fi

info "Vérifications"
[ "$EUID" -eq 0 ] || stop "à lancer en root depuis la clé USB Arch"
case "$(findmnt -no SOURCE /)" in /dev/nvme0n1p2|/dev/mapper/*) stop "lancé depuis le système installé : démarre d'abord sur la clé USB Arch" ;; esac
loadkeys fr-latin1 2>/dev/null
for mp in $(findmnt -rno TARGET -S "$BOOT" 2>/dev/null); do umount "$mp" 2>/dev/null; done
findmnt -rno SOURCE | grep -qx "$RACINE" && stop "$RACINE est monté"
[ "$(blkid -s TYPE -o value "$RACINE")" = ext4 ] && [ "$(blkid -s UUID -o value "$RACINE")" = "$RACINE_UUID" ] || stop "$RACINE n'est pas la racine en clair attendue (déjà chiffrée ?)"
[ -b "$SCOFFRE" ] || stop "SCoffre n'est pas branchée : branche-la (port USB 3 si possible) puis relance"
ok "racine en clair ($RACINE) et SCoffre trouvées"

info "Étape 1/3 · Ouvrir SCoffre"
if [ ! -e /dev/mapper/scoffre ]; then echo "   ${B}Phrase de SCoffre (masquée).${N}"; lance cryptsetup open "$SCOFFRE" scoffre; fi
findmnt -rno SOURCE "$S" >/dev/null 2>&1 || { mkdir -p "$S"; lance mount /dev/mapper/scoffre "$S"; }
bs=$(dumpe2fs -h "$RACINE" 2>/dev/null | awk -F: '/^Block size/ {gsub(/ /, "", $2); print $2}')
tot=$(dumpe2fs -h "$RACINE" 2>/dev/null | awk -F: '/^Block count/ {gsub(/ /, "", $2); print $2}')
lib=$(dumpe2fs -h "$RACINE" 2>/dev/null | awk -F: '/^Free blocks/ {gsub(/ /, "", $2); print $2}')
besoin=$(( (tot - lib) * bs + 2 * 1024 * 1024 * 1024 )); dispo=$(df --output=avail -B1 "$S" | tail -1)
[ "$dispo" -gt "$besoin" ] || stop "pas assez de place sur SCoffre ($((besoin / 1024 / 1024 / 1024)) Go nécessaires)"
ok "place : $((dispo / 1024 / 1024 / 1024)) Go libres, $((besoin / 1024 / 1024 / 1024)) Go nécessaires"

info "Étape 2/3 · Image de / (environ 15 min)"
if [ -s "$IMAGE" ]; then
  read -r -p "   Une image existe déjà : la remplacer ? [o/N] " r </dev/tty
  case "$r" in [oO]*) lance rm -f "$IMAGE" ;; *) ok "image existante gardée" ;; esac
fi
[ -s "$IMAGE" ] || lance e2image -ra -p "$RACINE" "$IMAGE"
echo "   ${B}Vérification de l'image comme un vrai disque (lecture seule).${N}"
lance e2fsck -fn "$IMAGE"

info "Étape 3/3 · Refermer SCoffre"
sync
lance umount "$S"
lance cryptsetup close scoffre
ok "image vérifiée : racine-avant-chiffrement.img sur SCoffre"

info "Terminé : rien d'autre n'a été modifié"
read -r -p "Entrée pour redémarrer (retire la clé USB Arch), Ctrl+C pour rester ici… " _ </dev/tty
reboot
