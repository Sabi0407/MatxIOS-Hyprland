import QtQuick
import "../Singletons"

/**
 * Barres de signal Wi-Fi (4 barres croissantes) pour l'île en mode « island » :
 * barres remplies selon `level` (0–1), atténuées au-delà, tout atténué si
 * `on` est faux (Wi-Fi coupé / pas de réseau).
 */
Item {
    id: sb
    property real s: 1
    property real level: 0
    property bool on: true
    property color color: Theme.cream
    readonly property int lit: on ? Math.max(1, Math.ceil(level * 4)) : 0

    implicitWidth: 4 * 3 * s + 3 * 2 * s
    implicitHeight: 12 * s

    Row {
        anchors.bottom: parent.bottom
        spacing: 2 * sb.s
        Repeater {
            model: 4
            delegate: Rectangle {
                required property int index
                anchors.bottom: parent.bottom
                width: 3 * sb.s
                height: (4.5 + index * 2.5) * sb.s
                radius: 1.2 * sb.s
                color: index < sb.lit ? sb.color : Qt.alpha(sb.color, 0.25)
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }
        }
    }
}
