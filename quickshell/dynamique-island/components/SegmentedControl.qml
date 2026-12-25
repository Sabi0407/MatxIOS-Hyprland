import QtQuick
import "../Singletons"

/**
 * Sélecteur à segments, un dessin par modèle de style :
 *   Material       bouton segmenté M3 : conteneur à contour, segment actif en conteneur secondaire
 *                  avec coche, couches d'état au survol ;
 *   Verre liquide  piste de verre et poignée de verre qui glisse en s'étirant (ressort) vers le segment choisi ;
 *   Glass          pastille classique (liseré fin, segment actif teinté).
 * `model` : [[valeur, libellé], …] ; `value` : valeur courante ; signal `picked(value)`.
 */
Item {
    id: sc

    property real s: 1
    property var model: []
    property var value: ""
    property real segHeight: 26
    signal picked(var value)

    readonly property int index: {
        for (var i = 0; i < model.length; i++) if (model[i][0] === value) return i;
        return 0;
    }
    readonly property real segW: model.length ? width / model.length : width

    implicitHeight: segHeight * s
    height: implicitHeight

    // Piste
    Rectangle {
        anchors.fill: parent
        radius: Ui.material ? height / 2 : Ui.shape(10) * sc.s
        color: Ui.material ? "transparent" : (Ui.liquid ? Qt.rgba(0, 0, 0, 0.18) : "transparent")
        border.width: Ui.flat && !Ui.material ? 0 : 1
        border.color: Ui.material ? Ui.outlineColor : (Ui.liquid ? Qt.rgba(1, 1, 1, 0.14) : Theme.frameBorder)
    }
    // Poignée de verre (liquide) : glisse et s'étire pendant le déplacement.
    Rectangle {
        id: thumb
        visible: Ui.liquid
        property real tx: sc.index * sc.segW + 2 * sc.s
        property real tw: sc.segW - 4 * sc.s
        // l'étirement : la largeur gonfle d'un tiers de la distance restante à parcourir
        readonly property real stretch: Math.min(10 * sc.s, Math.abs(tx - x) * 0.35)
        x: tx
        width: tw + stretch
        y: 2 * sc.s
        height: sc.height - 4 * sc.s
        radius: Ui.inner(Ui.shape(10) * sc.s, 2 * sc.s)
        color: Qt.rgba(1, 1, 1, 0.16)
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.34)
        Behavior on x { SpringAnimation { spring: Motion.springs ? Motion.springK : 14; damping: Motion.springs ? Motion.springDamp : 1; epsilon: 0.25 } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.26) }
            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.08) }
        }
    }
    Row {
        anchors.fill: parent
        Repeater {
            model: sc.model
            delegate: Rectangle {
                id: seg
                required property var modelData
                required property int index
                readonly property bool on: sc.index === index
                width: sc.segW
                height: sc.height
                // Material : segment actif plein (conteneur secondaire) ; Glass : teinte d'accent.
                radius: Ui.material ? height / 2 : Ui.shape(10) * sc.s
                color: Ui.liquid ? "transparent"
                    : Ui.material ? (on ? Ui.secondaryContainer : Qt.alpha(Theme.cream, segArea.containsMouse ? Ui.stHover : 0))
                    : (on ? Qt.alpha(Theme.vermLit, 0.22) : (segArea.containsMouse ? Qt.alpha(Theme.cream, 0.06) : "transparent"))
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                Row {
                    anchors.centerIn: parent
                    spacing: 4 * sc.s
                    GlyphIcon {
                        visible: Ui.material && seg.on
                        anchors.verticalCenter: parent.verticalCenter
                        width: 11 * sc.s
                        height: 11 * sc.s
                        name: "check"
                        color: Theme.cream
                        stroke: 2
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: seg.modelData[1]
                        color: seg.on ? Theme.cream : (Ui.liquid ? Ui.label2 : Theme.subtle)
                        font.family: Theme.font
                        font.pixelSize: 10.5 * sc.s
                        font.weight: seg.on ? Font.DemiBold : Font.Normal
                    }
                }
                transform: PressScale { item: seg; pressed: segArea.pressed && !seg.on }
                MouseArea {
                    id: segArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: seg.on ? Qt.ArrowCursor : Qt.PointingHandCursor
                    onClicked: if (!seg.on) sc.picked(seg.modelData[0])
                }
            }
        }
    }
}
