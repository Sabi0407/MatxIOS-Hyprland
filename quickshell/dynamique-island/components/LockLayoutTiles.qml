import QtQuick
import "../Singletons"

/**
 * Choix de la disposition de l'écran de verrouillage avec une capture par version (comme IslandStyleTiles pour l'île) :
 * « Complet » (v1 : barre d'état, horloge, carte de connexion, média), « Minimal » (v2 : grosse horloge en verre et pilule de l'île) et
 * « Encoche » (v3 : l'heure et le mot de passe dans l'île, rien d'autre ; elle suit la face de l'île).
 * Les captures sont de vrais écrans de verrouillage (assets/lock/<version>-<material|glass>.png), une par style de l'île.
 * Un clic applique tout de suite (signal picked) ; le réglage est enregistré par lock-options.py.
 */
Row {
    id: tiles

    property string value: "pilule"
    signal picked(string v)

    spacing: 8

    Repeater {
        model: [
            { label: "Complet", hint: "barre, carte, média", value: "classique", img: "v1" },
            { label: "Minimal", hint: "horloge + pilule de l'île", value: "pilule", img: "v2" },
            { label: "Encoche", hint: "heure et mot de passe dans l'île", value: "encoche", img: "v3" }
        ]
        delegate: Item {
            id: tile
            required property var modelData
            readonly property bool on: tiles.value === tile.modelData.value
            width: 168
            height: 134

            Rectangle {
                anchors.fill: parent
                radius: Ui.shape(14)
                color: tile.on ? Qt.alpha(Ui.accent, 0.16) : (ma.containsMouse ? Ui.tonalHover : Ui.tonal)
                border.width: tile.on ? 2 : 1
                border.color: tile.on ? Ui.accent : Ui.cardRim
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }
            // Capture de cet écran de verrouillage (le style Material ou verre liquide suit celui de l'île).
            Rectangle {
                id: thumb
                x: 6; y: 6
                width: parent.width - 12
                height: Math.round(width * 9 / 16)
                radius: Ui.shape(9)
                clip: true
                color: Theme.cardBot
                Image {
                    anchors.fill: parent
                    source: Qt.resolvedUrl("../assets/lock/" + tile.modelData.img + "-" + (Ui.material ? "material" : "glass") + ".png")
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    mipmap: true
                    cache: true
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
