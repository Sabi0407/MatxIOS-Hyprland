# Inventaire maintenance (Arch Linux, noyau LTS)

Derniere mise a jour : 23 novembre 2026.

Note : les chemins du dépôt public sont anonymisés. Remplacer les placeholders comme `/home/your-user` et `/run/media/your-user/BACKUP_USB` par tes chemins réels si tu réutilises ces exemples tels quels.

## Sommaire
- [1. Paquets et maintenance (pacman/AUR)](#01-paquets-maintenance)
- [2. Commandes utiles](#02-commandes-utiles)
- [3. Flatpak](#03-flatpak)
- [4. VMware Workstation (hote noyau LTS)](#04-vmware)
- [5. Spotify + Spicetify (theme Pywal)](#05-spotify-spicetify)
- [6. Theme GTK / Qt / curseur (couleurs matugen)](#06-theme-gtk-qt)
- [7. Placement des dossiers (restauration)](#07-placement-restauration)
- [8. Depannage rapide](#08-depannage-rapide)

---
<a id="01-paquets-maintenance"></a>
## 1. Paquets et maintenance (pacman/AUR)
### Maintenance courante
`pacman` est configuré lors de l'installation manuelle d'Arch. Pour garder le système propre et à jour :
```bash
sudo pacman -Syu
sudo pacman -Sc
```
- `sudo pacman -Sc` : nettoie les anciens paquets du cache (facultatif).

### Miroirs recommandés (France + voisins)
Privilégier les miroirs français et limitrophes. `reflector` n'est pas gardé installé : l'installer le temps de régénérer la liste.
```
sudo pacman -S --needed reflector
sudo reflector --country France --country Belgium --country Luxembourg \
  --country Germany --country Switzerland \
  --protocol https --latest 10 --sort rate \
  --save /etc/pacman.d/mirrorlist
```

### Paquets installés avec pacman
Paquets explicitement installés depuis les dépôts officiels (`pacman -Qqen`). `kvantum` n'y figure pas : il est tiré comme dépendance de `kvantum-qt5`.
```bash
sudo pacman -S --needed \
  7zip adw-gtk-theme alsa-utils base base-devel bat bind blueman bluez \
  bluez-utils brightnessctl btop clang cliphist cmake compiler-rt cpio \
  cppdap dkms enchant exfatprogs fastfetch ffmpegthumbnailer firefox \
  flatpak gdk-pixbuf2 ghostscript git go gpu-screen-recorder grim gspell \
  gvfs gvfs-smb hypridle hyprland hyprlock hyprpicker hyprpolkitagent \
  hyprsunset imagemagick imv inotify-tools intel-media-driver intel-ucode \
  jq kitty kvantum-qt5 libfido2 libnatpmp librsvg libuv libva-utils \
  libxcrypt-compat linux-firmware linux-lts linux-lts-headers llvm ly \
  man-pages-fr matugen meson micro mpv mpv-mpris networkmanager \
  network-manager-applet nodejs noise-suppression-for-voice noto-fonts \
  noto-fonts-emoji numlockx obsidian openbsd-netcat openresolv \
  pacman-contrib pam-u2f papirus-icon-theme pavucontrol pipewire-alsa \
  pipewire-jack pipewire-pulse plymouth pnpm power-profiles-daemon \
  proton-vpn-cli python-colorthief python-docutils python-pip qbittorrent \
  qpdf qt5ct qt5-wayland qt6-connectivity qt6ct qt6-multimedia quickshell \
  restic rhash ripgrep rsync rust samba sassc satty scrcpy seahorse \
  signal-desktop slurp speedtest-cli sudo syncthing telegram-desktop \
  terminus-font tesseract-data-eng tesseract-data-fra thunar \
  thunar-shares-plugin thunar-volman tldr tree ttf-dejavu \
  ttf-firacode-nerd ttf-jetbrains-mono ttf-jetbrains-mono-nerd \
  ttf-liberation ttf-meslo-nerd ttf-nerd-fonts-symbols \
  ttf-nerd-fonts-symbols-common tumbler udiskie ufw unrar unzip upower uv \
  veracrypt virt-viewer wf-recorder wget wireless-regdb wl-clipboard \
  woff2-font-awesome xdg-desktop-portal-gtk xdg-desktop-portal-hyprland \
  xdg-user-dirs xorg-xauth xsettingsd yazi zathura zathura-pdf-mupdf \
  zenity zip zsh zsh-completions zsh-syntax-highlighting
```
- `wireless-regdb` : règles radio par pays, indispensable au Wi-Fi Realtek (activer `WIRELESS_REGDOM="FR"` dans `/etc/conf.d/wireless-regdom`, voir le guide « Installation d'Arch Linux », section 13.8).
- `noise-suppression-for-voice` : réduction de bruit du micro (RNNoise) ; activer avec `~/.config/Scripts/system/appareils/micro-antibruit.sh on` (voir la doc « Casque filaire et micro »).
- `quickshell` : à recompiler après une mise à jour de Qt (avertissement « built against Qt … » au lancement de l'île).
- `dkms` : compile les modules noyau de VMware (section 4) ; il a besoin de `linux-lts-headers`.
- `syncthing` : synchronise les coffres Obsidian avec le homelab ; service utilisateur : `systemctl --user enable --now syncthing`.
- `restic` : lit et vérifie le dépôt Backrest copié sur la clé USB (voir la note « Backrest - Dépôt, plan et restauration »).
- `scrcpy` : affiche et pilote le téléphone Android depuis le PC.


### Paquets installés depuis l'AUR
Résultat de `pacman -Qqm` (paquets « foreign ») :
```bash
yay -S --needed \
  brave-origin-bin downgrade hyprcap localsend-bin onlyoffice-bin \
  papirus-folders-git proton-pass-bin python-haishoku python-pywal16 \
  python-pywalfox sefirah-bin spicetify-cli spicetify-marketplace-bin \
  spotify vesktop-bin vmware-keymaps vmware-workstation vscodium-bin \
  walcord yay
```
- Cette configuration s'appuie sur `python-pywal16` (version minimaliste maintenue via l'AUR). En cas de réinstallation, utiliser `yay -S python-pywal16` puis relancer les scripts Pywal dépendants pour régénérer les palettes.
- Le backend Pywal est **sélectionnable** dans Réglages › Apparence de l'île (ou `~/.config/Scripts/pywal/wal-backend-selector.sh <moteur>`) (ex : `colorthief`, `haishoku`).  
  Si tu utilises `haishoku`, garde la dépendance Python via l'AUR :
  ```bash
  yay -S python-haishoku
  ```
  (Ce paquet installe proprement le module, évitant d'utiliser `pip --break-system-packages`.)
- `vmware-workstation` (avec `vmware-keymaps`) : voir la section 4.
- `sefirah-bin` : lien avec le téléphone (notifications, fichiers), ouvert avec Super+Alt+7.
- `proton-pass-bin` : l'AUR le signale souvent « out of date » (Proton publie seulement des .deb/.rpm). Le mettre à jour avec le script `maj-proton-pass` (`~/.config/Scripts/system/outils/maj-proton-pass.sh`), qui reconstruit le paquet à partir de la dernière version officielle et de sa somme sha512.

---
<a id="02-commandes-utiles"></a>
## 2. Commandes utiles
```bash
sudo pacman -Syu
yay -Syu
flatpak update
sudo pacman -Sc
yay -Scc
flatpak uninstall --unused
grep "\[PACMAN\]" /var/log/pacman.log | tail -n 50
```
- `sudo pacman -Syu` : mise à jour des paquets officiels ; `yay -Syu` : mise à jour de l'AUR et des dépôts ; `flatpak update` : mise à jour des Flatpak.
- `sudo pacman -Sc`, `yay -Scc`, `flatpak uninstall --unused` : nettoyage du cache pacman, du cache yay et des Flatpak inutilisés.
- La dernière commande liste les derniers paquets ajoutés ou retirés par pacman / yay (utile après une installation ou une désinstallation).

---
<a id="03-flatpak"></a>
## 3. Flatpak
```bash
sudo pacman -S --needed flatpak
flatpak update
flatpak list --app --columns=application,ref
```
- Applications Flatpak installées : `com.github.IsmaelMartinez.teams_for_linux`, `org.jellyfin.JellyfinDesktop`, `me.timschneeberger.GalaxyBudsClient`.
Réinstallation :
```bash
flatpak install flathub com.github.IsmaelMartinez.teams_for_linux org.jellyfin.JellyfinDesktop me.timschneeberger.GalaxyBudsClient
```
- Proton Pass n'est plus en Flatpak : sous Hyprland, la version Flatpak ne pouvait pas copier dans le presse-papier. Utiliser `proton-pass-bin` (AUR, section 1).

### Historique recent (inventaire)
- Mis a jour le 23 novembre 2026.
- Ajouts pacman : restic (copie du dépôt Backrest sur la clé USB), scrcpy (téléphone Android) ; ajout AUR : sefirah-bin (lien avec le téléphone).

---
<a id="04-vmware"></a>
## 4. VMware Workstation (hote noyau LTS)
```bash
yay -S --needed vmware-workstation
sudo systemctl enable --now vmware-networks.service
dkms status
```
- `vmware-workstation` tire `dkms` et `vmware-keymaps` (`linux-lts-headers` est déjà installé).
- `dkms status` doit afficher `vmware-workstation ... installed` pour le noyau LTS en cours.
- Le réseau des machines virtuelles (NAT / host-only) passe par `vmware-networks.service` ; le service `vmware-usbarbitrator.service` (périphériques USB dans les machines) n'est pas activé ici.
- Après une mise à jour du noyau LTS, `dkms` recompile les modules ; en cas de doute : `dkms status`, puis `sudo dkms autoinstall` et redémarrer.

---
<a id="05-spotify-spicetify"></a>
## 5. Spotify + Spicetify (theme Pywal)

### Etape 1 - Installer les paquets
```bash
yay -S --needed spotify spicetify-cli spicetify-marketplace-bin python-pywal16
```

### Etape 2 - Initialiser Spicetify (premiere install ou reset)
```bash
spicetify backup apply
spicetify config custom_apps marketplace
spicetify config current_theme Pywal color_scheme pywal replace_colors 1 inject_css 1 inject_theme_js 1
spicetify apply
```

### Etape 3 - Regenerer le theme Pywal (manuel)
```bash
~/.config/Scripts/pywal/generate-spicetify-colors.sh
```
- Le script aligne Spotify sur la palette Pywal et applique un degrade base sur ses accents.
- Si Spotify est ferme, le script prepare les fichiers mais n'ouvre pas Spotify automatiquement.

### Etape 4 - Fonctionnement automatique avec les wallpapers
- Au changement de fond d'ecran, `pywal-sync.sh` relance `generate-spicetify-colors.sh`.
- Le backend Pywal par defaut est celui defini dans `~/.config/hypr/configs/env.lua` (`MPV_WALL_PYWAL_BACKEND`).
- Resultat: Spotify suit les couleurs du wallpaper.

### Etape 5 - Forcer l'application sans ouvrir Spotify
```bash
SPICETIFY_APPLY_WHEN_NOT_RUNNING=1 ~/.config/Scripts/pywal/generate-spicetify-colors.sh
```
- Le script n'ouvre pas Spotify, mais force `spicetify apply`.

### Etape 6 - Depannage rapide Spotify/Spicetify
- Verifier la config active:
```bash
grep -E "current_theme|color_scheme|replace_colors|inject_css|inject_theme_js" ~/.config/spicetify/config-xpui.ini
```
- Si Spotify casse apres une mise a jour:
```bash
spicetify backup apply
~/.config/Scripts/pywal/generate-spicetify-colors.sh
```
- Si le theme n'apparait pas tout de suite, redemarrer Spotify puis relancer le script.

---
<a id="06-theme-gtk-qt"></a>
## 6. Theme GTK / Qt / curseur (couleurs matugen)

### Principe
- Les couleurs des applis GTK3, GTK4 et Qt suivent le fond d'écran, comme l'île Quickshell.
- A chaque changement de fond d'écran, `~/.config/quickshell/dynamique-island/scripts/wallcolors.py` (matugen) génère :
  - `~/.cache/dynamique-island/gtk-colors.css` (GTK3) et `~/.cache/dynamique-island/gtk4-colors.css` (GTK4, avec les variables CSS de GTK ≥ 4.16) ;
  - le thème Kvantum `~/.config/Kvantum/matugen` (recoloré à partir du modèle `scripts/kvantum-template/`) ;
  - les jeux de couleurs `~/.config/qt5ct/colors/matugen.conf` et `~/.config/qt6ct/colors/matugen.conf`.
- Les applis déjà ouvertes prennent les nouvelles couleurs à leur prochain lancement.

### Fichiers de configuration
- `~/.config/gtk-3.0/gtk.css` et `~/.config/gtk-4.0/gtk.css` importent les couleurs générées (plus de liens vers un thème dans `gtk-4.0`).
- `~/.config/gtk-3.0/gtk.css` contient aussi une section **Thunar** (barre latérale, onglets, sélection, fil d'Ariane, vue scindée) qui réutilise ces couleurs.
- `settings.ini` (gtk-3.0 et gtk-4.0) : thème `adw-gtk3-dark`, icônes `Papirus-Dark`, curseur `catppuccin-mocha-dark-cursors`, mode sombre.
- `~/.config/Kvantum/kvantum.kvconfig` : `theme=matugen`. qt5ct/qt6ct : style `kvantum`, jeu de couleurs `matugen`.
- Ne pas définir `GTK_THEME` dans `~/.config/hypr/configs/env.lua` : cette variable force un thème et ignore les couleurs matugen.

### Curseur
- Un seul curseur : `catppuccin-mocha-dark-cursors`, copié dans `~/.local/share/icons/` (le paquet AUR catppuccin-cursors-mocha a été retiré).
- Il est restauré avec la sauvegarde USB (`local-share/icons`). Il est réglé dans `env.lua` (`HYPRCURSOR_THEME`, `XCURSOR_THEME`), dans les `settings.ini`, `~/.icons/default/index.theme` et `xsettingsd.conf`.

### Appliquer après une installation fraiche
```bash
gsettings set org.gnome.desktop.interface gtk-theme adw-gtk3-dark
gsettings set org.gnome.desktop.interface icon-theme Papirus-Dark
gsettings set org.gnome.desktop.interface cursor-theme catppuccin-mocha-dark-cursors
gsettings set org.gnome.desktop.interface color-scheme prefer-dark
```
Puis changer une fois de fond d'écran (ou relancer `wallcolors.py`) pour générer les couleurs GTK/Qt.

---
<a id="07-placement-restauration"></a>
## 7. Placement des dossiers apres une installation fraiche de Hyprland

### Etape 1 - Cloner le depot
```bash
cd ~
git clone git@github.com:yourname/dotfiles-hyprland.git ~/dotfiles
```

### Etape 2 - Mettre a jour le depot
```bash
git -C ~/dotfiles pull --ff-only
```

### Etape 3 - Creer les dossiers de destination
```bash
mkdir -p ~/.config
mkdir -p ~/Images/wallpapers
mkdir -p ~/Images/wall-anim
```

### Etape 4 - Deplacement .config (systeme et session)
```bash
rm -rf ~/.config/autostart && mv ~/dotfiles/.config/autostart ~/.config/autostart
rm -rf ~/.config/environment.d && mv ~/dotfiles/.config/environment.d ~/.config/environment.d
rm -rf ~/.config/hypr && mv ~/dotfiles/.config/hypr ~/.config/hypr
rm -rf ~/.config/quickshell && mv ~/dotfiles/.config/quickshell ~/.config/quickshell
rm -rf ~/.config/Scripts && mv ~/dotfiles/.config/Scripts ~/.config/Scripts
rm -rf ~/.config/systemd && mv ~/dotfiles/.config/systemd ~/.config/systemd
```
- Notifications, OSD et barre : tout est dans l'île Quickshell (plus de swaync, swayosd, waybar ni rofi).
- `Scripts` est rangé en sous-dossiers (`system/alimentation`, `appareils`, `fichiers`, `homelab`, `ile`, `outils`, `sauvegarde`, `verrouillage`, `vpn`, puis `hypr`, `pywal`, `wallpaper`, `jellyfin`, `mpv`) ; `wrappers/` n'existe plus.
- `systemd` contient les unités utilisateur (ex : `clip-expire.timer`) : les réactiver avec `systemctl --user daemon-reload` puis `systemctl --user enable --now <unité>`.

### Etape 5 - Deplacement .config (interface et theme)
```bash
rm -rf ~/.config/gtk-3.0 && mv ~/dotfiles/.config/gtk-3.0 ~/.config/gtk-3.0
rm -rf ~/.config/gtk-4.0 && mv ~/dotfiles/.config/gtk-4.0 ~/.config/gtk-4.0
rm -rf ~/.config/Kvantum && mv ~/dotfiles/.config/Kvantum ~/.config/Kvantum
rm -rf ~/.config/qt5ct && mv ~/dotfiles/.config/qt5ct ~/.config/qt5ct
rm -rf ~/.config/qt6ct && mv ~/dotfiles/.config/qt6ct ~/.config/qt6ct
rm -rf ~/.config/Thunar && mv ~/dotfiles/.config/Thunar ~/.config/Thunar
rm -rf ~/.config/wal && mv ~/dotfiles/.config/wal ~/.config/wal
rm -rf ~/.config/xsettingsd && mv ~/dotfiles/.config/xsettingsd ~/.config/xsettingsd
rm -rf ~/.config/xfce4 && mv ~/dotfiles/.config/xfce4 ~/.config/xfce4
```
- `xfce4` contient les réglages xfconf de Thunar (`thunar.xml`, `thunar-volman.xml`). À déplacer **avant** d'ouvrir Thunar, sinon `xfconfd` réécrit les fichiers.
- Thunar : plugins `thunar-volman` (montage auto des clés USB), `thunar-shares-plugin`. Actions perso dans `~/.config/Thunar/uca.xml` : Copier le chemin, Ouvrir un terminal ici, Éditer en root, sous-menu PDF (`thunar-pdf.sh` : fusion qpdf / compression ghostscript).
- Montage auto : `autostart.lua` lance `thunar --daemon` (requis par thunar-volman) et `udiskie --no-automount` (icône + notifications seulement, pour éviter un double montage).
- Si les réglages xfconf manquent, les recréer :
```bash
xfconf-query -c thunar -p /misc-volume-management -n -t bool -s true
xfconf-query -c thunar -p /misc-show-delete-action -n -t bool -s true
for k in automount-drives automount-media autobrowse; do
  xfconf-query -c thunar-volman -p /$k/enabled -n -t bool -s true
done
```

### Etape 6 - Deplacement .config (applications)
```bash
rm -rf ~/.config/aliases && mv ~/dotfiles/.config/aliases ~/.config/aliases
rm -rf ~/.config/btop && mv ~/dotfiles/.config/btop ~/.config/btop
rm -rf ~/.config/fastfetch && mv ~/dotfiles/.config/fastfetch ~/.config/fastfetch
rm -rf ~/.config/git && mv ~/dotfiles/.config/git ~/.config/git
rm -rf ~/.config/kitty && mv ~/dotfiles/.config/kitty ~/.config/kitty
rm -rf ~/.config/micro && mv ~/dotfiles/.config/micro ~/.config/micro
rm -rf ~/.config/mpv && mv ~/dotfiles/.config/mpv ~/.config/mpv
rm -rf ~/.config/spotify && mv ~/dotfiles/.config/spotify ~/.config/spotify
rm -rf ~/.config/spicetify && mv ~/dotfiles/.config/spicetify ~/.config/spicetify
rm -rf ~/.config/vesktop && mv ~/dotfiles/.config/vesktop ~/.config/vesktop
rm -rf ~/.config/yazi && mv ~/dotfiles/.config/yazi ~/.config/yazi
rm -rf ~/.config/zathura && mv ~/dotfiles/.config/zathura ~/.config/zathura
mv -f ~/dotfiles/.config/spotify-flags.conf ~/.config/spotify-flags.conf
mv -f ~/dotfiles/.config/vesktop-flags.conf ~/.config/vesktop-flags.conf
```

### Etape 7 - Deplacement des ressources utilisateur
```bash
rm -rf ~/Images/wallpapers && mv ~/dotfiles/wallpapers ~/Images/wallpapers
```
- Les wallpapers animés ne sont pas versionnés dans le repo (fichiers lourds) : restaurer `~/Images/wall-anim` depuis la sauvegarde USB.
- Icônes, curseur, thèmes locaux et raccourcis `.desktop` sont restaurés par `restore-usb.sh` depuis la sauvegarde USB.

### Etape 8 - Deplacement shell + XDG
```bash
mv -f ~/dotfiles/.zshrc ~/.zshrc
mv -f ~/dotfiles/.p10k.zsh ~/.p10k.zsh
mv -f ~/dotfiles/.zshenv ~/.zshenv
mv -f ~/dotfiles/.profile ~/.profile
mv -f ~/dotfiles/.gtkrc-2.0 ~/.gtkrc-2.0
mv -f ~/dotfiles/.config/mimeapps.list ~/.config/mimeapps.list
mv -f ~/dotfiles/.config/user-dirs.dirs ~/.config/user-dirs.dirs
mv -f ~/dotfiles/.config/user-dirs.locale ~/.config/user-dirs.locale
mv -f ~/dotfiles/.config/xdg-terminals.list ~/.config/xdg-terminals.list
mv -f ~/dotfiles/.config/hyprland-xdg-terminals.list ~/.config/hyprland-xdg-terminals.list
```

### Etape 9 - Deplacement VSCodium
```bash
mkdir -p ~/.config/VSCodium/User/snippets
mv -f ~/dotfiles/.config/VSCodium/User/settings.json ~/.config/VSCodium/User/settings.json
mv -f ~/dotfiles/.config/VSCodium/User/keybindings.json ~/.config/VSCodium/User/keybindings.json 2>/dev/null
rm -rf ~/.config/VSCodium/User/snippets
mv ~/dotfiles/.config/VSCodium/User/snippets ~/.config/VSCodium/User/snippets
```

### Etape 10 - Deplacement de l'etat Pywal
```bash
mkdir -p ~/.local/state/pywal
mv -f ~/dotfiles/.local/state/pywal/backend ~/.local/state/pywal/backend
mv -f ~/dotfiles/.local/state/pywal/backend-current ~/.local/state/pywal/backend-current 2>/dev/null
```

### Etape 11 - Deplacement Ly
```bash
sudo mv -f ~/dotfiles/ly-config/config.ini /etc/ly/config.ini
```

### Etape 12 - Restauration Yubico (optionnel, depuis sauvegarde USB)
```bash
sudo mkdir -p /etc/Yubico
sudo rsync -a /run/media/$USER/BACKUP_USB/Backup/dotfiles/yubico-config/ /etc/Yubico/
```

### Etape 13 - Theme GTK / Qt
Appliquer les commandes `gsettings` de la section 6, puis changer une fois de fond d'écran pour générer les couleurs matugen.

### Etape 14 - Module téléchargements Firefox de l'île (optionnel)
Permet à la bulle de téléchargement de l'île de mettre en pause, reprendre, annuler et ouvrir les téléchargements Firefox (clic droit sur un fichier).
```bash
sudo ~/.config/Scripts/system/ile/firefox-island/install.sh
```
- Redémarrer Firefox ensuite.
- Installe un module « autoconfig » dans `/usr/lib/firefox` (`defaults/pref/autoconfig.js`, `dynamique-island.cfg`, `dynamique-island/downloads.sys.mjs`).
- Retrait : `sudo ~/.config/Scripts/system/ile/firefox-island/install.sh --remove`.
- Sans ce module, l'île affiche les téléchargements Firefox à partir des fichiers `.part`, sans pause ni reprise.

### Etape 15 - Reload Hyprland
```bash
hyprctl reload
```

---
<a id="08-depannage-rapide"></a>
## 8. Depannage rapide
- Miroirs pacman lents : `sudo pacman -S --needed reflector && sudo reflector --sort rate --latest 20 --save /etc/pacman.d/mirrorlist`
- Paquet AUR bloqué : `rm -rf ~/.cache/yay/<paquet>` puis `yay -S <paquet>`
- Modules VMware après MAJ noyau : `dkms status`, puis `sudo dkms autoinstall` et redémarrer
- Applis GTK/Qt pas aux couleurs du fond d'écran : vérifier qu'aucun `GTK_THEME` n'est défini (`echo $GTK_THEME`), puis relancer l'appli.
- Wi-Fi lent ou 5 GHz invisible : vérifier la région (`cat /sys/module/cfg80211/parameters/ieee80211_regdom` doit afficher `FR`, sinon installer `wireless-regdb` et régler `/etc/conf.d/wireless-regdom`).
- Île : pause / reprise absentes dans la bulle de téléchargement → module Firefox non installé (section 7, étape 14).
- Clé USB non montée automatiquement : vérifier que le démon Thunar tourne (`pgrep -a thunar`) et que `thunar-volman` est installé.
