# MatxIOS-Hyprland

Ma config Hyprland sur Arch Linux. Le fond d'écran choisit les couleurs : la barre, le terminal, les dossiers et les bordures suivent.

| Material | Verre liquide |
|---|---|
| ![Accueil Material](screenshots/material/accueil.webp) | ![Accueil verre liquide](screenshots/liquide/accueil.webp) |
| ![Centre de contrôle Material](screenshots/material/centre-controle.webp) | ![Centre de contrôle verre liquide](screenshots/liquide/centre-controle.webp) |
| ![Réglages Material](screenshots/material/reglages.webp) | ![Réglages verre liquide](screenshots/liquide/reglages.webp) |
| ![Lanceur Material](screenshots/material/lanceur.webp) | ![Lanceur verre liquide](screenshots/liquide/lanceur.webp) |

- Dynamic Island : la barre en pilule, faite avec Quickshell
- Deux styles : Material ou verre liquide
- Une fenêtre de Réglages
- Un écran de verrouillage assorti

## Arborescence

Rangé par thème : `hyprland/` (va dans `~/.config/hypr` et `environment.d`), `quickshell/`, `scripts/` (va dans `~/.config/Scripts`), `applis/`, `apparence/` (GTK, Qt), `session/` (shell, services, XDG), `systeme-root/` (réglages de `/etc`).

![Arborescence du dépôt](docs/arborescence.svg)

## Toutes les captures



| Capture            | Material                                                                           | Verre liquide                                                                     |
| ------------------ | ---------------------------------------------------------------------------------- | --------------------------------------------------------------------------------- |
| accueil | ![accueil](screenshots/material/accueil.webp) | ![accueil](screenshots/liquide/accueil.webp) |
| calendrier | ![calendrier](screenshots/material/calendrier.webp) | ![calendrier](screenshots/liquide/calendrier.webp) |
| centre-controle | ![centre-controle](screenshots/material/centre-controle.webp) | ![centre-controle](screenshots/liquide/centre-controle.webp) |
| dock | ![dock](screenshots/material/dock.webp) | — |
| face-barre | ![face-barre](screenshots/material/face-barre.webp) | ![face-barre](screenshots/liquide/face-barre.webp) |
| face-bubble | ![face-bubble](screenshots/material/face-bubble.webp) | ![face-bubble](screenshots/liquide/face-bubble.webp) |
| face-complet | ![face-complet](screenshots/material/face-complet.webp) | ![face-complet](screenshots/liquide/face-complet.webp) |
| face-complet-heure | ![face-complet-heure](screenshots/material/face-complet-heure.webp) | ![face-complet-heure](screenshots/liquide/face-complet-heure.webp) |
| face-complet-media | ![face-complet-media](screenshots/material/face-complet-media.webp) | ![face-complet-media](screenshots/liquide/face-complet-media.webp) |
| fenetres-actives | ![fenetres-actives](screenshots/material/fenetres-actives.webp) | ![fenetres-actives](screenshots/liquide/fenetres-actives.webp) |
| lanceur | ![lanceur](screenshots/material/lanceur.webp) | ![lanceur](screenshots/liquide/lanceur.webp) |
| notifications | ![notifications](screenshots/material/notifications.webp) | ![notifications](screenshots/liquide/notifications.webp) |
| osd | ![osd](screenshots/material/osd.webp) | ![osd](screenshots/liquide/osd.webp) |
| reglages | ![reglages](screenshots/material/reglages.webp) | ![reglages](screenshots/liquide/reglages.webp) |
| reglages-fond | ![reglages-fond](screenshots/material/reglages-fond.webp) | ![reglages-fond](screenshots/liquide/reglages-fond.webp) |
| reglages-ile | ![reglages-ile](screenshots/material/reglages-ile.webp) | ![reglages-ile](screenshots/liquide/reglages-ile.webp) |
| reglages-dock | ![reglages-dock](screenshots/material/reglages-dock.webp) | ![reglages-dock](screenshots/liquide/reglages-dock.webp) |
| selecteur-fond | ![selecteur-fond](screenshots/material/selecteur-fond.webp) | ![selecteur-fond](screenshots/liquide/selecteur-fond.webp) |
| terminal | ![terminal](screenshots/material/terminal.webp) | ![terminal](screenshots/liquide/terminal.webp) |
| toast | ![toast](screenshots/material/toast.webp) | ![toast](screenshots/liquide/toast.webp) |
| verrouillage | ![verrouillage](screenshots/material/verrouillage.webp) | ![verrouillage](screenshots/liquide/verrouillage.webp) |
| vue-ensemble | ![vue-ensemble](screenshots/material/vue-ensemble.webp) | ![vue-ensemble](screenshots/liquide/vue-ensemble.webp) |

## Paquets à installer

Pour Arch Linux, avec `yay` pour les paquets AUR. Dépôts officiels :

```
sudo pacman -S hyprland hypridle hyprlock hyprsunset hyprpicker hyprpolkitagent xdg-desktop-portal-hyprland xdg-desktop-portal-gtk quickshell matugen kitty thunar thunar-volman tumbler gvfs gvfs-smb ffmpegthumbnailer mpv mpv-mpris zathura zathura-pdf-mupdf imv fastfetch micro bat btop grim slurp satty wl-clipboard cliphist wtype tesseract tesseract-data-fra tesseract-data-eng imagemagick ffmpeg gpu-screen-recorder jq rsync inotify-tools libnotify qpdf ghostscript zenity pipewire pipewire-pulse wireplumber playerctl brightnessctl ddcutil networkmanager bluez bluez-utils upower power-profiles-daemon udiskie numlockx qt5ct qt6ct kvantum adw-gtk-theme papirus-icon-theme qt5-wayland qt6-wayland ttf-jetbrains-mono-nerd ttf-firacode-nerd ttf-nerd-fonts-symbols noto-fonts noto-fonts-emoji python-pillow python-numpy python-cryptography python-fido2 python-gobject python-colorthief
```

AUR :

```
yay -S python-pywal16 python-haishoku papirus-folders-git python-segno
```

Facultatifs : `walcord` (thème Discord) et `python-pywalfox` (thème Firefox), aussi dans l'AUR.

## Installation

1. Installe les paquets de la section précédente.
2. Copie les dossiers dans `~/.config` (sauvegarde le tien d'abord) :

```
git clone https://github.com/Sabi0407/MatxIOS-Hyprland.git
cp -r MatxIOS-Hyprland/hyprland/hypr MatxIOS-Hyprland/quickshell ~/.config/
mkdir -p ~/.config/Scripts && cp -r MatxIOS-Hyprland/scripts/. ~/.config/Scripts/
```

3. Remplace `/home/your-user` par ton dossier personnel.
4. Lance `~/.config/quickshell/dynamique-island/launch.sh`, puis choisis un fond avec Super + W.
