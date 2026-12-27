import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Interrupteur partagé (réglages, Wi-Fi, Bluetooth, point d'accès…).
 * Material : interrupteur M3 compact (piste 44×26, rond de 12 éteint à 18 allumé qui grossit à l'appui, coche, couche d'état
 * au survol). Verre liquide : interrupteur iOS (rond blanc ombré qui s'allonge à l'appui et glisse avec un rebond).
 * Sinon : ancienne piste fine avec rond crème.
 * Interface inchangée : `s`, `on`, signal `toggled()`.
 */
Rectangle {
    id: toggle

    property real s: 1
    property bool on: false
    signal toggled()
    /** Clic sur la ligne de Réglages qui le porte (SettingsRow). */
    function rowActivate() { if (toggle.enabled) toggle.toggled(); }

    readonly property bool m3: Ui.material
    readonly property bool ios: !m3 && Ui.liquid

    width: (m3 ? 44 : ios ? 36 : 28) * s
    height: (m3 ? 26 : ios ? 22 : 16) * s
    radius: 999
    color: m3
        ? (on ? Ui.activeFill : Qt.tint(Ui.elev(1), Qt.alpha(Theme.cream, 0.10)))
        : (on ? (area.containsMouse ? Qt.lighter(Ui.activeFill, 1.12) : Ui.activeFill) : (Ui.liquid ? (area.containsMouse ? Ui.tileOffHover : Ui.tileOff) : (area.containsMouse ? Theme.frameBg : Theme.tileBg)))
    border.width: on || ios ? 0 : (m3 ? 2 * s : 1)
    border.color: m3 ? Qt.alpha(Theme.cream, 0.45) : (area.containsMouse ? Theme.frameBorder : Theme.border)
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    // Ombre du rond iOS.
    RectangularShadow {
        visible: toggle.ios
        anchors.fill: knob
        radius: knob.radius
        blur: 5 * toggle.s
        offset.y: 1.5 * toggle.s
        color: Qt.rgba(0, 0, 0, 0.35)
    }
    Rectangle {
        id: knob
        readonly property real d: m3 ? (area.pressed ? 20 : (toggle.on ? 18 : 12)) * toggle.s
            : toggle.ios ? (area.pressed ? 23 : 18) * toggle.s : (area.pressed ? 13 : 10) * toggle.s
        anchors.verticalCenter: parent.verticalCenter
        width: toggle.m3 ? d : d
        height: toggle.m3 ? d : (toggle.ios ? 18 : 10) * toggle.s
        radius: height / 2
        color: toggle.m3 ? (toggle.on ? Ui.activeText : Theme.subtle) : toggle.ios ? Qt.rgba(1, 1, 1, 0.97) : Theme.cream
        x: toggle.m3
            ? (toggle.on ? toggle.width - 13 * toggle.s : 13 * toggle.s) - width / 2
            : (toggle.on ? toggle.width - width - (toggle.ios ? 2 : 3) * toggle.s : (toggle.ios ? 2 : 3) * toggle.s)
        Behavior on x { NumberAnimation { duration: toggle.m3 ? Motion.fast : Motion.standard; easing.type: toggle.m3 ? Motion.easeStandard : Easing.OutBack; easing.overshoot: 1.6 } }
        Behavior on width { NumberAnimation { duration: toggle.ios ? Motion.ms(200) : Motion.fast; easing.type: toggle.ios ? Easing.OutCubic : Easing.Linear } }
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
