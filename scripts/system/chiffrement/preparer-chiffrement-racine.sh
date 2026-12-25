#!/usr/bin/env bash
# preparer-chiffrement-racine.sh — tout ce qui se fait sur le PC AVANT de chiffrer / (voir chiffrer-racine.sh) :
# vidages mémoire coupés, sauvegardes, script déposé sur /boot, installeur Arch téléchargé et vérifié, clé USB écrite.
# La clé USB n'est écrite qu'après avoir tapé son nom ; SCoffre, your-user, le disque Toshiba et le disque du PC sont refusés.
#   --essai   montre les étapes sans rien lancer
set -u

ICI="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
ISO_DIR="$HOME/Téléchargements/arch-iso"
MIROIR="https://geo.mirror.pkgbuild.com/iso/latest"
# Disques à ne jamais écrire (numéros de série) : SCoffre, Toshiba, your-user, disque du PC.
PROTEGES="03029319120325013354 Y746SGMZS E0D55E1F394CE961890F1E9F 241548A826B9"
ESSAI=0; [ "${1:-}" = --essai ] && ESSAI=1

R=$'\e[31m'; G=$'\e[32m'; Y=$'\e[33m'; B=$'\e[1m'; N=$'\e[0m'
stop() { echo; echo "${R}${B}ARRÊT : $*${N}"; exit 1; }
ok()   { echo "${G}✓ $*${N}"; }
info() { echo; echo "${B}== $*${N}   ($(date +%H:%M:%S))"; }
lance() {
  echo "   ${Y}$*${N}"
  [ "$ESSAI" -eq 1 ] && return 0
  read -r -p "   Entrée pour lancer… " _ </dev/tty
  "$@" || stop "« $* » a échoué"
}
oui() { [ "$ESSAI" -eq 1 ] && return 0; local r; read -r -p "   $1 [O/n] " r </dev/tty; case "$r" in [nN]*) return 1 ;; *) return 0 ;; esac; }

info "Étape 1/5 · Couper les vidages mémoire (le journal reste complet)"
if [ -f /etc/systemd/coredump.conf.d/off.conf ]; then
  ok "déjà coupés"
else
  lance sudo mkdir -p /etc/systemd/coredump.conf.d
  lance sudo sh -c 'printf "[Coredump]\nStorage=none\nProcessSizeMax=0\n" > /etc/systemd/coredump.conf.d/off.conf'
fi
lance sudo sh -c 'rm -f /var/lib/systemd/coredump/*'
ok "vidages mémoire coupés et effacés"

info "Étape 2/5 · Sauvegardes"
if mountpoint -q /run/media/your-user/s; then
  if oui "Copier le home sur SCoffre (savehome) ?"; then
    lance rsync -aHAX --info=progress2 --exclude=vmware --exclude=.cache --exclude=Téléchargements --exclude=.local/share/Trash \
      --exclude=.rustup --exclude=.npm --exclude=aur --exclude=.local/share/pnpm "$HOME/" /run/media/your-user/s/sauvegarde-home/
  fi
else
  echo "   ${Y}SCoffre n'est pas ouverte : home non copié (ouvre-la puis relance si tu veux cette copie).${N}"
fi
if mountpoint -q /run/media/your-user/your-user; then
  oui "Lancer saveusb (config, /etc, coffres sur your-user) ?" && lance env BACKUP_SKIP_START_CONFIRM=1 "$HOME/.config/Scripts/system/sauvegarde/backup-usb.sh"
else
  echo "   ${Y}your-user n'est pas ouverte : saveusb sauté.${N}"
fi

info "Étape 3/5 · Déposer les scripts sur /boot (image seule, et chiffrement)"
for sc in image-racine.sh chiffrer-racine.sh; do
  [ -f "$ICI/$sc" ] || stop "$sc introuvable dans $ICI"
  bash -n "$ICI/$sc" || stop "$sc a une erreur de syntaxe"
  lance sudo install -m 700 "$ICI/$sc" "/boot/$sc"
done
ok "/boot/image-racine.sh et /boot/chiffrer-racine.sh à jour"

info "Étape 4/5 · Installeur Arch : téléchargement et vérification"
lance mkdir -p "$ISO_DIR"
if [ "$ESSAI" -eq 0 ] && [ -f "$ISO_DIR/archlinux-x86_64.iso" ] && (cd "$ISO_DIR" && sha256sum -c sha256sums.txt --ignore-missing --quiet 2>/dev/null); then
  ok "déjà téléchargé et vérifié"
