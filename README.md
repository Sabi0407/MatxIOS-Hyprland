# MatxIOS-Hyprland

Ma session **Hyprland** sur Arch Linux. Une seule idée : **le fond d'écran choisit les couleurs**. Je change de fond, et tout suit : la barre, le terminal, les dossiers, les bordures, même Firefox.

| Material | Verre liquide |
|---|---|
| ![Accueil Material](screenshots/material/accueil.webp) | ![Accueil verre liquide](screenshots/liquide/accueil.webp) |

## Ce qu'il y a dedans

- **Dynamic Island** : une barre en forme de pilule, en haut de l'écran. Elle gère l'heure, les notifications, le lanceur, le volume et le verrouillage. Elle est faite avec Quickshell.
- **Couleurs automatiques** : matugen et pywal tirent la palette du fond. Les dossiers Papirus prennent sa teinte.
- **Deux styles** : *Material* (plein, net) ou *verre liquide* (flou, translucide). Le texte reste lisible dans les deux.
- **Réglages** : une seule fenêtre pour le style, le fond, le dock, les écrans et le verrouillage.
- **Lanceur** : il pardonne les fautes de frappe, calcule, convertit et cherche tes fichiers.
- **Verrouillage maison**, aux mêmes couleurs que le reste.

## En images

| | Material | Verre liquide |
|---|---|---|
| **Centre de contrôle** | ![Centre de contrôle Material](screenshots/material/centre-controle.webp) | ![Centre de contrôle verre liquide](screenshots/liquide/centre-controle.webp) |
| **Lanceur** | ![Lanceur Material](screenshots/material/lanceur.webp) | ![Lanceur verre liquide](screenshots/liquide/lanceur.webp) |
| **Réglages** | ![Réglages Material](screenshots/material/reglages.webp) | ![Réglages verre liquide](screenshots/liquide/reglages.webp) |
| **Verrouillage** | ![Verrouillage Material](screenshots/material/verrouillage.webp) | ![Verrouillage verre liquide](screenshots/liquide/verrouillage.webp) |

Terminal, fichiers et navigateur ont la même transparence (78 %) :

![Fenêtres](screenshots/material/fenetres-actives.webp)

## Ce que j'utilise

| | |
|---|---|
| Compositeur | Hyprland 0.57, config en Lua |
| Shell | Quickshell 0.3 |
| Couleurs | matugen 4.2 et pywal |
| Terminal | kitty, zsh avec p10k |
| Fichiers | Thunar, yazi |
| Vidéo, PDF, images | mpv avec uosc, zathura, imv |
| Icônes et thèmes | Papirus, adw-gtk3, Kvantum |

## Mes raccourcis

| Touches | Ce que ça fait |
|---|---|
| `Super` + `Entrée` | ouvre le terminal |
| `Super` + `Tab` | ouvre le lanceur |
| `Super` + `W` | choisit un fond d'écran |
| `Super` + `E` | ouvre les fichiers |
| `Super` + `C` | historique du presse-papier |
| `Super` + `S` | capture d'écran |
| `Super` + `F` | plein écran |
| `Super` + `X` | ferme la fenêtre |
| `Super` + `Échap` ×3 | éteint, avec 5 secondes pour annuler |

Tous les autres sont dans `.config/hypr/configs/keybindings.lua`.

## Où est quoi

```
MatxIOS-Hyprland/
├── .config/                       à copier dans ~/.config
│   ├── hypr/                      Hyprland : raccourcis, règles, apparence
│   ├── quickshell/                la Dynamic Island et le verrouillage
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
<summary>Voir le schéma complet</summary>

![Arborescence du dépôt](docs/arborescence.svg)

Le schéma se modifie dans [Excalidraw](https://excalidraw.com) : ouvre `docs/arborescence.excalidraw`.

</details>

## Pour l'essayer

Il n'y a pas de script d'installation : c'est une config perso, prends-la comme modèle.

1. Installe Hyprland, Quickshell, matugen, pywal, kitty, Thunar, mpv, zathura, imv et Papirus.
2. Récupère le dépôt et copie les dossiers dans `~/.config` (sauvegarde le tien d'abord) :

```
git clone https://github.com/Sabi0407/MatxIOS-Hyprland.git
cp -r MatxIOS-Hyprland/.config/{hypr,quickshell,Scripts} ~/.config/
```

3. Remplace `/home/your-user` par ton dossier personnel dans les fichiers copiés.
4. Lance l'île avec `~/.config/quickshell/dynamique-island/launch.sh`, puis choisis un fond avec `Super` + `W` : les couleurs se génèrent toutes seules.

## À savoir

- Les cartes liées à mon serveur maison (Jellyfin, Homepage, sauvegardes, santé des serveurs) sont **vides** ici. Le reste de l'île marche normalement.
- Les adresses, domaines et chemins perso sont remplacés par des exemples (`example.com`, `192.0.2.x`, `/home/your-user`).
- `wallpapers/` contient 4 fonds pour essayer. Ce sont des images d'autres artistes : vérifie leur licence avant de les réutiliser.

## Merci à

[Quickshell](https://quickshell.org) et [Hyprland](https://hypr.land), [matugen](https://github.com/InioX/matugen), [pywal16](https://github.com/eylles/pywal16), [uosc](https://github.com/tomasklaen/uosc), [Papirus](https://github.com/PapirusDevelopmentTeam/papirus-icon-theme) et [adw-gtk3](https://github.com/lassekongo83/adw-gtk3).
