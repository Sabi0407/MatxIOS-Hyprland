# Ma config Hyprland

C'est ma session Hyprland sur Arch Linux. Je l'ai faite pour qu'elle soit belle, lisible et cohérente. Tout part d'une idée : **le fond d'écran décide des couleurs**. Tu changes de fond, et le shell, le terminal, les dossiers, les bordures et même Firefox suivent.

Le cœur, c'est une barre-pilule en haut de l'écran que j'appelle la **Dynamic Island**. Elle gère l'heure, les notifications, le lanceur, le volume, le centre de contrôle et l'écran de verrouillage. Elle est écrite avec Quickshell.

| Ce que j'utilise | Pour quoi faire |
|---|---|
| Hyprland (config en Lua) | le compositeur |
| Quickshell | la Dynamic Island, le dock, les Réglages, le verrouillage |
| matugen et pywal | les couleurs tirées du fond d'écran |
| kitty, Thunar, mpv, zathura, imv | terminal, fichiers, vidéo, PDF, images |
| Papirus | les icônes, avec des dossiers qui changent de couleur |

## Aperçu

![Accueil en Material](screenshots/material/accueil.webp)

Un bureau propre : l'heure en haut, un dock discret en bas, le volume en bas à droite. Le reste apparaît quand tu en as besoin.

## Deux styles : Material et verre liquide

Je peux basculer entre deux looks, depuis les Réglages.

- **Material** : des surfaces pleines, sombres, nettes. Rien ne bouge derrière le texte.
- **Verre liquide** : des surfaces floues et translucides, comme du verre givré, avec un liseré lumineux sur les bords.

Dans les deux cas, le texte doit rester lisible quel que soit le fond. Pour ça, l'opacité s'adapte à la luminosité de ton fond d'écran. Les fenêtres (terminal, Thunar, Réglages) ont toutes la même transparence : 78 %.

| Material | Verre liquide |
|---|---|
| ![Accueil Material](screenshots/material/accueil.webp) | ![Accueil verre liquide](screenshots/liquide/accueil.webp) |

## La Dynamic Island

Elle a trois faces. Tu choisis celle que tu préfères dans les Réglages.

| | Material | Verre liquide |
|---|---|---|
| **Complet** | ![Complet Material](screenshots/material/face-complet-heure.webp) | ![Complet verre liquide](screenshots/liquide/face-complet.webp) |
| **Bubble** | ![Bubble Material](screenshots/material/face-bubble.webp) | ![Bubble verre liquide](screenshots/liquide/face-bubble.webp) |
| **Barre** | ![Barre Material](screenshots/material/face-barre.webp) | ![Barre verre liquide](screenshots/liquide/face-barre.webp) |

En version Complet, l'île affiche aussi ce qui joue en ce moment, avec la pochette, le titre et les commandes :

![Complet avec un média](screenshots/material/face-complet-media.webp)

### Les cartes

Un clic ou un survol ouvre une carte sous l'île.

| | Material | Verre liquide |
|---|---|---|
| **Calendrier** | ![Calendrier Material](screenshots/material/calendrier.webp) | ![Calendrier verre liquide](screenshots/liquide/calendrier.webp) |
| **Notifications** | ![Notifications Material](screenshots/material/notifications.webp) | ![Notifications verre liquide](screenshots/liquide/notifications.webp) |
| **Centre de contrôle** | ![Centre de contrôle Material](screenshots/material/centre-controle.webp) | ![Centre de contrôle verre liquide](screenshots/liquide/centre-controle.webp) |
| **Volume** | ![Volume Material](screenshots/material/osd.webp) | ![Volume verre liquide](screenshots/liquide/osd.webp) |

Les notifications s'affichent aussi en petit bandeau, le temps de les lire :

![Notification Material](screenshots/material/toast.webp)

Un média qui joue, quand tu survoles l'île :

| Material | Verre liquide |
|---|---|
| ![Capture à venir](screenshots/a-venir/a-venir.webp) | ![Capture à venir](screenshots/a-venir/a-venir.webp) |
<!-- À FAIRE : screenshots/material/media-survol.webp et screenshots/liquide/media-survol.webp, puis remplace les deux liens ci-dessus -->

