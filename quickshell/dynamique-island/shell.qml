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
 */
ShellRoot {
    LazyLoader {
        active: true
        source: "file://" + Quickshell.shellDir + "/Racine.qml"
    }
}
