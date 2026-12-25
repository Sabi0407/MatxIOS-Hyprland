import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Choix du style de l'interface en deux vignettes (22/12/2026) : Material (surfaces pleines, façon Android) et Verre liquide
 * (surfaces translucides, façon Apple). Chaque vignette montre un morceau du fond d'écran avec une fenêtre, une carte et
 * l'île dessinées dans ce style. Même présentation que IslandStyleTiles ; un clic applique tout de suite (Ui.setStyle).
 */
Row {
    id: tiles

    property string value: "material"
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
            { label: "Material", hint: "plein, façon Android", value: "material" },
            { label: "Verre liquide", hint: "translucide, façon Apple", value: "classic" }
        ]
        delegate: Item {
            id: tile
            required property var modelData
            readonly property bool on: tiles.value === tile.modelData.value
            readonly property bool glass: tile.modelData.value === "classic"
            width: 150
            height: 104

            Rectangle {
                anchors.fill: parent
                radius: Ui.shape(14)
                color: tile.on ? Qt.alpha(Ui.accent, 0.16) : (ma.containsMouse ? Ui.tonalHover : Ui.tonal)
                border.width: tile.on ? 2 : 1
                border.color: tile.on ? Ui.accent : Ui.cardRim
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }
            // Miniature : le fond d'écran, une fenêtre, une carte et l'île dans le style de la vignette.
            Rectangle {
                id: thumb
                x: 6; y: 6
                width: parent.width - 12
                height: 56
                radius: Ui.shape(9)
                clip: true
                color: Theme.cardBot
                Image {
                    anchors.fill: parent
                    source: tiles.wallSrc
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: 300
                }
                // Fenêtre : pleine et bordée de l'accent (Material) ou vitre claire au bord fin (verre liquide).
                Rectangle {
                    x: 8; y: 14
                    width: 70; height: 36
                    radius: tile.glass ? 6 : 4
                    color: tile.glass ? Qt.rgba(1, 1, 1, 0.20) : Qt.color(Dyn.surfaceContainerHigh)
                    border.width: 1
                    border.color: tile.glass ? Qt.rgba(1, 1, 1, 0.45) : Theme.vermLit
                    Column {
                        x: 7; y: 7
                        spacing: 4
                        Repeater {
                            model: [40, 28, 34]
                            delegate: Rectangle {
                                required property int modelData
                                width: modelData; height: 3; radius: 1.5
                                color: tile.glass ? Qt.rgba(1, 1, 1, 0.85) : Qt.alpha(Theme.cream, 0.75)
                            }
                        }
                    }
                }
                // Carte avec un interrupteur allumé.
                Rectangle {
                    x: 84; y: 22
                    width: 46; height: 26
                    radius: tile.glass ? 8 : 6
                    color: tile.glass ? Qt.rgba(1, 1, 1, 0.16) : Qt.color(Dyn.surfaceContainerHighest)
                    border.width: tile.glass ? 1 : 0
                    border.color: Qt.rgba(1, 1, 1, 0.40)
                    Rectangle {
                        anchors.centerIn: parent
                        width: 22; height: 11; radius: 5.5
                        color: Theme.vermLit
                        Rectangle {
                            x: parent.width - width - 2
                            anchors.verticalCenter: parent.verticalCenter
                            width: 7; height: 7; radius: 3.5
                            color: tile.glass ? "white" : Qt.color(Dyn.inkPrimary)
                        }
                    }
                }
                // L'île en haut au centre.
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 3
                    width: 36; height: 8; radius: 4
                    color: tile.glass ? Qt.rgba(0, 0, 0, 0.42) : "black"
                    border.width: tile.glass ? 1 : 0
                    border.color: Qt.rgba(1, 1, 1, 0.30)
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
