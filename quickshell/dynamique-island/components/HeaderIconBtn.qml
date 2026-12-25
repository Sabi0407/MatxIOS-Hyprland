pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "../Singletons"

/** Sorti de Pill.qml (composant inline). `host` = l'île (Pill), donné par chaque utilisation : host: pill. */
Item {
    property var host: null
    id: hbtn
    property string glyph: ""
    property real iconSize: 16
    /** Allumé (ex. « Empêcher la veille » actif) : icône en couleur d'accent. */
    property bool active: false
    property string tip: ""
    signal activated()
    signal altActivated()

    width: 28 * host.s
    height: 28 * host.s
    transform: PressScale { item: hbtn; depth: 0.16; pressed: hbtnArea.pressed }

    Rectangle {
        anchors.centerIn: parent
        width: parent.width
        height: parent.height
        radius: width / 2
        // Jamais de pastille de fond (allumé ou non, tous styles) : seule l'icône change de couleur ; léger voile au survol.
        color: Qt.alpha(Theme.cream, hbtnArea.containsMouse ? 0.08 : 0)
        border.width: 0
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }

    GlyphIcon {
        anchors.centerIn: parent
        width: hbtn.iconSize * host.s
        height: hbtn.iconSize * host.s
        name: hbtn.glyph
        color: hbtn.active ? Theme.vermLit : (hbtnArea.containsMouse ? Theme.cream : Theme.iconDim)
        stroke: 1.7
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }

    Tooltip {
        s: host.s
        placement: "below"
        title: hbtn.tip
        show: hbtnArea.containsMouse && hbtn.tip.length > 0
    }

    MouseArea {
        id: hbtnArea
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (m) => { if (m.button === Qt.RightButton) hbtn.altActivated(); else hbtn.activated(); }
    }
}
