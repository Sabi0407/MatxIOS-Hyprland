import QtQuick
import "../Singletons"

/**
 * Suggestions du lanceur (champ vide) : une case par appli la plus utilisée, un clic ou Ctrl+1…5.
 * `model` : [{ name, src (icône du thème, "" si inconnue), glyph }]. `picked(i)` au clic. La touche s'affiche au survol.
 */
Item {
    id: sg

    property real s: 1
    property var model: []
    signal picked(int index)

    implicitHeight: 66 * s
    height: implicitHeight

    Row {
        id: row
        spacing: 6 * sg.s

        Repeater {
            model: sg.model

            Case {
                id: cell
                required property var modelData
                required property int index
                s: sg.s
                width: (sg.width - 4 * row.spacing) / 5
                height: sg.height
                clickable: true
                onClicked: sg.picked(cell.index)

                IconTile {
                    id: tile
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 9 * sg.s
                    s: sg.s
                    size: 30
                    lifted: cell.hot
                    bare: true
                    source: cell.modelData.src
                    glyph: cell.modelData.glyph || ""
                    seed: cell.modelData.name
                    forceMaterial: true
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8 * sg.s
                    width: parent.width - 10 * sg.s
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: cell.modelData.name
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10 * sg.s
                    font.weight: Font.DemiBold
                }
                KeyCap {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 5 * sg.s
                    s: sg.s * 0.85
                    text: "⌃" + (cell.index + 1)
                    opacity: cell.hot ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
            }
        }
    }
}
