#!/bin/bash
# packettracer-auto.sh — installe Packet Tracer dès que son .deb (CiscoPacketTracer_<ver>_Ubuntu_64bit.deb, téléchargé sur
# NetAcad) est déposé dans ~/Applications/Packet Tracer/. Déclenché par packettracer-auto.path (systemd utilisateur).
#   trigger : appelé par systemd ; relance « run » dans la session graphique (Hyprland), sinon pkexec ne trouve pas l'agent
#             de mot de passe de l'île.
#   run     : attend la fin du téléchargement, met à jour la recette AUR (~/aur/packettracer), construit le paquet, l'installe
#             (mot de passe demandé par l'île), puis met les .deb et les anciens paquets à la corbeille et rafraîchit le dock.
set -u
DIR="$HOME/Applications/Packet Tracer"
AUR="$HOME/aur/packettracer"
SELF="$(realpath "$0")"
note() { notify-send -a "Packet Tracer" -i applications-science "Packet Tracer" "$1" 2>/dev/null; }

deb_found() { find "$DIR" -maxdepth 1 -type f -name 'CiscoPacketTracer_*_Ubuntu_64bit.deb' -printf '%T@ %p\n' 2>/dev/null | sort -n | tail -1 | cut -d' ' -f2-; }

if [ "${1:-}" = "trigger" ]; then
    [ -n "$(deb_found)" ] || exit 0
    hyprctl eval "hl.dispatch(hl.dsp.exec_cmd('$SELF run'))" >/dev/null 2>&1
    exit 0
fi

exec 8>"${XDG_RUNTIME_DIR:-/tmp}/packettracer-auto.lock"
flock -n 8 || exit 0
deb="$(deb_found)"
[ -n "$deb" ] || exit 0
name="${deb##*/}"

# Téléchargement fini : taille stable pendant 5 s.
prev=-1
for _ in $(seq 120); do
    size=$(stat -c %s "$deb" 2>/dev/null || echo 0)
    [ "$size" = "$prev" ] && [ "$size" -gt 100000000 ] && break
    prev=$size; sleep 5
done

note "Nouveau fichier : $name — préparation de l'installation…"
if ! git -C "$AUR" pull --ff-only -q 2>/dev/null; then note "Impossible de mettre à jour la recette AUR (~/aur/packettracer)"; exit 1; fi
want="$(grep -oE "local://[^')\"]+" "$AUR/PKGBUILD" | head -1 | sed 's|local://||')"
if [ "$want" != "$name" ]; then
    note "La recette AUR attend « ${want:-?} », pas « $name » : vérifie la version téléchargée (ou attends la mise à jour AUR)"
    exit 1
fi
command cp -f "$deb" "$AUR/$name"
note "Construction du paquet $(grep -m1 '^pkgver=' "$AUR/PKGBUILD" | cut -d= -f2)… (quelques minutes)"
# -c : makepkg efface src/ et pkg/ (~770 Mo) une fois le paquet construit (24/12/2026).
if ! (cd "$AUR" && makepkg -fc --noconfirm >/tmp/packettracer-build.log 2>&1); then
    note "Échec de la construction (journal : /tmp/packettracer-build.log)"; exit 1
fi
ver="$(cd "$AUR" && makepkg --packagelist 2>/dev/null | head -1)"
if [ ! -f "$ver" ]; then note "Paquet construit introuvable"; exit 1; fi
note "Installation : entre ton mot de passe dans l'île"
if ! pkexec pacman -U --noconfirm "$ver" >>/tmp/packettracer-build.log 2>&1; then
    note "Installation annulée ou échouée (journal : /tmp/packettracer-build.log) ; le .deb reste en place"; exit 1
fi
# Ménage : tous les .deb (dossier de dépôt et recette AUR) et les paquets construits, celui qu'on vient d'installer compris
# (~380 Mo chacun ; depuis le 24/12/2026), à la corbeille : la recette AUR ne garde que PKGBUILD et .git.
mapfile -t old < <(find "$DIR" "$AUR" "$AUR/src" -maxdepth 1 \( -name 'CiscoPacketTracer_*_Ubuntu_64bit.deb' -o -name 'packettracer-*.pkg.tar.zst' \) 2>/dev/null)
[ "${#old[@]}" -gt 0 ] && gio trash -f -- "${old[@]}"
"$HOME/.config/Scripts/system/ile/island-update.sh" check >/dev/null 2>&1 &
note "Packet Tracer $(pacman -Q packettracer 2>/dev/null | cut -d' ' -f2) installé ✓ — .deb et paquet construit mis à la corbeille"
