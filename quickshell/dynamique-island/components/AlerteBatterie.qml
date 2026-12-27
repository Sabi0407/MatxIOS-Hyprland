import QtQuick
import "../Singletons"

/**
 * Batterie faible (seuils 15, 10, 5 et 3 %, voir battCheck de Racine.qml) : carte au centre de l'écran, au dessin de Super+Y. Elle reste
 * tant que le niveau tient ; Échap, un clic dehors ou « Fermer » la retirent, le seuil suivant la ramène.
 */
CardFrame {
    id: card

    signal dismissed()

    baseRadius: 24
    transformOrigin: Item.Center
    width: 316 * s
    height: col.implicitHeight + 28 * s

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 17 * card.s
        anchors.rightMargin: 17 * card.s
        anchors.topMargin: 15 * card.s
        spacing: 9 * card.s

        PageHead {
            s: card.s
            title: Battery.critical ? "BATTERIE CRITIQUE" : "BATTERIE FAIBLE"
            action: "Fermer"
            onActed: card.dismissed()
        }
        CaseBatterie { s: card.s; width: parent.width }
        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: "Branche le chargeur"
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * card.s
            font.weight: Font.Medium
        }
    }
}
