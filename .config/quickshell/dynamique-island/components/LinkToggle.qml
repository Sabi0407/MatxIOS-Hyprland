import QtQuick
import "../Singletons"

/**
 * Interrupteur partagé (réglages, Wi-Fi, Bluetooth, point d'accès…).
 * Material : interrupteur M3 compact (piste 44×26, rond de 12 éteint à 18 allumé qui grossit à l'appui, coche, couche d'état
 * au survol). Verre liquide : ancienne piste fine avec rond crème.
 * Interface inchangée : `s`, `on`, signal `toggled()`.
 */
Rectangle {
    id: toggle

    property real s: 1
    property bool on: false
    signal toggled()

    readonly property bool m3: Ui.material

    width: (m3 ? 44 : 28) * s
    height: (m3 ? 26 : 16) * s
    radius: 999
    color: m3
        ? (on ? Ui.activeFill : Qt.tint(Ui.elev(1), Qt.alpha(Theme.cream, 0.10)))
        : (on ? (area.containsMouse ? Qt.lighter(Ui.activeFill, 1.12) : Ui.activeFill) : (Ui.liquid ? (area.containsMouse ? Ui.tileOffHover : Ui.tileOff) : (area.containsMouse ? Theme.frameBg : Theme.tileBg)))
    border.width: on ? 0 : (m3 ? 2 * s : 1)
    border.color: m3 ? Qt.alpha(Theme.cream, 0.45) : (area.containsMouse ? Theme.frameBorder : Theme.border)
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    Rectangle {
        id: knob
        readonly property real d: m3 ? (area.pressed ? 20 : (toggle.on ? 18 : 12)) * toggle.s : (area.pressed ? 13 : 10) * toggle.s
        anchors.verticalCenter: parent.verticalCenter
        width: toggle.m3 ? d : d
        height: toggle.m3 ? d : 10 * toggle.s
        radius: height / 2
        color: toggle.m3 ? (toggle.on ? Ui.activeText : Theme.subtle) : Theme.cream
        x: toggle.m3
            ? (toggle.on ? toggle.width - 13 * toggle.s : 13 * toggle.s) - width / 2
            : (toggle.on ? toggle.width - width - 3 * toggle.s : 3 * toggle.s)
        Behavior on x { NumberAnimation { duration: toggle.m3 ? Motion.fast : Motion.standard; easing.type: toggle.m3 ? Motion.easeStandard : Easing.OutBack; easing.overshoot: 1.6 } }
        Behavior on width { NumberAnimation { duration: Motion.fast } }
        Behavior on height { enabled: toggle.m3; NumberAnimation { duration: Motion.fast } }
        Behavior on color { ColorAnimation { duration: Motion.fast } }

        // Couche d'état (survol / appui) autour du rond, Material seulement
        Rectangle {
            visible: toggle.m3
            anchors.centerIn: parent
            width: 32 * toggle.s
            height: width
            radius: width / 2
            z: -1
            color: Ui.stateLayer(toggle.on ? Ui.activeFill : Theme.cream, area.containsMouse, area.pressed)
        }
        GlyphIcon {
            visible: toggle.m3
            anchors.centerIn: parent
            width: 11 * toggle.s
            height: width
            name: "check"
            color: Ui.activeFill
            stroke: 2.4
            opacity: toggle.on ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        }
    }

    MouseArea {
        id: area
        hoverEnabled: true
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: toggle.toggled()
    }
}
