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
Rectangle {
    property var host: null
    id: appRow
    required property var node
    readonly property var au: appRow.node ? appRow.node.audio : null
    readonly property bool muted: !!(appRow.au && appRow.au.muted)
    readonly property string iconSrc: AudioApps.icon(appRow.node)

    height: 36 * host.s
    radius: 13 * host.s
    color: Ui.slab(appRowHover.hovered ? 0.6 : 0.35)
    border.width: 1
    border.color: Theme.frameBorder
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    HoverHandler { id: appRowHover }

    Item {
        id: appIconBox
        anchors.left: parent.left
        anchors.leftMargin: 12 * host.s
        anchors.verticalCenter: parent.verticalCenter
        width: 20 * host.s
        height: 20 * host.s
        opacity: appRow.muted ? 0.4 : 1
        Image {
            anchors.fill: parent
            visible: appRow.iconSrc !== ""
            source: appRow.iconSrc
            sourceSize: Qt.size(40, 40)
            asynchronous: true
        }
        GlyphIcon {
            anchors.fill: parent
            visible: appRow.iconSrc === ""
            name: "music"
            color: Theme.iconDim
        }
        GlyphIcon {
            visible: appRow.muted
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: -3 * host.s
            width: 11 * host.s
            height: 11 * host.s
            name: "speaker-off"
            color: Theme.vermLit
            stroke: 2.2
        }
        MouseArea {
            anchors.fill: parent
            anchors.margins: -6 * host.s
            cursorShape: Qt.PointingHandCursor
            onClicked: if (appRow.au) appRow.au.muted = !appRow.au.muted
        }
    }
    Text {
        id: appNameTxt
        anchors.left: appIconBox.right
        anchors.leftMargin: 10 * host.s
        anchors.verticalCenter: parent.verticalCenter
        width: 78 * host.s
        elide: Text.ElideRight
        text: AudioApps.name(appRow.node)
        color: appRow.muted ? Theme.faint : Theme.cream
        font.family: Theme.font
        font.pixelSize: 10.5 * host.s
        font.weight: Font.DemiBold
    }
    HFader {
        id: appFader
        fillColor: Theme.vermLit
        anchors.left: appNameTxt.right
        anchors.leftMargin: 8 * host.s
        anchors.right: parent.right
        anchors.rightMargin: 14 * host.s
        anchors.verticalCenter: parent.verticalCenter
        s: host.s
        subtle: true
        showBubble: false
        on: !appRow.muted
        value: appRow.au ? appRow.au.volume : 0
        focused: appRowHover.hovered
        onMoved: (v) => { if (appRow.au) appRow.au.volume = v; }
        onDraggingChanged: host.appVolDragging = appFader.dragging
    }
}
