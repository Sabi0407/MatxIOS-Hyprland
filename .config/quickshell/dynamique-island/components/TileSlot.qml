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
    id: slot
    required property var modelData
    required property int index
    property Item grid
    readonly property string tid: modelData
    readonly property bool hiddenTile: host.tileHiddenList.indexOf(tid) >= 0
    width: grid ? (grid.width - (host.tileCols - 1) * 10 * host.s) / host.tileCols : 0
    height: tileLoader.item ? tileLoader.item.height : 54 * host.s
    z: drag.active ? 10 : 0
    Loader {
        id: tileLoader
        width: parent.width
        sourceComponent: host.tileComp(slot.tid)
        enabled: !host.tileEdit
        opacity: host.tileEdit && slot.hiddenTile ? 0.35 : 1
        transform: Translate { x: slot.dx; y: slot.dy }
    }
    property real dx: 0
    property real dy: 0
    // Léger tremblement en mode Modifier, comme sur iPhone.
    rotation: host.tileEdit && !drag.active ? wiggle : 0
    property real wiggle: 0
    SequentialAnimation on wiggle {
        running: host.tileEdit
        loops: Animation.Infinite
        NumberAnimation { to: 0.8; duration: Motion.fast + slot.index * 7 }
        NumberAnimation { to: -0.8; duration: Motion.fast + slot.index * 7 }
    }
    DragHandler {
        id: drag
        enabled: host.tileEdit
        target: null
        onTranslationChanged: { slot.dx = translation.x; slot.dy = translation.y; }
        onActiveChanged: if (!active) {
            var w = slot.width + 10 * host.s, h = slot.height + 10 * host.s;
            var col = Math.round((slot.x + slot.dx) / w), row = Math.round((slot.y + slot.dy) / h);
            col = Math.max(0, Math.min(host.tileCols - 1, col));
            var to = Math.max(0, row) * host.tileCols + col;
            slot.dx = 0; slot.dy = 0;
            if (to !== slot.index) host.tileMove(slot.tid, to);
        }
    }
    Rectangle {
        visible: host.tileEdit
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.margins: -5 * host.s
        width: 20 * host.s; height: 20 * host.s; radius: width / 2
        color: slot.hiddenTile ? Theme.cardBot : Theme.vermLit
        border.width: 1.5
        border.color: Ui.edge
        GlassHighlight {}
        GlyphIcon {
            anchors.centerIn: parent
            width: 11 * host.s; height: 11 * host.s
            name: slot.hiddenTile ? "eye" : "minus"
            color: Theme.cream
            stroke: 2
        }
        MouseArea {
            anchors.fill: parent
            anchors.margins: -4 * host.s
            cursorShape: Qt.PointingHandCursor
            onClicked: host.tileToggleHidden(slot.tid)
        }
    }
}
