import QtQuick
import "../Singletons"

/**
 * Note d'une page de Réglages (explication, liste vide, message) : un seul style partout, le même que la note d'un
 * ReglagesGroupe (22/12/2026). `bad: true` = message d'erreur, en rouge. Les autres propriétés de Text restent libres
 * (largeur, ancres, retour à la ligne, texte).
 */
Text {
    property bool bad: false
    color: bad ? Theme.stateBad : Theme.subtle
    font.family: Theme.fontUi
    font.pixelSize: 11
    lineHeight: 1.2
}
