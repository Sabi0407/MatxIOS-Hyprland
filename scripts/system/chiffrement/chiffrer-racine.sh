#!/usr/bin/env bash
# chiffrer-racine.sh — chiffre / (nvme0n1p2) sur place avec LUKS2, depuis la clé USB Arch (jamais depuis le système installé).
# Une seule phrase au démarrage : / s'ouvre dans l'initramfs (hook encrypt, clavier fr-latin1, écran Plymouth), puis /home
# s'ouvre seul avec /etc/cryptsetup-keys.d/home.key (rangée sur / chiffré ; sa phrase actuelle reste valable en secours).
# Chaque commande est affichée et attend Entrée ; arrêt à la première erreur ; relancé après une coupure, il reprend.
#   Depuis la clé USB Arch :  loqdkeys fr (= loadkeys fr en QWERTY)  ·  mount /dev/nvme0n1p1 /mnt  ·  bash /mnt/chiffrer-racine.sh
#   Avant : preparer-chiffrement-racine.sh (PC) ; après : apres-chiffrement-racine.sh (PC).
#   --essai   montre les étapes sans rien lancer (utilisable sur le système installé)
set -u

DISQUE=/dev/nvme0n1
BOOT=/dev/nvme0n1p1;  BOOT_UUID=3454-62CD
RACINE=/dev/nvme0n1p2; RACINE_UUID=4a7817d3-b45d-485e-bd89-9e4f415efb86
HOME_P=/dev/nvme0n1p4; HOME_LUKS=aedb5a9d-9043-4328-a315-acc29c7a28c7
TAILLE_REDUITE=55G
M=/mnt/racine
# Image de sécurité de / (étape 0) : sur SCoffre (clé USB chiffrée), jamais sur un disque en clair.
SCOFFRE=/dev/disk/by-uuid/4d100c52-719e-48ca-ad94-3e60f3eaac6f
S=/mnt/scoffre
IMAGE="$S/racine-avant-chiffrement.img"
CLE_HOME="$M/etc/cryptsetup-keys.d/home.key"
ESSAI=0; [ "${1:-}" = --essai ] && ESSAI=1

R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; B=$'\e[1m'; N=$'\e[0m'
stop() { echo; echo "${R}${B}ARRÊT : $*${N}"; echo "${R}Ne redémarre pas. Prends cet écran en photo.${N}"; exit 1; }
ok()   { echo "${G}✓ $*${N}"; }
info() { echo; echo "${B}== $*${N}   ($(date +%H:%M:%S))"; }
lance() {
  echo "   ${Y}$*${N}"
  [ "$ESSAI" -eq 1 ] && return 0
  read -r -p "   Entrée pour lancer… " _ </dev/tty
  "$@"; local rc=$?
  case " 0 ${OKCODES:-} " in *" $rc "*) return 0 ;; esac
  stop "« $* » a échoué (code $rc)"
}
PHRASE=""
demande_phrase() {
  [ "$ESSAI" -eq 1 ] && { echo "   (essai : phrase demandée ici, en clair)"; return 0; }
  local p r
  while :; do
    echo
    read -r -p "   Phrase du démarrage (elle s'affiche) : " p </dev/tty
    if [ "${#p}" -lt 8 ]; then echo "   ${R}Au moins 8 caractères.${N}"; continue; fi
    if printf '%s' "$p" | LC_ALL=C grep -q '[^ -~]'; then echo "   ${R}Pas d'accent ni de caractère spécial (é, à, ç, €…).${N}"; continue; fi
    echo "   Tu as tapé : ${B}${p}${N}"
    read -r -p "   C'est bien ça ? [o/N] " r </dev/tty
    case "$r" in [oO]*) PHRASE="$p"; clear; ok "phrase enregistrée en mémoire (écran effacé)"; return 0 ;; esac
  done
}
lance_phrase() {
  echo "   ${Y}$* --key-file=-   (phrase fournie par le script)${N}"
  [ "$ESSAI" -eq 1 ] && return 0
  read -r -p "   Entrée pour lancer… " _ </dev/tty
  printf '%s' "$PHRASE" | "$@" --key-file=-; local rc=$?
  [ "$rc" -eq 0 ] || stop "« $* » a échoué (code $rc)"
}
remplace() {   # fichier ancien nouveau : remplace une chaîne exacte, vérifie qu'elle a bien disparu
  local f="$1" a="$2" n="$3"
  python3 - "$f" "$a" "$n" <<'PY' || return 1
import sys
f, a, n = sys.argv[1:4]
s = open(f).read()
if a not in s: sys.exit(1)
open(f, "w").write(s.replace(a, n))
PY
}
etat_racine() {
  if cryptsetup isLuks "$RACINE" 2>/dev/null; then
    if cryptsetup luksDump "$RACINE" 2>/dev/null | grep -qi 'reencrypt'; then echo reprise; else echo chiffre; fi
  elif [ "$(blkid -s TYPE -o value "$RACINE" 2>/dev/null)" = ext4 ] && [ "$(blkid -s UUID -o value "$RACINE" 2>/dev/null)" = "$RACINE_UUID" ]; then
    echo clair
  else
    echo inconnu
  fi
}

