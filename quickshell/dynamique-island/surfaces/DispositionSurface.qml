pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"
import "../components"

/**
 * Sélecteur de disposition des fenêtres (Super+Y) : cinq schémas en ligne, celui du bureau en couleur. Les fenêtres ne bougent
 * qu'au choix : 1 à 5, clic, ou flèches (Y avance aussi) puis Entrée ; Échap annule. Clavier relayé par IslandOverlay.qml.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13

    readonly property real tileW: 98 * s
    implicitWidth: Dispositions.list.length * tileW + (Dispositions.list.length - 1) * tiles.spacing
    implicitHeight: tiles.height + 9 * s + about.height

    function move(dir) { Dispositions.move(dir); }
    function pick(i) {
        Dispositions.apply(i);
        root.requestClose();
    }
    function activate() { root.pick(Dispositions.index); }

    onActiveChanged: if (active) Dispositions.refresh()
    Component.onCompleted: if (active) Dispositions.refresh()

    Row {
        id: tiles
        anchors.top: parent.top
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8 * root.s

        Repeater {
            model: Dispositions.list

            delegate: Item {
                id: tile
                required property int index
                required property var modelData
                readonly property bool selected: Dispositions.index === tile.index
                readonly property bool isCurrent: Dispositions.current === tile.modelData.key
                width: root.tileW
                height: 82 * root.s

                Rectangle {
                    anchors.fill: parent
                    radius: 16 * root.s
                    color: tile.selected ? Ui.tileOnHover : Ui.tileOff
                    border.width: Ui.flat ? 0 : 1
                    border.color: tile.selected ? Ui.tileOnEdge : Ui.tileEdge
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    Behavior on border.color { ColorAnimation { duration: Motion.fast } }
                }

                /** Petit écran : les fenêtres sont en couleur pour la disposition du bureau. */
                Item {
                    id: schema
                    anchors.top: parent.top
                    anchors.topMargin: 12 * root.s
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 60 * root.s
                    height: 36 * root.s
                    clip: true

                    Repeater {
                        model: tile.modelData.panes
                        delegate: Rectangle {
                            required property var modelData
                            readonly property real gap: 1.5 * root.s
                            x: modelData[0] * schema.width + gap
                            y: modelData[1] * schema.height + gap
                            width: modelData[2] * schema.width - 2 * gap
                            height: modelData[3] * schema.height - 2 * gap
                            radius: 3 * root.s
                            color: tile.isCurrent ? Theme.vermLit : Qt.alpha(Theme.cream, tile.selected ? 0.62 : 0.34)
                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                        }
                    }
                }

                Text {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 10 * root.s
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: tile.width - 8 * root.s
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    text: tile.modelData.label
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.DemiBold
                }

                Text {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.leftMargin: 8 * root.s
                    anchors.topMargin: 6 * root.s
                    text: tile.index + 1
                    color: tile.selected ? Theme.cream : Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 9 * root.s
                    font.weight: Font.Medium
                }

                transform: PressScale { item: tile; pressed: area.pressed }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // Au mouvement et non à l'entrée : l'île qui s'ouvre sous une souris immobile ne change pas la sélection.
                    onPositionChanged: Dispositions.index = tile.index
                    onClicked: root.pick(tile.index)
                }
            }
        }
    }

    Text {
        id: about
        anchors.top: tiles.bottom
        anchors.topMargin: 9 * root.s
        anchors.horizontalCenter: parent.horizontalCenter
        readonly property var item: Dispositions.list[Dispositions.index]
        text: about.item.about + (about.item.key === Dispositions.fallback ? "  ·  par défaut" : "")
        color: Theme.subtle
        font.family: Theme.font
        font.pixelSize: 10.5 * root.s
        font.weight: Font.Medium
    }
}
