import QtQuick
import "../Singletons"

/**
 * Barre de filtres (Tout · Texte · Images…), un dessin par modèle de style :
 *   Material       « filter chips » M3 : coins 8, contour, puce active en conteneur secondaire avec coche ;
 *   Verre liquide  verre : une poignée de verre glisse en s'étirant (ressort) sous la puce choisie ;
 *   Glass          pastilles classiques (puce active teintée d'accent).
 * `model` : [[valeur, libellé, nombre], …] ; `value` : valeur courante ; signal `picked(value)`.
 * Une catégorie vide (nombre = 0) n'est pas affichée, sauf la première (« Tout ») et celle qui est choisie ; si seule
 * « Tout » resterait, la barre entière disparaît.
 */
Item {
    id: bar

    property real s: 1
    property var model: []
    property var value: ""
    /** Compteur affiché seulement sur la puce active (barre étroite). */
    property bool activeCountOnly: false
    signal picked(var value)

    readonly property var chips: bar.model.filter(function (m, i) {
        return i === 0 || m.length < 3 || m[2] > 0 || m[0] === bar.value;
    })
    visible: bar.chips.length > 1

    implicitHeight: visible ? 24 * s : 0
    height: implicitHeight
    implicitWidth: row.implicitWidth

    /** Contenu mis à l'échelle pour tenir dans la largeur disponible (`width` de la barre) : rien ne dépasse de la carte. */
    Item {
        id: inner
        width: row.implicitWidth
        height: bar.height
        readonly property real fit: bar.width > 0 && row.implicitWidth > bar.width ? bar.width / row.implicitWidth : 1
        transformOrigin: Item.TopLeft
        scale: fit
        y: (bar.height - bar.height * fit) / 2

    // Poignée de verre (liquide).
    Rectangle {
        id: thumb
        visible: Ui.liquid && target !== null
        property Item target: null
        x: target ? target.x : 0
        width: target ? target.width : 0
        y: 0
        height: bar.height
        radius: height / 2
        color: Qt.rgba(1, 1, 1, 0.14)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.30)
        Behavior on x { SpringAnimation { spring: Motion.springs ? Motion.springK : 14; damping: Motion.springs ? Motion.springDamp : 1; epsilon: 0.25 } }
        Behavior on width { SpringAnimation { spring: Motion.springs ? Motion.springK : 14; damping: Motion.springs ? Motion.springDamp : 1; epsilon: 0.25 } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.22) }
            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.06) }
        }
    }
    Row {
        id: row
        spacing: (Ui.material ? 8 : 4) * bar.s
        Repeater {
            model: bar.chips
            delegate: Rectangle {
                id: chip
                required property var modelData
                readonly property bool on: bar.value === modelData[0]
                onOnChanged: if (on) thumb.target = chip
                Component.onCompleted: if (on) thumb.target = chip
                width: crow.implicitWidth + (Ui.material ? 20 : 16) * bar.s
                height: bar.height
                radius: Ui.material ? Ui.shape(8) * bar.s : height / 2
                color: Ui.liquid ? "transparent"
                    : Ui.material ? (on ? Ui.secondaryContainer : Qt.alpha(Theme.cream, area.containsMouse ? Ui.stHover : 0))
                    : (on ? Qt.alpha(Theme.vermLit, 0.22) : (area.containsMouse ? Qt.alpha(Theme.wash, 0.08) : "transparent"))
                border.width: Ui.material ? (on ? 0 : 1) : (on && !Ui.liquid ? 1 : 0)
                border.color: Ui.material ? Ui.outlineColor : Qt.alpha(Theme.vermLit, 0.45)
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                Row {
                    id: crow
                    anchors.centerIn: parent
                    spacing: 5 * bar.s
                    GlyphIcon {
                        visible: Ui.material && chip.on
                        anchors.verticalCenter: parent.verticalCenter
                        width: 11 * bar.s
                        height: 11 * bar.s
                        name: "check"
                        color: Theme.cream
                        stroke: 2
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: chip.modelData[1]
                        color: chip.on ? Theme.cream : (Ui.liquid ? Ui.label2 : Theme.subtle)
                        font.family: Theme.font
                        font.pixelSize: 10 * bar.s
                        font.weight: chip.on ? Font.DemiBold : Font.Normal
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: chip.modelData.length > 2 && chip.modelData[2] > 0 && (!bar.activeCountOnly || chip.on)
                        text: chip.modelData.length > 2 ? chip.modelData[2] : ""
                        color: chip.on ? Theme.vermLit : Ui.label3
                        font.family: Theme.font
                        font.pixelSize: 10 * bar.s
                        font.features: { "tnum": 1 }
                    }
                }
                transform: PressScale { item: chip; pressed: area.pressed }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.picked(chip.modelData[0])
                }
            }
        }
    }
    }
}