else
  lance curl -L --fail -o "$ISO_DIR/sha256sums.txt" "$MIROIR/sha256sums.txt"
  lance curl -L --fail -C - -o "$ISO_DIR/archlinux-x86_64.iso" "$MIROIR/archlinux-x86_64.iso"
  [ "$ESSAI" -eq 1 ] || (cd "$ISO_DIR" && sha256sum -c sha256sums.txt --ignore-missing) || stop "empreinte fausse : fichier abîmé, supprime-le et relance"
  ok "installeur vérifié (empreinte officielle)"
fi

info "Étape 5/5 · Écrire la clé USB Arch"
if ! oui "Écrire la clé USB ici (non = déjà faite, par exemple avec Rufus en mode Image DD) ?"; then
  ok "clé USB faite à part : étape sautée"
else
# Clés USB branchées, sauf les disques protégés (lecture JSON : une colonne vide ne décale rien).
mapfile -t candidats < <(lsblk -dbJ -o NAME,SERIAL,TRAN,SIZE,MODEL 2>/dev/null | PROTEGES="$PROTEGES" python3 -c '
import json, os, sys
prot = os.environ["PROTEGES"].split()
for d in json.load(sys.stdin)["blockdevices"]:
    if d.get("tran") != "usb" or (d.get("serial") or "") in prot:
        continue
    print("%s|%s|%s" % (d["name"], d.get("size") or 0, (d.get("model") or "").strip()))
')
if [ "${#candidats[@]}" -eq 0 ]; then
  [ "$ESSAI" -eq 1 ] && { echo "   (essai : aucune clé USB libre branchée en ce moment)"; } || stop "aucune clé USB libre branchée (SCoffre, your-user et Toshiba sont exclues)"
else
  echo "   Clés USB libres :"
  for c in "${candidats[@]}"; do IFS='|' read -r n t m <<<"$c"; printf '     %s  %s Go  %s\n' "$n" "$((t / 1000000000))" "$m"; done
  if [ "$ESSAI" -eq 0 ]; then
    read -r -p "   ${B}Tape le nom de la clé à EFFACER (ex. sdd) :${N} " cible </dev/tty
    ok_cible=0; for c in "${candidats[@]}"; do [ "${c%%|*}" = "$cible" ] && ok_cible=1; done
    [ "$ok_cible" -eq 1 ] || stop "« $cible » n'est pas dans la liste : rien n'est écrit"
    taille=$(lsblk -dbno SIZE "/dev/$cible")
    [ "$taille" -ge 2000000000 ] && [ "$taille" -le 300000000000 ] || stop "taille inattendue pour une clé USB : rien n'est écrit"
    for p in $(lsblk -lno NAME "/dev/$cible" | tail -n +2); do mountpoint -q "$(findmnt -rno TARGET "/dev/$p" 2>/dev/null)" 2>/dev/null && udisksctl unmount -b "/dev/$p" >/dev/null 2>&1; done
    oui "Tout effacer sur /dev/$cible et y écrire l'installeur Arch ?" || stop "annulé : rien n'est écrit"
    lance sudo dd if="$ISO_DIR/archlinux-x86_64.iso" of="/dev/$cible" bs=4M status=progress oflag=sync conv=fsync
    taille_iso=$(stat -c %s "$ISO_DIR/archlinux-x86_64.iso")
    echo "   Relecture de la clé…"
    sudo cmp -n "$taille_iso" "$ISO_DIR/archlinux-x86_64.iso" "/dev/$cible" || stop "la clé ne correspond pas à l'installeur : réessaie avec une autre clé"
    ok "clé USB Arch prête et relue"
  fi
fi
fi

info "Prêt"
cat <<TXT
Garde SCoffre et le chargeur branchés. Puis :
  1. Éteins le PC, rallume en appuyant plusieurs fois sur Échap, choisis la clé USB.
  2. Clavier en QWERTY : tape  loqdkeys fr  (q au lieu de a), Entrée.
  3. mount /dev/nvme0n1p1 /mnt
  4. bash /mnt/image-racine.sh      (image de sauvegarde seule)
     ou bash /mnt/chiffrer-racine.sh  (image puis chiffrement)
Après le redémarrage : bash ~/.config/Scripts/system/chiffrement/apres-chiffrement-racine.sh
TXT