# Copie de soi dans /root puis relance : la partition /boot d'où le script est lu sera montée ailleurs ensuite.
if [ "$ESSAI" -eq 0 ] && [ "$(readlink -f "$0")" != /root/chiffrer-racine.sh ]; then
  cp -f "$0" /root/chiffrer-racine.sh && exec bash /root/chiffrer-racine.sh "$@"
fi

# ---------- Vérifications ----------
info "Vérifications"
[ "$ESSAI" -eq 1 ] || [ "$EUID" -eq 0 ] || stop "à lancer en root depuis la clé USB Arch"
if [ "$ESSAI" -eq 0 ]; then
  src="$(findmnt -no SOURCE / 2>/dev/null)"
  case "$src" in /dev/nvme0n1p2|/dev/mapper/*) stop "lancé depuis le système installé : démarre d'abord sur la clé USB Arch" ;; esac
  loadkeys fr-latin1 2>/dev/null && ok "clavier AZERTY (fr-latin1)"
  for mp in $(findmnt -rno TARGET -S "$BOOT" 2>/dev/null); do umount "$mp" 2>/dev/null; done
fi
[ -b "$RACINE" ] && [ -b "$BOOT" ] && [ -b "$HOME_P" ] || stop "partitions de $DISQUE introuvables"
for a in /sys/class/power_supply/A*/online; do [ -r "$a" ] && [ "$(cat "$a")" = 0 ] && stop "chargeur débranché"; done
ok "chargeur branché"
[ "$ESSAI" -eq 1 ] || [ "$(blkid -s UUID -o value "$BOOT")" = "$BOOT_UUID" ] || stop "$BOOT n'est pas le /boot attendu ($BOOT_UUID)"
[ "$ESSAI" -eq 1 ] || [ "$(blkid -s UUID -o value "$HOME_P")" = "$HOME_LUKS" ] || stop "$HOME_P n'est pas le /home chiffré attendu"
[ "$ESSAI" -eq 1 ] || ! findmnt -rno SOURCE | grep -qx "$RACINE" || stop "$RACINE est monté : ce n'est pas l'environnement de la clé USB"
ETAT="$(etat_racine)"
if [ "$ETAT" = inconnu ]; then [ "$ESSAI" -eq 1 ] && ETAT=clair || stop "$RACINE n'est ni la racine attendue (ext4 $RACINE_UUID) ni une partition chiffrée"; fi
ok "racine ($RACINE) : $ETAT"

# ---------- Image de sécurité ----------
# Copie des blocs utilisés de / (e2image) sur SCoffre, vérifiée par e2fsck : retour exact à l'état d'avant si besoin
# (voir la note du vault, « Dépannage »). Seulement tant que / est encore en clair.
if [ "$ETAT" = clair ]; then
  info "Étape 0/7 · Image de sécurité de / sur SCoffre (retour en arrière possible)"
  faire=o
  [ "$ESSAI" -eq 1 ] || read -r -p "   Faire l'image (environ 15 min, conseillé) ? [O/n] " faire </dev/tty
  case "${faire:-o}" in
    [nN]*) ok "image sautée" ;;
    *)
      [ "$ESSAI" -eq 1 ] || [ -b "$SCOFFRE" ] || stop "SCoffre n'est pas branchée : branche-la (port USB 3 si possible) puis relance"
      if [ ! -e /dev/mapper/scoffre ]; then
        echo "   ${B}Phrase de SCoffre (masquée).${N}"
        lance cryptsetup open "$SCOFFRE" scoffre
      fi
      findmnt -rno SOURCE "$S" >/dev/null 2>&1 || { lance mkdir -p "$S"; lance mount /dev/mapper/scoffre "$S"; }
      if [ "$ESSAI" -eq 0 ]; then
        bs=$(dumpe2fs -h "$RACINE" 2>/dev/null | awk -F: '/^Block size/ {gsub(/ /, "", $2); print $2}')
        tot=$(dumpe2fs -h "$RACINE" 2>/dev/null | awk -F: '/^Block count/ {gsub(/ /, "", $2); print $2}')
        lib=$(dumpe2fs -h "$RACINE" 2>/dev/null | awk -F: '/^Free blocks/ {gsub(/ /, "", $2); print $2}')
        besoin=$(( (tot - lib) * bs + 2 * 1024 * 1024 * 1024 ))
        dispo=$(df --output=avail -B1 "$S" | tail -1)
        [ "$dispo" -gt "$besoin" ] || stop "pas assez de place sur SCoffre ($((besoin / 1024 / 1024 / 1024)) Go nécessaires)"
        ok "place sur SCoffre : $((dispo / 1024 / 1024 / 1024)) Go libres, $((besoin / 1024 / 1024 / 1024)) Go nécessaires"
      fi
      if [ "$ESSAI" -eq 0 ] && [ -s "$IMAGE" ]; then
        ok "image déjà présente (gardée) : ${IMAGE##*/}"
      else
        lance e2image -ra -p "$RACINE" "$IMAGE"
      fi
      echo "   ${B}Vérification de l'image comme un vrai disque (lecture seule).${N}"
      lance e2fsck -fn "$IMAGE"
      lance sync
      lance umount "$S"
      lance cryptsetup close scoffre
      ok "image vérifiée : racine-avant-chiffrement.img sur SCoffre"
      ;;
  esac
