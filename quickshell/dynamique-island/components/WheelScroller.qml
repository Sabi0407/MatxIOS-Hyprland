import QtQuick

/**
 * Wheel-to-Flickable bridge for layer-shell surfaces, where the native
 * WheelHandler path is unreliable: a button-less MouseArea converts wheel
 * notches into clamped contentY steps on the target Flickable.
 */
MouseArea {
    id: root

    property real s: 1
    required property Flickable flick
    /** Laisse passer le défilement horizontal vers les lignes en dessous (balayage). */
    property bool passHorizontal: false

    acceptedButtons: Qt.NoButton

    onWheel: function(event) {
        if (passHorizontal && Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y)) {
            event.accepted = false;
            return;
        }
        var max = Math.max(0, flick.contentHeight - flick.height);
        flick.contentY = Math.max(0, Math.min(max, flick.contentY - event.angleDelta.y / 120 * 36 * s));
        event.accepted = true;
    }
}
