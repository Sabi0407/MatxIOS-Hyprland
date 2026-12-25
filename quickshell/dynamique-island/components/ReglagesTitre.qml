import QtQuick
import "../Singletons"

/**
 * Sous-titre à l'intérieur d'une page de Réglages (partie d'une page, nom d'un élément mis en avant) : un seul style
 * partout (22/12/2026). Les autres propriétés de Text restent libres.
 */
Text {
    color: Theme.cream
    font.family: Theme.fontUi
    font.pixelSize: 13
    font.weight: Font.DemiBold
}
