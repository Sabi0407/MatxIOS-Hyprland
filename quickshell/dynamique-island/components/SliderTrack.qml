import QtQuick
import "../Singletons"

// ── Piste de curseur : style Android (Material 3) quand le style Material est actif — partie active et partie
//    inactive séparées par un petit vide autour d'une poignée verticale en pilule ; sinon l'ancienne piste.

Item {
    id: st
    property real value: 0
    property bool off: false
    property bool pressed: false
    property real trackH: 16
    property real handleH: 34
    readonly property real gapPx: 6
    readonly property real hw: pressed ? 3 : 4
    // Position dessinée : remplissage et poignée glissent ensemble comme dans l'OSD volume ; suivi direct pendant le glisser.
    property real pos: value
    Behavior on pos { enabled: !st.pressed; NumberAnimation { duration: Motion.fast } }
    readonly property real hx: Math.max(0, Math.min(width - hw, width * pos - hw / 2))
    // Remplissage actif : le conteneur primaire matugen (Ui.activeFill) est presque noir avec la palette « Sombre » + noir
    // profond, donc invisible sur la carte ; sous un seuil de luminance on prend l'accent clair tiré du fond d'écran.
    readonly property color fill: (0.2126 * Ui.activeFill.r + 0.7152 * Ui.activeFill.g + 0.0722 * Ui.activeFill.b) < 0.15 ? Theme.vermLit : Ui.activeFill
    anchors.fill: parent

    // Style classique (sans verre liquide)
    Rectangle {
        visible: !Ui.material && !Ui.liquid
        anchors.left: parent.left; anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: st.trackH * 0.6; radius: height / 2
        color: Ui.tonal
        Rectangle {
            width: Math.max(height, parent.width * st.pos)
            height: parent.height; radius: height / 2
            color: st.off ? Theme.subtle : st.fill
        }
    }
    Rectangle {
        visible: !Ui.material && !Ui.liquid
        width: st.pressed ? 5 : 3; height: st.handleH * 0.7; radius: 2
        x: st.hx
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.cream
    }

    // Verre liquide : piste épaisse en verre clair, remplissage teinté qui finit par une poignée ronde et lumineuse
    Rectangle {
        id: glassTrack
        visible: !Ui.material && Ui.liquid
        anchors.left: parent.left; anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        height: st.trackH; radius: height / 2
        color: Ui.trackColor
        border.width: 1
        border.color: Ui.tileEdge
        Rectangle {
            width: Math.max(height, Math.min(parent.width, st.width * st.pos + height / 2))
            height: parent.height; radius: height / 2
            color: st.off ? Qt.alpha(Theme.cream, 0.30) : Qt.alpha(Ui.sliderFill, 0.85)
            border.width: 1
            border.color: st.off ? "transparent" : Ui.tileOnEdge
        }
    }
    Rectangle {
        visible: !Ui.material && Ui.liquid
        readonly property real d: st.trackH + (st.pressed ? 10 : 6)
        width: d; height: d; radius: d / 2
        x: Math.max(0, Math.min(st.width - d, st.width * st.pos - d / 2))
        anchors.verticalCenter: parent.verticalCenter
        color: st.off ? Qt.alpha(Theme.cream, 0.7) : Theme.cream
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.55)
        Behavior on width { NumberAnimation { duration: Motion.fast } }
        Behavior on height { NumberAnimation { duration: Motion.fast } }
    }

    // Style Android : active | vide | poignée | vide | inactive
    Rectangle {
        visible: Ui.material
        x: 0
        width: Math.max(0, st.hx - st.gapPx)
        height: st.trackH
        anchors.verticalCenter: parent.verticalCenter
        topLeftRadius: height / 2; bottomLeftRadius: height / 2
        topRightRadius: 3; bottomRightRadius: 3
        color: st.off ? Theme.subtle : st.fill
    }
    Rectangle {
        visible: Ui.material
        x: st.hx + st.hw + st.gapPx
        width: Math.max(0, st.width - x)
        height: st.trackH
        anchors.verticalCenter: parent.verticalCenter
        topRightRadius: height / 2; bottomRightRadius: height / 2
        topLeftRadius: 3; bottomLeftRadius: 3
        color: Ui.trackColor
        Rectangle {
            width: 4; height: 4; radius: 2
            anchors.right: parent.right; anchors.rightMargin: parent.height / 2 - 2
            anchors.verticalCenter: parent.verticalCenter
            color: st.off ? Theme.subtle : st.fill
            visible: parent.width > 20
        }
    }
    Rectangle {
        visible: Ui.material
        width: st.hw; height: st.handleH; radius: width / 2
        x: st.hx
        anchors.verticalCenter: parent.verticalCenter
        color: st.off ? Theme.subtle : st.fill
        Behavior on width { NumberAnimation { duration: Motion.fast } }
    }
}
