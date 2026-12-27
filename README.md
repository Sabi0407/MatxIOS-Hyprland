# MatxIOS-Hyprland

Config Hyprland pour Arch Linux, construite autour d'une Dynamic Island faite avec Quickshell. Le fond d'écran donne ses couleurs à tout le bureau, en Material ou en verre liquide.

| Material | Verre liquide |
| :---: | :---: |
| ![Accueil en Material](screenshots/material/accueil.webp) | ![Accueil en verre liquide](screenshots/liquide/accueil.webp) |
| ![Centre de contrôle en Material](screenshots/material/centre-controle.webp) | ![Centre de contrôle en verre liquide](screenshots/liquide/centre-controle.webp) |
| ![Réglages en Material](screenshots/material/reglages.webp) | ![Réglages en verre liquide](screenshots/liquide/reglages.webp) |
| ![Verrouillage en Material](screenshots/material/verrouillage-complet.webp) | ![Verrouillage en verre liquide](screenshots/liquide/verrouillage-complet.webp) |

## Ce qu'il y a dedans

- **Dynamic Island** : l'heure au repos, la date et la lecture en cours au survol, le centre de contrôle au clic. Trois faces : Complet, Bubble et Barre.
- **Deux styles** : Material, inspiré d'Android, ou verre liquide, inspiré d'Apple. `Super + F11` passe de l'un à l'autre.
- **Couleurs du fond d'écran** : l'île, GTK, Qt, kitty, Thunar et les dossiers suivent le fond choisi ; Firefox, Discord et Spotify aussi, en option.
- **Vue d'ensemble** : `Super + Alt + Espace` montre tous les bureaux en mini-écrans, chaque fenêtre à sa vraie place. Tu la glisses d'un bureau à l'autre.
- **Dispositions** : `Super + Y` propose cinq façons de ranger les fenêtres, à choisir bureau par bureau.
- **Lanceur** : `#` presse-papiers, `@` fenêtres, `/` fichiers, `>` actions et calculs, `!` recherche web.
- **Réglages** : une seule fenêtre pour l'apparence, l'île, le dock, les écrans, le son et le réseau.
- **Verrouillage et connexion** assortis, faits eux aussi avec Quickshell.

## Installation

Testé sur Arch Linux avec Hyprland 0.57 (config en Lua) et Quickshell 0.3.

### 1. Paquets

```bash
sudo pacman -S --needed \
  hyprland hypridle hyprlock hyprsunset hyprpicker hyprpolkitagent \
  xdg-desktop-portal-hyprland xdg-desktop-portal-gtk \
  quickshell matugen kitty gnome-keyring xsettingsd \
  thunar thunar-volman tumbler gvfs ffmpegthumbnailer udiskie \
  mpv mpv-mpris zathura zathura-pdf-mupdf imv qpdf ghostscript \
  grim slurp satty wl-clipboard cliphist wtype gpu-screen-recorder \
  tesseract tesseract-data-fra tesseract-data-eng imagemagick ffmpeg \
  fastfetch micro bat btop jq rsync inotify-tools libnotify zenity \
  pipewire pipewire-pulse wireplumber playerctl brightnessctl ddcutil \
  networkmanager bluez bluez-utils upower power-profiles-daemon \
  qt5ct qt6ct kvantum adw-gtk-theme papirus-icon-theme qt5-wayland qt6-wayland \
  ttf-jetbrains-mono-nerd ttf-nerd-fonts-symbols noto-fonts noto-fonts-emoji \
  python-pillow python-numpy python-gobject python-colorthief
yay -S --needed python-pywal16 python-haishoku papirus-folders-git python-segno
```

### 2. Polices

