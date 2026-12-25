#!/bin/bash
# maj-proton-pass.sh — met Proton Pass (paquet AUR proton-pass-bin) à la
# dernière version stable publiée par Proton, sans attendre le mainteneur AUR.
#
# Principe : on reprend la recette AUR (qui télécharge simplement le .deb
# officiel sur proton.me), on y met la version et l'empreinte SHA-512 que
# Proton publie dans son fichier version.json, puis makepkg télécharge,
# VÉRIFIE l'empreinte (refus si un seul octet diffère) et construit le paquet.
#
#   maj-proton-pass            met à jour si une version plus récente existe
#   maj-proton-pass --force    reconstruit même si la version est déjà à jour
set -euo pipefail

MANIFEST="https://proton.me/download/PassDesktop/linux/x64/version.json"
PKG="proton-pass-bin"
FORCE=0
[[ "${1:-}" == "--force" ]] && FORCE=1

B=$'\e[1m'; D=$'\e[2m'; G=$'\e[32m'; Y=$'\e[33m'; R=$'\e[31m'; C=$'\e[36m'; N=$'\e[0m'
step() { printf '\n%s==> %s%s\n' "$B$C" "$*" "$N"; }
info() { printf '    %s\n' "$*"; }
ok()   { printf '    %s✔ %s%s\n' "$G" "$*" "$N"; }
warn() { printf '    %s! %s%s\n' "$Y" "$*" "$N"; }
die()  { printf '\n%s✘ %s%s\n' "$R" "$*" "$N" >&2; exit 1; }

for c in curl python3 yay makepkg pacman; do
    command -v "$c" >/dev/null || die "Commande manquante : $c"
done

# ── 1. Version installée ────────────────────────────────────────────────
step "1/6 Version installée"
INSTALLED=$(pacman -Q "$PKG" 2>/dev/null | awk '{print $2}' | sed 's/-[0-9]*$//') || true
if [[ -n "$INSTALLED" ]]; then
    info "$PKG : $B$INSTALLED$N"
else
    warn "$PKG n'est pas installé : il sera installé."
fi

# ── 2. Dernière version stable chez Proton ──────────────────────────────
step "2/6 Dernière version stable publiée par Proton"
info "Source : $D$MANIFEST$N"
read -r LATEST SHA DEB_URL < <(curl -fsSL "$MANIFEST" | python3 -c '
import json, sys
rels = [r for r in json.load(sys.stdin)["Releases"] if r.get("CategoryName") == "Stable"]
r = rels[0]
f = [x for x in r["File"] if x["Url"].endswith(".deb")][0]
print(r["Version"], f["Sha512CheckSum"], f["Url"])
') || die "Impossible de lire le fichier de versions de Proton."
[[ "$LATEST" =~ ^[0-9]+(\.[0-9]+)+$ ]] || die "Version reçue invalide : '$LATEST'"
[[ "$SHA" =~ ^[0-9a-f]{128}$ ]] || die "Empreinte SHA-512 reçue invalide."
info "Version     : $B$LATEST$N"
info "Paquet .deb : $D$DEB_URL$N"
info "SHA-512     : $D${SHA:0:32}…${SHA: -16}$N"

if [[ -n "$INSTALLED" && $FORCE -eq 0 ]]; then
    if [[ "$(vercmp "$INSTALLED" "$LATEST")" -ge 0 ]]; then
        ok "Déjà à jour ($INSTALLED). Rien à faire (--force pour reconstruire)."
        exit 0
    fi
    info "Mise à jour : $INSTALLED → $B$LATEST$N"
fi

# ── 3. Recette AUR ──────────────────────────────────────────────────────
step "3/6 Récupération de la recette AUR ($PKG)"
WORK=$(mktemp -d -t maj-proton-pass.XXXXXX)
trap 'rm -rf "$WORK"' EXIT
info "Dossier de travail : $D$WORK$N"
( cd "$WORK" && yay -G "$PKG" >/dev/null ) || die "yay -G $PKG a échoué."
cd "$WORK/$PKG"
AUR_VER=$(sed -n 's/^pkgver=//p' PKGBUILD)
info "Version de la recette AUR : $AUR_VER"
grep -q 'PassDesktop/linux/x64/proton-pass_${pkgver}_amd64.deb' PKGBUILD \
    || die "La recette AUR ne télécharge plus le .deb officiel : vérification manuelle nécessaire."
ok "La recette télécharge bien le .deb officiel sur proton.me"

# ── 4. Adaptation de la recette ─────────────────────────────────────────
step "4/6 Adaptation de la recette : version $LATEST + empreinte Proton"
sed -i -e "s/^pkgver=.*/pkgver=$LATEST/" \
       -e "s/^pkgrel=.*/pkgrel=1/" \
       -e "s/^sha512sums=(.*)/sha512sums=('$SHA')/" PKGBUILD
grep -q "^options=" PKGBUILD || sed -i "/^sha512sums=/a options=('!debug')" PKGBUILD
info "pkgver     = $(sed -n 's/^pkgver=//p' PKGBUILD)"
info "sha512sums = $(sed -n "s/^sha512sums=('\(.\{32\}\).*/\1/p" PKGBUILD)…"
info "options    = $(sed -n 's/^options=//p' PKGBUILD)   ${D}(pas de paquet de débogage)$N"

# ── 5. Téléchargement, vérification, construction ───────────────────────
step "5/6 Téléchargement + vérification SHA-512 + construction (makepkg)"
makepkg -f --noconfirm || die "makepkg a échoué (empreinte différente = fichier refusé)."
PKGFILE=$(ls -1 "$PKG"-"$LATEST"-*-x86_64.pkg.tar.zst | head -1)
[[ -f "$PKGFILE" ]] || die "Paquet construit introuvable."
ok "Empreinte vérifiée, paquet construit : $PKGFILE"

# ── 6. Installation ─────────────────────────────────────────────────────
step "6/6 Installation (sudo)"
sudo pacman -U --noconfirm "$PKGFILE"
ok "Installé : $(pacman -Q "$PKG")"

if pgrep -x "Proton Pass" >/dev/null 2>&1 || pgrep -f "/opt/proton-pass/Proton Pass" >/dev/null 2>&1; then
    echo
    warn "Proton Pass est ouvert : ferme-le puis rouvre-le (Mod+Alt+Tab) pour utiliser $LATEST."
fi
printf '\n%s%sProton Pass %s prêt.%s\n' "$B" "$G" "$LATEST" "$N"
