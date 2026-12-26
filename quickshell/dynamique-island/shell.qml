//@ pragma UseQApplication

import QtQuick
import Quickshell

/**
 * Racine minimale de l'île. La vraie racine est Racine.qml, chargée par une adresse file:// pour que Qt garde le QML
 * compilé en cache disque (~/.cache/quickshell/qmlcache). Chargés par l'adresse interne qs:@/qs/ de Quickshell (imports
 * relatifs depuis shell.qml), les fichiers étaient refusés par ce cache (« fichier local seulement ») : les 345 fichiers
 * de l'île étaient recompilés à chaque démarrage, soit ~1,7 s de plus à chaque ouverture de session (mesuré le 25/12/2026).
 *
 * Ne rien importer de l'île ici : un Singleton chargé à la fois par qs: et par file:// existerait en deux exemplaires.
 * Conséquence voulue : Quickshell ne recharge plus l'île à chaud quand un de ses fichiers change (le rechargement à chaud
 * cassait l'agent polkit et faisait planter l'île) ; ile-deploy.sh la redémarre en entier.
 *
 * Le fond d'écran d'abord (26/12/2026) : components/WallpaperLayer.qml est chargé seul (quelques dizaines de ms), le reste
 * de l'île seulement une fois une image affichée, au plus tard 600 ms après le démarrage. Avant, le fond n'apparaissait
 * qu'à la fin du chargement complet (~1,5 s) : à l'ouverture de session on voyait le fond gris de Hyprland tout ce temps.
 * Même adresse file:// que Racine.qml, donc mêmes singletons. L'adresse de Racine.qml n'est donnée qu'au lancement : un
 * LazyLoader inactif dont la source est déjà posée compile quand même toute l'île au démarrage (1,1 s mesurées), ce qui
 * retardait d'autant le fond.
 */
ShellRoot {
    id: coque

    function lancerIle() {
        if (racine.active)
            return;
        racine.source = "file://" + Quickshell.shellDir + "/Racine.qml";
        racine.active = true;
    }

    LazyLoader {
        id: fond
        active: true
        source: "file://" + Quickshell.shellDir + "/components/WallpaperLayer.qml"
    }
    LazyLoader {
        id: racine
        active: false
    }
    // 80 ms après la première image (le temps qu'elle soit vraiment à l'écran) : charger Racine bloque l'île ~1,4 s
    Timer {
        interval: 80
        running: !racine.active && fond.item !== null && fond.item.pret === true
        onTriggered: coque.lancerIle()
    }
    // Pas d'image (fichier absent, image illisible) : on n'attend pas plus
    Timer {
        interval: 600
        running: !racine.active
        onTriggered: coque.lancerIle()
    }
}
