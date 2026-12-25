import QtQuick
import "../Singletons"

/**
 * Bord de défilement : la liste s'estompe sous l'en-tête et au pied au lieu de se couper net
 * (verre liquide : fondu de la couleur du verre ; Material : fondu de la surface tonale).
 * À poser par-dessus un ListView/Flickable (même zone) : `flick` = l'élément qui défile,
 * `tone` = la couleur de fond derrière la liste (celle de la carte).
 */
Item {
    id: se

    property Item flick: null
    property color tone: Theme.cardTop
    property real fade: 16
    property real s: 1
    anchors.fill: flick
    enabled: false

    readonly property bool atTop: !flick || flick.contentY <= (flick.originY || 0) + 1
    readonly property bool atBottom: !flick || flick.contentY + flick.height >= flick.contentHeight + (flick.originY || 0) - 1
    visible: !Ui.flat || Ui.material

    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: se.fade * se.s
        opacity: se.atTop ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(se.tone, 0.95) }
            GradientStop { position: 1.0; color: Qt.alpha(se.tone, 0) }
        }
    }
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: se.fade * se.s
        opacity: se.atBottom ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(se.tone, 0) }
            GradientStop { position: 1.0; color: Qt.alpha(se.tone, 0.95) }
        }
    }
}
