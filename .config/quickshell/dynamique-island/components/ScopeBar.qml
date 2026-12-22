// Barre de portée du lanceur : les préfixes (#, @, >, /, !) en vraies puces avec leur icône et leur nom.
import QtQuick
import "../Singletons"

/**
 * `model` : [{ k: préfixe, t: nom, g: glyphe }]. Si tout tient dans la largeur, chaque puce montre icône + nom ;
 * sinon seule la puce survolée s'ouvre et les autres restent en icône.
 *   Material        puces d'assistance tonales (coins 8) ;
 *   verre liquide   capsules de verre avec liseré clair.
 */
Item {
    id: bar

    property real s: 1
    property var model: []
    signal picked(string key)

    implicitHeight: 26 * s
    height: implicitHeight

    // Largeur d'une puce ouverte : marge, icône, nom, préfixe, marge. Une rangée invisible mesure le total (liaison qui se met à jour toute seule).
    readonly property real iconW: 30 * s
    function openWidth(labelW, prefixW) { return (9 + 12 + 5) * s + labelW + 5 * s + prefixW + 9 * s; }
    readonly property real fullW: measure.implicitWidth
    readonly property bool allOpen: fullW <= width

    Row {
        id: measure
        visible: false
        spacing: row.spacing
        Repeater {
            model: bar.model
            delegate: Item {
                required property var modelData
                width: bar.openWidth(lab.width, pre.width)
                height: 1
                TextMetrics { id: lab; text: modelData.t; font.family: Theme.font; font.pixelSize: 10.5 * bar.s; font.weight: Font.DemiBold }
                TextMetrics { id: pre; text: modelData.k; font.family: Theme.font; font.pixelSize: 10.5 * bar.s; font.weight: Font.Bold }
            }
        }
    }

    Row {
        id: row
        spacing: 6 * bar.s
        Repeater {
            model: bar.model
            delegate: Rectangle {
                id: chip
                required property var modelData
                required property int index
                readonly property bool open: bar.allOpen || area.containsMouse
                readonly property real openW: bar.openWidth(lab.width, pre.width)
                width: open ? openW : bar.iconW
                height: bar.height
                radius: Ui.material ? Ui.shape(8) * bar.s : height / 2
                color: area.containsMouse ? (Ui.material ? Ui.tonalHover : Qt.rgba(1, 1, 1, 0.20)) : (Ui.material ? Ui.tonal : Qt.rgba(1, 1, 1, 0.09))
                border.width: Ui.material ? 0 : 1
                border.color: Qt.rgba(1, 1, 1, area.containsMouse ? 0.26 : 0.14)
                clip: true
                TextMetrics { id: lab; text: chip.modelData.t; font.family: Theme.font; font.pixelSize: 10.5 * bar.s; font.weight: Font.DemiBold }
                TextMetrics { id: pre; text: chip.modelData.k; font.family: Theme.font; font.pixelSize: 10.5 * bar.s; font.weight: Font.Bold }
                Behavior on width { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: Motion.fast } }

                GlyphIcon {
                    id: gl
                    x: 9 * bar.s
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12 * bar.s
                    height: 12 * bar.s
                    name: chip.modelData.g
                    color: area.containsMouse ? Theme.vermLit : Ui.label2
                    stroke: 1.9
                    forceMaterial: true
                }
                Text {
                    x: gl.x + gl.width + 5 * bar.s
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: chip.open ? 1 : 0
                    text: chip.modelData.t
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10.5 * bar.s
                    font.weight: Font.DemiBold
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 9 * bar.s
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: chip.open ? 1 : 0
                    text: chip.modelData.k
                    color: Theme.vermLit
                    font.family: Theme.font
                    font.pixelSize: 10.5 * bar.s
                    font.weight: Font.Bold
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
                transform: PressScale { item: chip; pressed: area.pressed }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: bar.picked(chip.modelData.k)
                }
            }
        }
    }
}