Material utilise **Roboto Flex** ([Google Fonts](https://fonts.google.com/specimen/Roboto+Flex)), le verre liquide **Inter Display** ([rsms.me/inter](https://rsms.me/inter/)). Place les fichiers dans `~/.local/share/fonts`, puis lance `fc-cache -f`.

### 3. Sauvegarder ta config actuelle

```bash
cp -r ~/.config/hypr ~/.config/hypr.avant
cp -r ~/.config/quickshell ~/.config/quickshell.avant
```

La deuxième ligne ne sert que si tu as déjà un dossier `~/.config/quickshell`.

### 4. Copier la config

```bash
git clone https://github.com/Sabi0407/MatxIOS-Hyprland.git
cd MatxIOS-Hyprland
mkdir -p ~/.config/Scripts ~/Pictures/Wallpapers
cp -r hyprland/hypr quickshell ~/.config/
cp -r scripts/. ~/.config/Scripts/
cp wallpapers/* ~/Pictures/Wallpapers/
```

### 5. Lancer

Ouvre une session Hyprland : l'île démarre toute seule. Choisis un fond avec `Super + W`, les couleurs suivent. Un autre dossier de fonds se choisit dans Réglages › Apparence › Fond d'écran.

### Revenir à ta config

```bash
rm -rf ~/.config/hypr ~/.config/quickshell
mv ~/.config/hypr.avant ~/.config/hypr
mv ~/.config/quickshell.avant ~/.config/quickshell
```

La dernière ligne ne sert que si tu avais sauvegardé `quickshell`.

### Facultatif

| Dossier | Contenu | Destination |
| --- | --- | --- |
| `applis/` | kitty, Thunar, mpv, btop, zathura, VSCodium… | `~/.config/` |
| `apparence/` | GTK, Qt, Kvantum, xsettingsd | `~/.config/` |
| `hyprland/environment.d/` | variables de session (`PATH` à adapter) | `~/.config/environment.d/` |
| `session/aliases/`, `autostart/`, `pipewire/` | alias, lancements, son | `~/.config/` |
| `session/xdg/` | applis par défaut, dossiers personnels | `~/.config/` |
| `session/shell/` | zsh | `~/` |
| `session/systemd-user/` | services utilisateur | `~/.config/systemd/user/` |
| `systeme-root/greetd/` | écran de connexion | `/etc/greetd/` |
| `systeme-root/logind.conf.d/` | capot du portable | `/etc/systemd/logind.conf.d/` |
| `systeme-root/systemd-system/` | seuil de charge de la batterie | `/etc/systemd/system/` |

| Pour | Paquets |
| --- | --- |
| Écran de connexion | `greetd` |
| Firefox aux couleurs du fond | `python-pywalfox` (AUR), `ripgrep` |
| Discord aux couleurs du fond | `vesktop`, `walcord` (AUR) |
| Spotify aux couleurs du fond | `spicetify-cli` (AUR) |
| Déverrouillage par YubiKey | `pam-u2f`, `python-fido2`, `python-cryptography` |
| Shell | `zsh`, `zsh-autosuggestions`, `zsh-syntax-highlighting`, `fzf`, oh-my-zsh et powerlevel10k |

## Raccourcis

Clavier AZERTY. La liste complète s'ouvre dans l'île avec `Super + Alt + X`.

| Raccourci | Action | Raccourci | Action |
| --- | --- | --- | --- |
| `Super + Entrée` | Terminal | `Super + Alt + S` | Réglages |
| `Super + Tab` | Lanceur | `Super + F11` | Material ↔ verre liquide |
| `Super + W` | Fonds d'écran | `Super + S` | Capture d'écran |
| `Super + E` | Thunar | `Super + C` | Presse-papiers |
| `Super + B` | Firefox | `Super + N` | Notifications |
| `Alt + Tab` | Fenêtres récentes | `Super + Alt + D` | Calendrier |
| `Super + Alt + Espace` | Vue d'ensemble | `Super + L` | Verrouiller |
| `Super + Y` | Disposition du bureau | `Super + Y` maintenu | Retour aux cases égales |
| `Super + X` | Fermer la fenêtre | `Super + Échap` | Menu d'alimentation |
| `Super + F` | Plein écran | `Super + V` | Fenêtre flottante |

### Vue d'ensemble : `Super + Alt + Espace`

| Material | Verre liquide |
| :---: | :---: |
| ![Vue d'ensemble en Material](screenshots/material/vue-ensemble.webp) | ![Vue d'ensemble en verre liquide](screenshots/liquide/vue-ensemble.webp) |

`Alt + Espace` l'ouvre aussi.

| Geste | Action |
| --- | --- |
| Clic, ou flèches puis `Entrée` | Aller à la fenêtre |
| `1` à `9`, `0` pour le 10 | Aller au bureau |
| Glisser une fenêtre | La changer de bureau, ou en ouvrir un nouveau avec la case « + » |
| `Maj + chiffre` | Envoyer la fenêtre choisie sur ce bureau, sans fermer la vue |
| `Maj + clic` sur deux fenêtres | Les réunir sur le même bureau |
| Icône d'un bureau | Changer sa disposition sans y aller |
| `Suppr` | Fermer la fenêtre choisie |

### Dispositions : `Super + Y`

| Material | Verre liquide |
| :---: | :---: |
| ![Dispositions en Material](screenshots/material/dispositions.webp) | ![Dispositions en verre liquide](screenshots/liquide/dispositions.webp) |

Touche `1` à `5`, flèches puis `Entrée`, ou clic. Chaque bureau garde la sienne.

| Touche | Disposition | Fenêtres |
| :---: | --- | --- |
| `1` | Cases égales (par défaut) | Toutes de la même taille |
| `2` | Partage | Chaque nouvelle fenêtre coupe l'espace en deux |
| `3` | Principale + pile | Une grande, les autres empilées à droite |
| `4` | Défilant | Des colonnes côte à côte, la vue glisse de l'une à l'autre |
| `5` | Une à la fois | Une seule visible, `Super + U` passe à la suivante |

## Captures

Les captures du haut montrent l'île en face Complet, celle par défaut. Les trois faces se choisissent dans Réglages › Dynamic Island.

#### Face Complet

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Au repos** | ![Face Complet, au repos en Material](screenshots/material/face-complet.webp) | ![Face Complet, au repos en verre liquide](screenshots/liquide/face-complet.webp) |
| **Pochette au repos (lecture)** | ![Face Complet, pochette au repos (lecture) en Material](screenshots/material/media-complet-repos.webp) | ![Face Complet, pochette au repos (lecture) en verre liquide](screenshots/liquide/media-complet-repos.webp) |
| **Survol sans lecture** | ![Face Complet, survol sans lecture en Material](screenshots/material/face-complet-heure.webp) | ![Face Complet, survol sans lecture en verre liquide](screenshots/liquide/face-complet-heure.webp) |
| **Survol avec lecture** | ![Face Complet, survol avec lecture en Material](screenshots/material/face-complet-media.webp) | ![Face Complet, survol avec lecture en verre liquide](screenshots/liquide/face-complet-media.webp) |
| **Carte média** | ![Face Complet, carte média en Material](screenshots/material/media-carte.webp) | ![Face Complet, carte média en verre liquide](screenshots/liquide/media-carte.webp) |

#### Face Bubble

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Au repos** | ![Face Bubble, au repos en Material](screenshots/material/face-bubble.webp) | ![Face Bubble, au repos en verre liquide](screenshots/liquide/face-bubble.webp) |
| **Centre de contrôle** | ![Face Bubble, centre de contrôle en Material](screenshots/material/centre-controle-bubble.webp) | ![Face Bubble, centre de contrôle en verre liquide](screenshots/liquide/centre-controle-bubble.webp) |
| **Capsule média et anneau** | ![Face Bubble, capsule média et anneau en Material](screenshots/material/media-bubble.webp) | ![Face Bubble, capsule média et anneau en verre liquide](screenshots/liquide/media-bubble.webp) |
| **Carte média** | *Capture à venir*<br><sub>material/media-bubble-carte.png</sub> | *Capture à venir*<br><sub>liquide/media-bubble-carte.png</sub> |

#### Face Barre

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Au repos** | ![Face Barre, au repos en Material](screenshots/material/face-barre.webp) | ![Face Barre, au repos en verre liquide](screenshots/liquide/face-barre.webp) |
| **Carte Wi-Fi** | ![Face Barre, carte Wi-Fi en Material](screenshots/material/barre-wifi.webp) | ![Face Barre, carte Wi-Fi en verre liquide](screenshots/liquide/barre-wifi.webp) |
| **Notifications** | ![Face Barre, notifications en Material](screenshots/material/barre-notifications.webp) | ![Face Barre, notifications en verre liquide](screenshots/liquide/barre-notifications.webp) |
| **Calendrier** | ![Face Barre, calendrier en Material](screenshots/material/barre-calendrier.webp) | ![Face Barre, calendrier en verre liquide](screenshots/liquide/barre-calendrier.webp) |
| **Batterie** | ![Face Barre, batterie en Material](screenshots/material/barre-batterie.webp) | ![Face Barre, batterie en verre liquide](screenshots/liquide/barre-batterie.webp) |
| **Lecture dans la bande** | ![Face Barre, lecture dans la bande en Material](screenshots/material/media-barre.webp) | ![Face Barre, lecture dans la bande en verre liquide](screenshots/liquide/media-barre.webp) |

#### Docks

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Dock central au survol** | ![Dock central au survol en Material](screenshots/material/dock-survol.webp) | ![Dock central au survol en verre liquide](screenshots/liquide/dock-survol.webp) |
| **Menu « … » du dock** | *Capture à venir*<br><sub>material/dock-plus.png</sub> | *Capture à venir*<br><sub>liquide/dock-plus.png</sub> |
| **Coin son : volume** | ![Coin son : volume en Material](screenshots/material/dock-son.webp) | ![Coin son : volume en verre liquide](screenshots/liquide/dock-son.webp) |
| **Coin capture** | ![Coin capture en Material](screenshots/material/dock-capture.webp) | ![Coin capture en verre liquide](screenshots/liquide/dock-capture.webp) |

#### Volume

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Dans l'île** | ![Volume dans l'île en Material](screenshots/material/osd-ile.webp) | ![Volume dans l'île en verre liquide](screenshots/liquide/osd-ile.webp) |
| **Sur le côté** | ![Volume sur le côté en Material](screenshots/material/osd-cote.webp) | ![Volume sur le côté en verre liquide](screenshots/liquide/osd-cote.webp) |

#### Verrouillage et connexion

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Verrouillage Complet** | ![Verrouillage Complet en Material](screenshots/material/verrouillage-complet.webp) | ![Verrouillage Complet en verre liquide](screenshots/liquide/verrouillage-complet.webp) |
| **Verrouillage Encoche** | ![Verrouillage Encoche en Material](screenshots/material/verrouillage-encoche.webp) | ![Verrouillage Encoche en verre liquide](screenshots/liquide/verrouillage-encoche.webp) |
| **Écran de connexion** | ![Écran de connexion en Material](screenshots/material/connexion.webp) | ![Écran de connexion en verre liquide](screenshots/liquide/connexion.webp) |

#### Outils

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Lanceur** | ![Lanceur en Material](screenshots/material/lanceur.webp) | ![Lanceur en verre liquide](screenshots/liquide/lanceur.webp) |
| **Sélecteur de fonds** | ![Sélecteur de fonds en Material](screenshots/material/selecteur-fond.webp) | ![Sélecteur de fonds en verre liquide](screenshots/liquide/selecteur-fond.webp) |
| **Réglages de l'île** | ![Réglages de l'île en Material](screenshots/material/reglages-ile.webp) | ![Réglages de l'île en verre liquide](screenshots/liquide/reglages-ile.webp) |

#### Applications

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Thunar** | ![Thunar en Material](screenshots/material/thunar.webp) | ![Thunar en verre liquide](screenshots/liquide/thunar.webp) |
| **Spotify** | ![Spotify en Material](screenshots/material/spotify.webp) | ![Spotify en verre liquide](screenshots/liquide/spotify.webp) |
| **Firefox** | ![Firefox en Material](screenshots/material/firefox.webp) | ![Firefox en verre liquide](screenshots/liquide/firefox.webp) |
| **Terminal kitty** | ![Terminal kitty en Material](screenshots/material/kitty.webp) | ![Terminal kitty en verre liquide](screenshots/liquide/kitty.webp) |
| **VSCodium** | ![VSCodium en Material](screenshots/material/vscodium.webp) | ![VSCodium en verre liquide](screenshots/liquide/vscodium.webp) |

## Arborescence

![Arborescence du dépôt](docs/arborescence.svg)
