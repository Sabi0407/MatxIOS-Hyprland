import QtQuick
import "../Singletons"

/**
 * Remplissage de barre de progression au dégradé de la carte wifi
 * (vermDeep → vermLit, horizontal) : à utiliser comme enfant d'une piste
 * `Theme.threadBg`, pour que toutes les barres de l'île partagent le même
 * rendu.
 */
Rectangle {
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: Theme.vermDeep }
        GradientStop { position: 1.0; color: Theme.vermLit }
    }
}
