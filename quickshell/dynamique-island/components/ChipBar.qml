import QtQuick
import "../Singletons"

/**
 * Barre de filtres (Tout · Texte · Images…) en petites cases, la choisie en accent.
 * `model` : [[valeur, libellé, nombre], …] ; `value` : valeur courante ; signal `picked(value)`.
 * Une catégorie vide (nombre = 0) n'est pas affichée, sauf la première (« Tout ») et celle qui est choisie ; si seule
 * « Tout » resterait, la barre entière disparaît.
 */
Item {
    id: bar

    property real s: 1
    property var model: []
    property var value: ""
    /** Compteur affiché seulement sur la case choisie (barre étroite). */
    property bool activeCountOnly: false
    signal picked(var value)

    readonly property var chips: bar.model.filter(function (m, i) {
        return i === 0 || m.length < 3 || m[2] > 0 || m[0] === bar.value;
    })
    visible: bar.chips.length > 1

    implicitHeight: visible ? 28 * s : 0
    height: implicitHeight
    implicitWidth: row.implicitWidth

    /** Réduite pour tenir dans la largeur disponible : rien ne dépasse de la carte. */
    Row {
        id: row
        readonly property real fit: bar.width > 0 && implicitWidth > bar.width ? bar.width / implicitWidth : 1
        spacing: 6 * bar.s
        transformOrigin: Item.TopLeft
        scale: fit
        y: (bar.height - bar.height * fit) / 2

        Repeater {
            model: bar.chips

            Case {
                id: chip
                required property var modelData
                readonly property int count: modelData.length > 2 ? modelData[2] : 0
                s: bar.s
                width: chipRow.implicitWidth + 20 * bar.s
                height: bar.height
                radius: 10 * bar.s
                lit: bar.value === modelData[0]
                clickable: true
                onClicked: bar.picked(chip.modelData[0])

                Row {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 5 * bar.s

                    Text {
                        text: chip.modelData[1]
                        color: Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 10.5 * bar.s
                        font.weight: Font.DemiBold
                    }
                    Text {
                        visible: chip.count > 0 && (!bar.activeCountOnly || chip.lit)
                        text: chip.count
                        color: chip.lit ? Qt.alpha(Theme.cream, 0.85) : Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 10.5 * bar.s
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }
}
