#!/bin/bash
# vscodium-css-root.sh — à lancer UNE fois avec sudo : installe /usr/local/sbin/vscodium-ile-css (copie appartenant à root)
# et le crochet pacman qui le relance après chaque mise à jour de vscodium-bin, puis l'applique tout de suite.
# vscodium-ile-css branche ~/.config/VSCodium/ile-ui.css (généré par vscodium_theme.py) dans VSCodium et met à jour la
# somme de contrôle de workbench.html (sinon VSCodium annonce une installation corrompue). Défaire : sudo vscodium-css-root.sh --retirer
set -eu
[ "$(id -u)" -eq 0 ] || { echo "À lancer avec sudo"; exit 1; }
HOOK=/etc/pacman.d/hooks/vscodium-ile-css.hook
BIN=/usr/local/sbin/vscodium-ile-css
if [ "${1:-}" = "--retirer" ]; then
    rm -f "$HOOK" "$BIN"
    echo "Crochet retiré ; réinstalle vscodium-bin (pacman -S vscodium-bin) pour revenir au fichier d'origine."
    exit 0
fi
install -d -m 755 /etc/pacman.d/hooks
cat > "$BIN" <<'P'
#!/bin/bash
# vscodium-ile-css — branche le CSS du thème Île dans VSCodium (lien + <link> dans workbench.html + somme de contrôle).
set -eu
APP=/opt/vscodium-bin/resources/app
W="$APP/out/vs/code/electron-browser/workbench/workbench.html"
[ -f "$W" ] || exit 0
ln -sfn "$(getent passwd 1000 | cut -d: -f6)/.config/VSCodium/ile-ui.css" "$(dirname "$W")/ile-ui.css"
grep -q 'ile-ui.css' "$W" || sed -i 's#</head>#\t<link rel="stylesheet" href="ile-ui.css" />\n\t</head>#' "$W"
SUM="$(openssl dgst -sha256 -binary "$W" | base64 | tr -d '=')"
sed -i -E "s#(\"vs/code/electron-browser/workbench/workbench\.html\": \")[^\"]*\"#\1${SUM}\"#" "$APP/product.json"
echo "vscodium-ile-css : CSS du thème Île branché dans VSCodium"
P
chmod 755 "$BIN"
cat > "$HOOK" <<'H'
# Rebranche le CSS du thème Île dans VSCodium après chaque installation ou mise à jour de vscodium-bin.
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = vscodium-bin

[Action]
Description = VSCodium : CSS du thème Île
When = PostTransaction
Exec = /usr/local/sbin/vscodium-ile-css
H
"$BIN"
