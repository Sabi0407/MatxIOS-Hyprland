import QtQuick
import "../Singletons"

/**
 * Partage d'écran en cours : point rouge fixe + "Partage". Rappelle que les
 * notifications et les éléments sensibles de l'île sont masqués.
 */
Capsule {
    id: sb

    shown: ScreenShare.active
    width: row.implicitWidth + 18 * s

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 7 * sb.s
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 8 * sb.s
            height: 8 * sb.s
            radius: width / 2
            color: Theme.stateBad
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Partage"
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * sb.s
            font.weight: Font.DemiBold
        }
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 11 * sb.s
            height: 11 * sb.s
            name: "dnd"
            color: Theme.iconDim
            stroke: 1.8
        }
    }
}
