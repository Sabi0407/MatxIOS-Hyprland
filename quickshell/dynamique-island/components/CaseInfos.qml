import QtQuick
import "../Singletons"

/** Case d'informations : une ligne par paire [nom, valeur]. */
Case {
    id: tile

    property var rows: []

    height: col.implicitHeight + 12 * s

    Column {
        id: col
        y: 6 * tile.s
        width: parent.width

        Repeater {
            model: tile.rows

            Item {
                id: row
                required property var modelData
                width: col.width
                height: 26 * tile.s

                Text {
                    id: name
                    anchors.left: parent.left
                    anchors.leftMargin: 14 * tile.s
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, row.width * 0.6)
                    elide: Text.ElideRight
                    text: row.modelData[0]
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10.5 * tile.s
                    font.weight: Font.Medium
                }
                Text {
                    anchors.left: name.right
                    anchors.leftMargin: 10 * tile.s
                    anchors.right: parent.right
                    anchors.rightMargin: 14 * tile.s
                    anchors.baseline: name.baseline
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideMiddle
                    text: row.modelData[1]
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11 * tile.s
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }
    }
}
