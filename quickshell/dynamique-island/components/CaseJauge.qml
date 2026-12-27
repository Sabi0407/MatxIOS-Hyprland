import QtQuick
import "../Singletons"

/** Case d'une mesure avec sa barre : nom et précision en haut, grande valeur, niveau en bas (`bad` : en rouge). */
Case {
    id: tile

    property string label: ""
    property string note: ""
    property color noteInk: Theme.subtle
    property string value: ""
    property string unit: ""
    property real frac: 0
    property bool bad: false
    /** Trois cases sur la largeur : marges et chiffre un peu plus petits. */
    readonly property real pad: (width < 110 * s ? 11 : 14) * s

    height: 84 * s

    Text {
        id: noteText
        anchors.right: parent.right
        anchors.rightMargin: tile.pad
        anchors.baseline: name.baseline
        text: tile.note
        color: tile.noteInk
        font.family: Theme.font
        font.pixelSize: 10 * tile.s
        font.weight: Font.Medium
        font.features: { "tnum": 1 }
    }
    Text {
        id: name
        anchors.left: parent.left
        anchors.leftMargin: tile.pad
        anchors.right: noteText.left
        anchors.rightMargin: 6 * tile.s
        anchors.top: parent.top
        anchors.topMargin: 11 * tile.s
        elide: Text.ElideRight
        text: tile.label
        color: Theme.subtle
        font.family: Theme.font
        font.pixelSize: 10 * tile.s
        font.weight: Font.Medium
    }
    Text {
        id: big
        anchors.left: name.left
        anchors.top: name.bottom
        anchors.topMargin: 3 * tile.s
        text: tile.value
        color: tile.bad ? Theme.stateBad : Theme.cream
        font.family: Theme.font
        font.pixelSize: (tile.width < 110 * tile.s ? 20 : 24) * tile.s
        font.weight: Font.DemiBold
        font.letterSpacing: -0.3 * tile.s
        font.features: { "tnum": 1 }
    }
    Text {
        anchors.left: big.right
        anchors.leftMargin: 3 * tile.s
        anchors.baseline: big.baseline
        text: tile.unit
        color: Theme.subtle
        font.family: Theme.font
        font.pixelSize: 12 * tile.s
        font.weight: Font.DemiBold
    }

    Jauge {
        s: tile.s
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: tile.pad
        anchors.rightMargin: tile.pad
        anchors.bottomMargin: 13 * tile.s
        frac: tile.frac
        bad: tile.bad
    }
}
