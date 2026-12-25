import QtQuick
import Quickshell
import Quickshell.Wayland
import "../Singletons"

/** Place laissée par les fenêtres à un dock affiché en permanence (fenêtre invisible, sans souris ni clavier). */
PanelWindow {
    id: win

    readonly property bool wanted: (DockPins.dock || DockPins.sound || DockPins.capture)
    readonly property real gap: DockPins.floating && win.screen ? 8 * Flags.gapFor(win.screen.name) * (win.screen.height / 1080) * Flags.scaleFor(win.screen.name) : 0
    readonly property int place: Math.round(56 * DockPins.zoomFor(win.screen) + win.gap) + 2

    screen: DockPins.screen
    visible: wanted && FocusMon.settled
    color: "transparent"
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: place
    implicitHeight: place
    anchors { bottom: true; left: true; right: true }
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "dynamique-island-dockreserve"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {}
}
