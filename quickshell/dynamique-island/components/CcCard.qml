import QtQuick
import "../Singletons"

/**
 * Carte de base des blocs du centre de contrôle (Homelab, Système, Transferts, Presse-papiers, Minuteur) : même fond,
 * même rayon et même survol que les tuiles et le bloc Calendrier, avec un en-tête (pictogramme, titre, résumé à droite).
 * Le contenu se pose dans la zone sous l'en-tête (`body`).
 */
Rectangle {
    id: card

    property real s: 1
    property string title: ""
    property string glyph: ""
    /** Texte à droite de l'en-tête (état résumé). */
    property string summary: ""
    property color summaryColor: Theme.subtle
    property bool clickable: false
    readonly property alias hovered: ma.containsMouse
    default property alias content: body.data
    signal clicked()

    width: parent ? parent.width : 0
    height: parent ? parent.height : 0
    radius: Ui.shape(20) * s
    color: Ui.material ? Qt.alpha(Theme.cream, (clickable && hovered) ? 0.10 : 0.07)
         : (Ui.liquid ? ((clickable && hovered) ? Ui.tileOffHover : Ui.tileOff) : Ui.slab(0.55))
    border.width: Ui.flat ? 0 : 1
    border.color: Ui.liquid ? Ui.tileEdge : Theme.frameBorder
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    clip: true

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: card.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (card.clickable) card.clicked()
    }

    Item {
        id: head
        anchors.top: parent.top
        anchors.topMargin: 8 * card.s
        anchors.left: parent.left
        anchors.leftMargin: 14 * card.s
        anchors.right: parent.right
        anchors.rightMargin: 14 * card.s
        height: 16 * card.s

        GlyphIcon {
            id: headIcon
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 13 * card.s
            height: width
            name: card.glyph
            color: Theme.vermLit
            stroke: 1.9
        }
        Text {
            anchors.left: headIcon.right
            anchors.leftMargin: 7 * card.s
            anchors.verticalCenter: parent.verticalCenter
            text: card.title
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * card.s
            font.weight: Font.DemiBold
        }
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: card.summary
            color: card.summaryColor
            font.family: Theme.font
            font.pixelSize: 10 * card.s
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }
    }

    Item {
        id: body
        anchors.top: head.bottom
        anchors.topMargin: 4 * card.s
        anchors.left: parent.left
        anchors.leftMargin: 14 * card.s
        anchors.right: parent.right
        anchors.rightMargin: 14 * card.s
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 8 * card.s
    }
}