## Le dock et le lanceur

Le dock se tient en bas, au milieu. Tu choisis ses boutons et leur ordre dans les Réglages.

![Dock](screenshots/material/dock.webp)

Le lanceur cherche tes applis, même si tu te trompes un peu dans le nom. Il sait aussi faire des calculs, des conversions et chercher un fichier.

| Material | Verre liquide |
|---|---|
| ![Lanceur Material](screenshots/material/lanceur.webp) | ![Lanceur verre liquide](screenshots/liquide/lanceur.webp) |

Le sélecteur de fond d'écran s'ouvre au même endroit :

| Material | Verre liquide |
|---|---|
| ![Sélecteur Material](screenshots/material/selecteur-fond.webp) | ![Sélecteur verre liquide](screenshots/liquide/selecteur-fond.webp) |

La vue d'ensemble montre tes fenêtres, bureau par bureau :

![Vue d'ensemble](screenshots/material/vue-ensemble.webp)

## Les fenêtres

Terminal, fichiers et navigateur partagent les mêmes couleurs et la même transparence.

![Fenêtres actives en Material](screenshots/material/fenetres-actives.webp)

![Terminal en Material](screenshots/material/terminal.webp)

| Fenêtres actives, verre liquide |
|---|
| ![Capture à venir](screenshots/a-venir/a-venir.webp) |
<!-- À FAIRE : screenshots/liquide/fenetres-actives.webp (kitty + Thunar côte à côte), puis remplace le lien ci-dessus -->

## Les Réglages

Une seule fenêtre pour tout régler : style, fond, île, dock, fenêtres, son, écrans, verrouillage. Chaque page a une courte aide quand tu survoles un réglage.

![Réglages en Material](screenshots/material/reglages.webp)
![Réglages en verre liquide](screenshots/liquide/reglages.webp)

Les pages que j'aime le plus :

| Page | Material | Verre liquide |
|---|---|---|
| **Fond d'écran** : choix du fond et rotation automatique | ![Capture à venir](screenshots/a-venir/a-venir.webp) | ![Capture à venir](screenshots/a-venir/a-venir.webp) |
| **Dynamic Island** : face, échelle, opacité | ![Capture à venir](screenshots/a-venir/a-venir.webp) | ![Capture à venir](screenshots/a-venir/a-venir.webp) |
| **Fenêtres › Transparence** : flou et verre liquide | ![Capture à venir](screenshots/a-venir/a-venir.webp) | ![Capture à venir](screenshots/a-venir/a-venir.webp) |
| **Dock** : boutons, ordre, lanceurs perso | ![Capture à venir](screenshots/a-venir/a-venir.webp) | ![Capture à venir](screenshots/a-venir/a-venir.webp) |
| **Centre et notifications** : tuiles et règles | ![Capture à venir](screenshots/a-venir/a-venir.webp) | ![Capture à venir](screenshots/a-venir/a-venir.webp) |
| **Raccourcis** : tous les raccourcis clavier | ![Capture à venir](screenshots/a-venir/a-venir.webp) | ![Capture à venir](screenshots/a-venir/a-venir.webp) |
| **MAJ** : mises à jour, nettoyage, sauvegardes | ![Capture à venir](screenshots/a-venir/a-venir.webp) | ![Capture à venir](screenshots/a-venir/a-venir.webp) |
| **Météo** : ville et effets à l'écran | ![Capture à venir](screenshots/a-venir/a-venir.webp) | ![Capture à venir](screenshots/a-venir/a-venir.webp) |
<!-- À FAIRE, pour chaque ligne : dépose screenshots/material/reglages-<page>.png et screenshots/liquide/reglages-<page>.png, puis remplace les liens.
     Noms prévus : reglages-fond, reglages-ile, reglages-transparence, reglages-dock, reglages-centre, reglages-raccourcis, reglages-maj, reglages-meteo -->

## L'écran de verrouillage

Il est fait avec Quickshell, comme le reste. Tu peux régler l'horloge, le flou et le fond depuis les Réglages, avec un aperçu en direct.

| Material | Verre liquide |
|---|---|
| ![Verrouillage Material](screenshots/material/verrouillage.webp) | ![Verrouillage verre liquide](screenshots/liquide/verrouillage.webp) |

Ces deux captures sont un aperçu : il y a une légende en bas qui n'existe pas sur le vrai écran.

## Quand le fond change, tout change

Je change de fond d'écran, et en quelques secondes :

- l'île, les bordures de fenêtres et le terminal prennent les nouvelles couleurs ;
- les dossiers Papirus prennent la teinte dominante du fond ;
- GTK, Qt, mpv, zathura, Spotify et Firefox suivent aussi.

Un fond rouge donne des dossiers rouges. Un fond de ciel bleu donne des dossiers bleus. Si le fond est presque gris, les dossiers restent gris.

## Structure du dépôt

Le dépôt reproduit mon dossier personnel : `.config/` se copie dans `~/.config`, le reste va à la racine ou dans `/etc`. Chaque application a son dossier, au même nom que dans `~/.config`.

![Arborescence du dépôt](docs/arborescence.svg)

Le schéma se modifie dans [Excalidraw](https://excalidraw.com) : ouvre `docs/arborescence.excalidraw`.

| Je veux… | Dossier | Programme |
|---|---|---|
| ouvrir une image | `mimeapps.list` | imv (il parcourt tout le dossier) |
| lire un PDF | `zathura/` | zathura |
| regarder une vidéo | `mpv/` | mpv, avec uosc |
| taper des commandes | `kitty/` | kitty |
| parcourir mes fichiers | `Thunar/`, `yazi/` | Thunar, yazi |
| changer de style ou de fond | `quickshell/` | la Dynamic Island |
| régler les fenêtres et les raccourcis | `hypr/` | Hyprland |

## Installation et fichiers

Il n'y a pas de script d'installation tout-en-un. C'est une config perso, pas un produit. Tu peux t'en servir comme modèle.

Où tout se range :

| Dossier | Contenu |
|---|---|
| `~/.config/hypr` | Hyprland (fichiers Lua : raccourcis, règles de fenêtres, apparence) |
| `~/.config/quickshell/dynamique-island` | la Dynamic Island et tout ce qui va avec |
| `~/.config/Scripts` | les scripts (couleurs, fond d'écran, système) |

Pour essayer :

1. Installe Hyprland, Quickshell, matugen et pywal.
2. Copie les trois dossiers ci-dessus dans `~/.config`.
3. Lance l'île avec `launch.sh` dans son dossier.
4. Choisis un fond d'écran : les couleurs se génèrent toutes seules.

<!-- À COMPLÉTER : la liste exacte des paquets et l'ordre de démarrage au lancement de la session -->

Les versions que j'utilise : Hyprland 0.57, Quickshell 0.3, matugen 4.2, kitty 0.51, Thunar 4.20, mpv 0.42.

### À savoir

- Dans cette copie, les cartes liées à mon serveur maison (Jellyfin, Homepage, santé des serveurs, sauvegardes) sont **vides** : elles ne montrent rien et ne font rien. Le reste de l'île marche normalement.
- `wallpapers/` ne contient que 4 fonds pour essayer. Ce sont des images d'autres artistes : vérifie leur licence avant de les réutiliser.
- Les adresses, noms de domaine et chemins perso ont été remplacés par des exemples (`example.com`, `192.0.2.x`, `/home/your-user`).

## Crédits

- [Quickshell](https://quickshell.org) pour le shell, [Hyprland](https://hypr.land) pour le compositeur.
- [uosc](https://github.com/tomasklaen/uosc) pour l'interface de mpv, [matugen](https://github.com/InioX/matugen) et [pywal16](https://github.com/eylles/pywal16) pour les couleurs, [Papirus](https://github.com/PapirusDevelopmentTeam/papirus-icon-theme) pour les icônes, [adw-gtk3](https://github.com/lassekongo83/adw-gtk3) pour GTK.

## Captures qui restent à prendre

Les emplacements gris « Capture à venir » ci-dessus. Pour en remplir un : dépose ta capture dans `screenshots/material/` ou `screenshots/liquide/` avec le nom prévu dans le commentaire HTML juste en dessous, puis change le lien. Pour voir ce qui manque :

```
grep -n "!\[Capture à venir\]" README.md
```
