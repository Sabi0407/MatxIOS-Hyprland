// Rangée « Suggestions » du lanceur (champ vide) : les applis les plus utilisées en grandes icônes, un clic ou Ctrl+1…5.
import QtQuick
import "../Singletons"

/**
 * `model` : [{ name, src (chemin d'icône du thème, "" si inconnu), glyph }]. `picked(i)` au clic.
 * Chaque case montre sa touche (⌃1…) au survol.
 */
Item {
    id: sg

    property real s: 1
    property var model: []
    signal picked(int index)

    implicitHeight: 60 * s
    height: implicitHeight

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        Repeater {
            model: sg.model
            delegate: Item {
                id: cell
                required property var modelData
                required property int index
                width: sg.width / 5
                height: sg.height
                readonly property bool hot: area.containsMouse

                SelRow {
                    anchors.fill: parent
                    anchors.margins: 2 * sg.s
                    s: sg.s
                    hovered: cell.hot
                }
                IconTile {
                    id: tile
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: parent.top
                    anchors.topMargin: 7 * sg.s
                    s: sg.s
                    size: 32
                    lifted: cell.hot
                    source: cell.modelData.src
                    glyph: cell.modelData.glyph || ""
                    seed: cell.modelData.name
                    forceMaterial: true
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.top: tile.bottom
                    anchors.topMargin: 4 * sg.s
                    width: parent.width - 8 * sg.s
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: cell.modelData.name
                    color: cell.hot ? Theme.cream : Ui.label2
                    font.family: Theme.font
                    font.pixelSize: 9.5 * sg.s
                }
                KeyCap {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: 4 * sg.s
                    anchors.rightMargin: 5 * sg.s
                    s: sg.s * 0.85
                    text: "⌃" + (cell.index + 1)
                    opacity: cell.hot ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
                transform: PressScale { item: cell; pressed: area.pressed }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: sg.picked(cell.index)
                }
            }
        }
    }
}
