import QtQuick
import "../Singletons"

/**
 * Ligne d'information des pages d'outils (Réseau, Sauvegarde USB) : icône et
 * libellé à gauche, valeur en gras à droite. `valueColor` sert aux valeurs
 * qualifiées (Theme.stateGood / stateMid / stateBad).
 */
Item {
    id: info

    property real s: 1
    property string glyph: ""
    property string label: ""
    property string value: ""
    property color valueColor: Theme.cream
    /** Ligne cliquable (survol + clic) : sert à ouvrir un détail, par ex. le journal en direct d'une mise à jour. */
    property bool clickable: false
    signal clicked()

    width: parent ? parent.width : 0
    height: 32 * info.s

    Rectangle {
        anchors.fill: parent
        anchors.leftMargin: 6 * info.s
        anchors.rightMargin: 6 * info.s
        radius: Ui.shape(8)
        color: Ui.tonalHover
        opacity: info.clickable && hoverArea.containsMouse ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    }
    MouseArea {
        id: hoverArea
        anchors.fill: parent
        z: 5
        enabled: info.clickable
        hoverEnabled: true
        cursorShape: info.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: info.clicked()
    }

    Row {
        anchors.left: parent.left
        anchors.leftMargin: 14 * info.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: 10 * info.s
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 15 * info.s
            height: 15 * info.s
            name: info.glyph
            color: Theme.iconDim
            stroke: 1.8
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: info.label
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 11.5 * info.s
        }
    }

    Text {
        anchors.right: parent.right
        anchors.rightMargin: 14 * info.s
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, info.width * 0.6)
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
        text: info.value
        color: info.valueColor
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        font.family: Theme.font
        font.weight: Font.DemiBold
        font.pixelSize: 12 * info.s
        font.features: { "tnum": 1 }
    }
}