fi

# ---------- Chiffrement ----------
case "$ETAT" in
  clair)
    info "Étape 1/7 · Vérifier et réduire le système de fichiers"
    OKCODES=1 lance e2fsck -f -C 0 "$RACINE"
    lance resize2fs -p "$RACINE" "$TAILLE_REDUITE"
    info "Étape 2/7 · Chiffrer sur place (ne pas interrompre)"
    echo "   ${B}Choisis la phrase du démarrage : solide, et notée ailleurs que sur ce PC.${N}"
    echo "   ${B}Elle peut être la même que celle de /home.${N}"
    demande_phrase
    lance_phrase cryptsetup reencrypt --encrypt --type luks2 --reduce-device-size 32M "$RACINE"
    ;;
  reprise)
    info "Étape 2/7 · Reprendre le chiffrement interrompu"
    echo "   ${B}Retape la phrase choisie au premier passage.${N}"
    demande_phrase
    lance_phrase cryptsetup reencrypt --resume-only "$RACINE"
    ;;
  chiffre)
    info "Étapes 1-2/7 · Déjà chiffrée"; ok "rien à refaire"
    ;;
esac
[ "$ESSAI" -eq 1 ] || [ "$(etat_racine)" = chiffre ] || stop "le chiffrement n'est pas terminé"
LUKS_UUID="$( [ "$ESSAI" -eq 1 ] && echo '<uuid-luks>' || cryptsetup luksUUID "$RACINE")"

info "Étape 3/7 · Ouvrir, vérifier, ré-agrandir, monter"
if [ ! -e /dev/mapper/racine ]; then
  if [ -n "$PHRASE" ]; then lance_phrase cryptsetup open "$RACINE" racine; else lance cryptsetup open "$RACINE" racine; fi
fi
if ! findmnt -rno SOURCE "$M" >/dev/null 2>&1; then
  OKCODES=1 lance e2fsck -f -C 0 /dev/mapper/racine
  lance resize2fs -p /dev/mapper/racine
  lance mkdir -p "$M"
  lance mount /dev/mapper/racine "$M"
fi
findmnt -rno SOURCE "$M/boot" >/dev/null 2>&1 || lance mount "$BOOT" "$M/boot"
[ "$ESSAI" -eq 1 ] || [ -f "$M/etc/fstab" ] || stop "$M ne ressemble pas à la racine du PC (pas de etc/fstab)"
ok "racine montée sur $M, /boot sur $M/boot"

# ---------- Clé automatique de /home ----------
info "Étape 4/7 · Clé automatique de /home (une seule phrase au démarrage)"
if [ "$ESSAI" -eq 0 ] && [ -s "$CLE_HOME" ] && cryptsetup open --test-passphrase --key-file "$CLE_HOME" "$HOME_P" 2>/dev/null; then
  ok "clé déjà en place et acceptée par /home"
