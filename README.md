# MatxIOS-Hyprland

Config Hyprland pour Arch Linux, construite autour d'une Dynamic Island faite avec Quickshell. Le fond d'écran donne ses couleurs à tout le bureau, en Material ou en verre liquide.

| Material | Verre liquide |
| :---: | :---: |
| ![Accueil en Material](screenshots/material/accueil.webp) | ![Accueil en verre liquide](screenshots/liquide/accueil.webp) |
| ![Centre de contrôle en Material](screenshots/material/centre-controle.webp) | ![Centre de contrôle en verre liquide](screenshots/liquide/centre-controle.webp) |
| ![Réglages en Material](screenshots/material/reglages.webp) | ![Réglages en verre liquide](screenshots/liquide/reglages.webp) |
| ![Verrouillage en Material](screenshots/material/verrouillage.webp) | ![Verrouillage en verre liquide](screenshots/liquide/verrouillage.webp) |

## Ce qu'il y a dedans

- **Dynamic Island** : l'heure au repos, la date et la lecture en cours au survol, le centre de contrôle au clic. Trois faces : Complet, Bubble et Barre.
- **Deux styles** : Material, inspiré d'Android, ou verre liquide, inspiré d'Apple. `Super + F11` passe de l'un à l'autre.
- **Couleurs du fond d'écran** : l'île, GTK, Qt, kitty, Thunar et les dossiers suivent le fond choisi ; Firefox, Discord et Spotify aussi, en option.
- **Lanceur** : `#` presse-papiers, `@` fenêtres, `/` fichiers, `>` actions et calculs, `!` recherche web.
- **Réglages** : une seule fenêtre pour l'apparence, l'île, le dock, les écrans, le son et le réseau.
- **Verrouillage et connexion** assortis, faits eux aussi avec Quickshell.

<details>
<summary><b>Plus de captures</b></summary>

#### L'île

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Face Complet** | ![Face Complet en Material](screenshots/material/face-complet.webp) | ![Face Complet en verre liquide](screenshots/liquide/face-complet.webp) |
| **Face Bubble** | ![Face Bubble en Material](screenshots/material/face-bubble.webp) | ![Face Bubble en verre liquide](screenshots/liquide/face-bubble.webp) |
| **Face Barre** | ![Face Barre en Material](screenshots/material/face-barre.webp) | ![Face Barre en verre liquide](screenshots/liquide/face-barre.webp) |
| **Survol** | ![Survol sans lecture en Material](screenshots/material/face-complet-heure.webp) | ![Survol sans lecture en verre liquide](screenshots/liquide/face-complet-heure.webp) |
| **Survol avec lecture** | ![Survol avec lecture en Material](screenshots/material/face-complet-media.webp) | ![Survol avec lecture en verre liquide](screenshots/liquide/face-complet-media.webp) |

#### Panneaux

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Calendrier** | ![Calendrier en Material](screenshots/material/calendrier.webp) | ![Calendrier en verre liquide](screenshots/liquide/calendrier.webp) |
| **Notifications** | ![Notifications en Material](screenshots/material/notifications.webp) | ![Notifications en verre liquide](screenshots/liquide/notifications.webp) |
| **Volume** | ![Volume en Material](screenshots/material/osd.webp) | ![Volume en verre liquide](screenshots/liquide/osd.webp) |

#### Bureau

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Fenêtres** | ![Fenêtres en Material](screenshots/material/fenetres-actives.webp) | ![Fenêtres en verre liquide](screenshots/liquide/fenetres-actives.webp) |
| **Terminal** | ![Terminal en Material](screenshots/material/terminal.webp) | ![Terminal en verre liquide](screenshots/liquide/terminal.webp) |
| **Vue d'ensemble** | ![Vue d'ensemble en Material](screenshots/material/vue-ensemble.webp) | ![Vue d'ensemble en verre liquide](screenshots/liquide/vue-ensemble.webp) |

#### Réglages

| | Material | Verre liquide |
| --- | :---: | :---: |
| **Fond d'écran** | ![Réglages du fond d'écran en Material](screenshots/material/reglages-fond.webp) | ![Réglages du fond d'écran en verre liquide](screenshots/liquide/reglages-fond.webp) |
| **Dynamic Island** | ![Réglages de l'île en Material](screenshots/material/reglages-ile.webp) | ![Réglages de l'île en verre liquide](screenshots/liquide/reglages-ile.webp) |
| **Dock** | ![Réglages du dock en Material](screenshots/material/reglages-dock.webp) | ![Réglages du dock en verre liquide](screenshots/liquide/reglages-dock.webp) |

#### Détails en Material

| Lanceur | Sélecteur de fonds | Notification |
| :---: | :---: | :---: |
| ![Lanceur](screenshots/material/lanceur.webp) | ![Sélecteur de fonds d'écran](screenshots/material/selecteur-fond.webp) | ![Notification](screenshots/material/toast.webp) |

</details>

## Arborescence

![Arborescence du dépôt](docs/arborescence.svg)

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

### 3. Copier la config

Sauvegarde d'abord ta config actuelle.

```bash
git clone https://github.com/Sabi0407/MatxIOS-Hyprland.git
cd MatxIOS-Hyprland
mkdir -p ~/.config/Scripts ~/Pictures/Wallpapers
cp -r hyprland/hypr quickshell ~/.config/
cp -r scripts/. ~/.config/Scripts/
cp wallpapers/* ~/Pictures/Wallpapers/
grep -rlZF /home/your-user ~/.config/hypr ~/.config/quickshell ~/.config/Scripts | xargs -0 -r sed -i "s|/home/your-user|$HOME|g"
```

### 4. Lancer

Ouvre une session Hyprland : l'île démarre toute seule. Choisis un fond avec `Super + W`, les couleurs suivent. Un autre dossier de fonds se choisit dans Réglages › Apparence › Fond d'écran.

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
| `Alt + Espace` | Vue d'ensemble | `Super + L` | Verrouiller |
| `Super + X` | Fermer la fenêtre | `Super + Échap` | Menu d'alimentation |
| `Super + F` | Plein écran | `Super + V` | Fenêtre flottante |

## Crédits

Fait avec [Hyprland](https://hyprland.org), [Quickshell](https://quickshell.org), [matugen](https://github.com/InioX/matugen) et [pywal16](https://github.com/eylles/pywal16). Les fonds d'écran appartiennent à leurs auteurs.
