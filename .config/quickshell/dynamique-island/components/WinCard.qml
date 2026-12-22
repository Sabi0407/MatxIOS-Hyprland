import QtQuick
import Quickshell.Widgets
import "../Singletons"

/**
 * Conteneur des listes et réglages des fenêtres de l'île (Archiver, Fusion vidéo). Material : grand bloc tonal aux coins de 24, sans bord.
 * Verre liquide (iOS) : carte groupée aux coins de 14 et bord fin. Rogne ses enfants aux coins arrondis. `s` : échelle de la fenêtre.
 */
ClippingRectangle {
    id: card

    property real s: 1
    radius: (Ui.material ? 24 : 14) * s
    color: Ui.card
    border.width: Ui.material ? 0 : 1
    border.color: Ui.cardRim
}
