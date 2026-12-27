import QtQuick
import "../Singletons"

/** Case d'une mesure : la valeur, et son nom dessous. */
Case {
    id: tile

    property string value: ""
    property string label: ""
    property color ink: Theme.cream

    height: 52 * s

    Column {
        anchors.centerIn: parent
        spacing: 2 * tile.s

        Text {
            width: tile.width - 10 * tile.s
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: tile.value
            color: tile.ink
            font.family: Theme.font
            font.pixelSize: 13 * tile.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            width: tile.width - 10 * tile.s
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: tile.label
            color: tile.lit ? Theme.cream : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10 * tile.s
            font.weight: Font.Medium
        }
    }
}
