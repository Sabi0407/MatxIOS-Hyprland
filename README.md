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

![Arborescence du dépôt](docs/arborescence.svg)

## Installation

1. Installe Hyprland, Quickshell, matugen, pywal, kitty, Thunar, mpv, zathura, imv et Papirus.
2. Copie les dossiers dans `~/.config` (sauvegarde le tien d'abord) :

```
git clone https://github.com/Sabi0407/MatxIOS-Hyprland.git
cp -r MatxIOS-Hyprland/.config/{hypr,quickshell,Scripts} ~/.config/
```

3. Remplace `/home/your-user` par ton dossier personnel.
4. Lance `~/.config/quickshell/dynamique-island/launch.sh`, puis choisis un fond avec Super + W.

## À savoir

- Les cartes du serveur maison sont vides ici.
- Adresses et chemins perso remplacés par des exemples.
- Les 4 fonds de `wallpapers/` viennent d'autres artistes : vérifie leur licence.
