// Bouchon du banc d'essai : remplace Singletons/AlbumAccent.qml DANS LA COPIE du banc seulement (jamais dans l'île).
// Le vrai suit la pochette de l'album en cours, lance un processus et repeint la bordure des fenêtres dans Hyprland :
// en double, il se battrait avec l'île. Ici : aucune pochette suivie, donc les couleurs du fond d'écran (comme sans musique).
pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property string color: ""
}
