// Balayer une ligne pour l'écarter, à la iOS : souris (glisser) ou pavé tactile (deux doigts).
import QtQuick
import "../Singletons"

/**
 * À placer DANS la ligne à écarter, qui applique elle-même le décalage
 * (`transform: Translate { x: swipe.dx }`). Au-delà du tiers de la largeur,
 * la ligne sort et `dismissed` part ; sinon elle revient avec un rebond.
 */
Item {
    id: root

    property real s: 1
    property bool active: true
    property string label: "Effacer"
    property real dx: 0
    readonly property real limit: width * 0.33
    property bool leaving: false
    signal dismissed()

    anchors.fill: parent

    function follow(v) {
        if (leaving) return;
        back.stop();
        dx = Math.max(-width, Math.min(width, v));
    }
    function release() {
        if (leaving || dx === 0) return;
        if (Math.abs(dx) >= limit) {
            leaving = true;
            out.to = dx > 0 ? width : -width;
            out.restart();
        } else {
            back.restart();
        }
    }

    NumberAnimation {
        id: back
        target: root; property: "dx"; to: 0
        duration: Motion.ms(320); easing.type: Easing.OutBack; easing.overshoot: 1.4
    }
    NumberAnimation {
        id: out
        target: root; property: "dx"
        duration: Motion.ms(160); easing.type: Easing.InCubic
        onFinished: root.dismissed()
    }

    // Posé sur la ligne elle-même : par-dessus elle, il lui volerait les clics.
    DragHandler {
        id: drag
        parent: root.parent
        target: null
        enabled: root.active
        yAxis.enabled: false
        readonly property real moved: centroid.scenePosition.x - centroid.scenePressPosition.x
        onMovedChanged: if (active) root.follow(moved)
        onActiveChanged: if (!active) root.release()
    }

    // Pavé tactile : le défilement horizontal n'a pas toujours de fin annoncée, d'où le délai.
    MouseArea {
        anchors.fill: parent
        enabled: root.active
        acceptedButtons: Qt.NoButton
        onWheel: function (event) {
            if (Math.abs(event.angleDelta.x) <= Math.abs(event.angleDelta.y)) {
                event.accepted = false;
                return;
            }
            root.follow(root.dx + (event.pixelDelta.x !== 0 ? event.pixelDelta.x : event.angleDelta.x / 4));
            idle.restart();
            event.accepted = true;
        }
    }
    Timer { id: idle; interval: 160; onTriggered: root.release() }

    // Étiquette « Effacer » dans la place libérée ; contre-décalée pour rester immobile.
    Rectangle {
        visible: Math.abs(root.dx) > 6 * root.s
        x: (root.dx < 0 ? root.width - width - 4 * root.s : 4 * root.s) - root.dx
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, Math.abs(root.dx) - 10 * root.s)
        height: root.height - 8 * root.s
        radius: 12 * root.s
        clip: true
        color: Qt.rgba(1, 0.27, 0.23, Math.abs(root.dx) >= root.limit ? 0.9 : 0.55)

        Text {
            anchors.centerIn: parent
            visible: parent.width > implicitWidth + 8 * root.s
            text: root.label
            color: "white"
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: Font.DemiBold
        }
    }
}
