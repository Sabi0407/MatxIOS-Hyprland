import QtQuick
import Quickshell.Widgets
import "../Singletons"

/**
 * Conteneur des listes et réglages des fenêtres de l'île (Archiver, Fusion vidéo). Material : grand bloc tonal aux coins de 24, sans bord.
 * Verre liquide (iOS) : carte groupée sans bord. Rogne ses enfants aux coins arrondis. `s` : échelle de la fenêtre.
 */
ClippingRectangle {
    id: card

    property real s: 1
    // Coins sur l'échelle du style (22/12/2026) : 28 en Material, 20 en verre liquide (liste groupée iOS, sans bord).
    radius: Ui.shape(Ui.material ? 24 : 20) * s
    color: Ui.card
    border.width: 0
    border.color: Ui.cardRim
}