else
  lance mkdir -p "$M/etc/cryptsetup-keys.d"
  lance chmod 700 "$M/etc/cryptsetup-keys.d"
  [ -s "$CLE_HOME" ] && [ "$ESSAI" -eq 0 ] || lance dd if=/dev/urandom of="$CLE_HOME" bs=64 count=1 status=none
  lance chmod 400 "$CLE_HOME"
  echo "   ${B}Ajout de la clé à /home : il faut une phrase actuelle de /home.${N}"
  if [ "$ESSAI" -eq 0 ] && [ -n "$PHRASE" ] && printf '%s' "$PHRASE" | cryptsetup open --test-passphrase --key-file=- "$HOME_P" 2>/dev/null; then
    ok "la phrase de / ouvre aussi /home : elle sert à ajouter la clé"
    lance_phrase cryptsetup luksAddKey "$HOME_P" "$CLE_HOME"
  else
    echo "   ${B}Tape la phrase de /home (masquée).${N}"
    lance cryptsetup luksAddKey "$HOME_P" "$CLE_HOME"
  fi
  [ "$ESSAI" -eq 1 ] || cryptsetup open --test-passphrase --key-file "$CLE_HOME" "$HOME_P" || stop "la clé n'ouvre pas /home"
  ok "/home s'ouvrira seul (crypttab : « none » = /etc/cryptsetup-keys.d/home.key, cherchée automatiquement)"
fi

# ---------- Démarrage ----------
info "Étape 5/7 · Initramfs : ouvrir / au démarrage (hook encrypt, après keymap et block)"
[ "$ESSAI" -eq 1 ] || cp -n "$M/etc/mkinitcpio.conf" "$M/etc/mkinitcpio.conf.avant-chiffrement"
if grep -Eq '^HOOKS=.*\bencrypt\b' "$M/etc/mkinitcpio.conf" 2>/dev/null; then
  ok "hook encrypt déjà présent"
else
  lance sed -i '/^HOOKS=/ s/ block filesystems / block encrypt filesystems /' "$M/etc/mkinitcpio.conf"
  [ "$ESSAI" -eq 1 ] || grep -Eq '^HOOKS=.*keymap.*block encrypt filesystems' "$M/etc/mkinitcpio.conf" || stop "HOOKS inattendu dans mkinitcpio.conf"
fi
[ "$ESSAI" -eq 1 ] || grep -E '^HOOKS' "$M/etc/mkinitcpio.conf"

info "Étape 6/7 · Entrées de démarrage (arch.conf, arch-fallback.conf)"
for e in "$M"/boot/loader/entries/arch.conf "$M"/boot/loader/entries/arch-fallback.conf; do
  [ "$ESSAI" -eq 1 ] || [ -f "$e" ] || stop "$e introuvable"
  [ "$ESSAI" -eq 1 ] || cp -n "$e" "$e.avant-chiffrement"
  if [ "$ESSAI" -eq 0 ] && grep -q 'cryptdevice=' "$e"; then ok "${e##*/} : déjà prête"; continue; fi
  # allow-discards : le TRIM hebdomadaire (fstrim) atteint le SSD, sinon il ralentit avec le temps.
  lance remplace "$e" "root=UUID=$RACINE_UUID" "cryptdevice=UUID=$LUKS_UUID:racine:allow-discards root=/dev/mapper/racine"
done
[ "$ESSAI" -eq 1 ] || grep -h '^options' "$M"/boot/loader/entries/arch.conf

info "Étape 7/7 · Régénérer l'initramfs et vérifier"
lance arch-chroot "$M" mkinitcpio -P
if [ "$ESSAI" -eq 0 ]; then
  contenu="$(arch-chroot "$M" lsinitcpio /boot/initramfs-linux-lts.img 2>/dev/null)"
  printf '%s\n' "$contenu" | grep -q 'hooks/encrypt' || stop "le hook encrypt n'est pas dans l'initramfs"
  printf '%s\n' "$contenu" | grep -q 'cryptsetup' || stop "cryptsetup n'est pas dans l'initramfs"
  printf '%s\n' "$contenu" | grep -Eq 'keymap|loadkeys' || stop "le clavier AZERTY n'est pas dans l'initramfs"
  ok "initramfs : encrypt, cryptsetup et clavier AZERTY présents"
fi

PHRASE=""
info "Terminé"
echo "Copies d'avant : mkinitcpio.conf.avant-chiffrement, entries/*.avant-chiffrement (sur la racine et /boot)."
echo "Au démarrage : la phrase de / (écran Plymouth), puis /home s'ouvre seul."
[ "$ESSAI" -eq 1 ] && exit 0
read -r -p "Entrée pour tout démonter et redémarrer (Ctrl+C pour rester ici)… " _ </dev/tty
umount -R "$M" && cryptsetup close racine
reboot
