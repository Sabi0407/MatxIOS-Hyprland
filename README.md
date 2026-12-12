# MatxIOS-Hyprland

Ma config Hyprland sur Arch Linux. Le fond d'écran choisit les couleurs : quand je change de fond, la barre, le terminal, les dossiers et les bordures suivent.

| Material | Verre liquide |
|---|---|
| ![Accueil Material](screenshots/material/accueil.webp) | ![Accueil verre liquide](screenshots/liquide/accueil.webp) |
| ![Centre de contrôle Material](screenshots/material/centre-controle.webp) | ![Centre de contrôle verre liquide](screenshots/liquide/centre-controle.webp) |
| ![Réglages Material](screenshots/material/reglages.webp) | ![Réglages verre liquide](screenshots/liquide/reglages.webp) |

- Dynamic Island : une barre en pilule en haut de l'écran (heure, notifications, lanceur, volume), faite avec Quickshell.
- Deux styles : Material ou verre liquide.
- Une fenêtre de Réglages pour tout régler.
- Un écran de verrouillage assorti.

## Arborescence

```
MatxIOS-Hyprland/
├── .config/                       à copier dans ~/.config
│   ├── hypr/                      Hyprland
│   ├── quickshell/                Dynamic Island et verrouillage
│   ├── Scripts/                   pywal/ (fond → couleurs), wallpaper/, system/…
│   ├── kitty/ Thunar/ yazi/ …     les applis
│   ├── gtk-3.0/ gtk-4.0/ Kvantum/ les thèmes GTK et Qt
│   └── systemd/ pipewire/ …       ce qui tourne en fond
├── etc/ ly-config/ logind-config/ réglages système
├── wallpapers/ screenshots/ docs/
├── .zshrc .zshenv .p10k.zsh
└── README.md
```

<details>
<summary>Schéma complet</summary>

![Arborescence du dépôt](docs/arborescence.svg)

</details>

## Installation

1. Installe Hyprland, Quickshell, matugen, pywal, kitty, Thunar, mpv, zathura, imv et Papirus.
2. Copie les dossiers dans `~/.config` (sauvegarde le tien d'abord) :

```
git clone https://github.com/Sabi0407/MatxIOS-Hyprland.git
cp -r MatxIOS-Hyprland/.config/{hypr,quickshell,Scripts} ~/.config/
```

3. Remplace `/home/your-user` par ton dossier personnel dans les fichiers copiés.
4. Lance `~/.config/quickshell/dynamique-island/launch.sh`, puis choisis un fond avec Super + W.

## À savoir

- Les cartes du serveur maison (Jellyfin, sauvegardes…) sont vides ici.
- Les adresses et chemins perso sont remplacés par des exemples.
- Les 4 fonds de `wallpapers/` viennent d'autres artistes : vérifie leur licence.

Merci à Quickshell, Hyprland, matugen, pywal16, uosc, Papirus et adw-gtk3.
