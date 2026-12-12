import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Ondulation M3 à l'appui : un disque part du point de contact, grandit
 * jusqu'au coin le plus éloigné puis s'efface, rogné aux coins arrondis du
 * parent (`radius`). À poser comme enfant d'un bouton, puis appeler
 * `start(x, y)` depuis le onPressed du MouseArea. Sans effet en Glass.
 */
Item {
    id: rp

    property real radius: 0
    property color color: Qt.alpha(Theme.cream, 0.18)
    anchors.fill: parent
    visible: Ui.material

    function start(x, y) {
        if (!Ui.material || width <= 0) return;
        dot.cx = x; dot.cy = y;
        dot.maxD = 2 * Math.sqrt(Math.max(x, width - x) ** 2 + Math.max(y, height - y) ** 2);
        anim.restart();
    }

    layer.enabled: Ui.material
    layer.effect: MultiEffect {
        maskEnabled: true
        maskSource: mask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 1.0
    }
    Rectangle {
        id: mask
        anchors.fill: parent
        radius: rp.radius
        visible: false
        layer.enabled: true
    }
    Rectangle {
        id: dot
        property real cx: 0
        property real cy: 0
        property real maxD: 0
        property real p: 0
        width: maxD * p
        height: width
        radius: width / 2
        x: cx - width / 2
        y: cy - height / 2
        color: rp.color
        opacity: p > 0 && p < 1 ? 1 - p * p : 0
    }
    NumberAnimation { id: anim; target: dot; property: "p"; from: 0; to: 1; duration: Motion.morph; easing.type: Easing.OutQuint }
}
