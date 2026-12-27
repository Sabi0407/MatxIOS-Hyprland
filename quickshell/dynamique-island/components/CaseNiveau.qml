import QtQuick
import "../Singletons"

/** Case d'un niveau : nom, précision à droite et barre (`bad` : en rouge). */
Case {
    id: tile

    property string name: ""
    property string info: ""
    property color infoInk: bad ? Theme.stateBad : Theme.subtle
    property real frac: 0
    property bool bad: false

    height: 52 * s
    radius: 14 * s

    Text {
        id: infoText
        anchors.right: parent.right
        anchors.rightMargin: 14 * tile.s
        anchors.baseline: title.baseline
        text: tile.info
        color: tile.infoInk
        font.family: Theme.font
        font.pixelSize: 10 * tile.s
        font.weight: Font.Medium
        font.features: { "tnum": 1 }
    }
    Text {
        id: title
        anchors.left: parent.left
        anchors.leftMargin: 14 * tile.s
        anchors.right: infoText.left
        anchors.rightMargin: 8 * tile.s
        anchors.top: parent.top
        anchors.topMargin: 11 * tile.s
        elide: Text.ElideRight
        text: tile.name
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 11.5 * tile.s
        font.weight: Font.DemiBold
    }

    Jauge {
        s: tile.s
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 14 * tile.s
        anchors.rightMargin: 14 * tile.s
        anchors.bottomMargin: 12 * tile.s
        frac: tile.frac
        bad: tile.bad
    }
}
