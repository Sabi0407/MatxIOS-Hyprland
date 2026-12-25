import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Choix du style de l'île avec une miniature par style (comme pocket-dots) : Complet, Bubble, Barre. Les miniatures reprennent
 * la géométrie réelle de l'île (voir IslandMini) : Complet et Bubble sont identiques au repos, la Barre est collée au bord.
 * Un clic applique tout de suite, exactement comme l'ancienne liste déroulante.
 */
Row {
    id: tiles

    property string value: "dynamicv2"
    signal picked(string v)

    readonly property string wall: (curFile.text() || "").trim()
    readonly property bool isImage: /\.(png|jpe?g|webp|bmp|avif)$/i.test(wall)
    readonly property string wallSrc: wall.length === 0 ? ""
        : "file://" + (isImage ? wall : Quickshell.env("HOME") + "/.cache/hyprlock/dynamic-wallpaper.png")

    spacing: 8

    FileView {
        id: curFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island-wallpaper"
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
    }

    Repeater {
        model: [
            { label: "Complet", hint: "survol : carte", value: "dynamicv2" },
            { label: "Bubble", hint: "heure + bulles", value: "minimal" },
            { label: "Barre", hint: "collée en haut", value: "stripmin" }
        ]
        delegate: Item {
            id: tile
            required property var modelData
            readonly property bool on: tiles.value === tile.modelData.value
            width: 124
            height: 96

            Rectangle {
                anchors.fill: parent
                radius: Ui.shape(14)
                color: tile.on ? Qt.alpha(Ui.accent, 0.16) : (ma.containsMouse ? Ui.tonalHover : Ui.tonal)
                border.width: tile.on ? 2 : 1
                border.color: tile.on ? Ui.accent : Ui.cardRim
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }
            // Miniature : un morceau du fond d'écran avec l'île de ce style dessinée dessus.
            Rectangle {
                id: thumb
                x: 6; y: 6
                width: parent.width - 12
                height: 48
                radius: Ui.shape(9)
                clip: true
                color: Theme.cardBot
                Image {
                    anchors.fill: parent
                    source: tiles.wallSrc
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: 260
                }
                IslandMini {
                    face: tile.modelData.value
                    unit: 0.5
                    x: (thumb.width - width) / 2
                    // Même géométrie que la vraie île : la barre est collée au bord, les autres ont une petite marge.
                    y: tile.modelData.value === "stripmin" ? 0 : 5
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.top: thumb.bottom
                anchors.topMargin: 5
                text: tile.modelData.label
                color: tile.on ? Ui.accent : Theme.cream
                font.family: Theme.fontUi
                font.pixelSize: 11
                font.weight: tile.on ? Font.Bold : Font.Medium
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                text: tile.modelData.hint
                color: Theme.subtle
                font.family: Theme.fontUi
                font.pixelSize: 9
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: tiles.picked(tile.modelData.value)
            }
        }
    }
}
