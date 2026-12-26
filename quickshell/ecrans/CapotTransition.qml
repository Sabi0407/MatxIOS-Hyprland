import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    id: root

    property string transitionMode: (Quickshell.env("CAPOT_TRANSITION_MODE") || "ouvrir").toLowerCase()
    property bool opening: transitionMode === "ouvrir" || transitionMode === "open"
    property int preDelayMs: parseInt(Quickshell.env("CAPOT_TRANSITION_PRE_DELAY_MS") || (opening ? "60" : "0"))
    property int fadeInMs: parseInt(Quickshell.env("CAPOT_TRANSITION_IN_MS") || "210")
    property int holdMs: parseInt(Quickshell.env("CAPOT_TRANSITION_HOLD_MS") || "110")
    property int fadeOutMs: parseInt(Quickshell.env("CAPOT_TRANSITION_OUT_MS") || "340")
    property real maxOpacity: parseFloat(Quickshell.env("CAPOT_TRANSITION_MAX_OPACITY") || "0.90")
    property int totalDuration: opening
                                ? preDelayMs + fadeOutMs + 140
                                : preDelayMs + fadeInMs + holdMs + fadeOutMs + 140

    Loader {
        id: walLoader
        active: true
        source: "file://" + Quickshell.env("HOME") + "/.config/wal/cache/colors.qml"
    }

    function pickWalColor(keys, fallback) {
        if (!walLoader.item)
            return fallback

        for (let i = 0; i < keys.length; i += 1) {
            const candidate = walLoader.item[keys[i]]
            if (candidate)
                return candidate
        }

        return fallback
    }

    function alphaColor(colorValue, alphaValue) {
        return Qt.rgba(colorValue.r, colorValue.g, colorValue.b, alphaValue)
    }

    property color accentPrimary: root.pickWalColor(["color10", "color9", "color2", "color14"], "#9ad66d")
    property color accentSecondary: root.pickWalColor(["color4", "color13", "color14", "color6"], "#67b8ff")
    property color baseColor: root.pickWalColor(["background", "color0"], "#101217")
    property color foregroundColor: root.pickWalColor(["foreground", "color7"], "#e6ebf2")

    Variants {
        model: Quickshell.screens

        delegate: PanelWindow {
            id: transitionWindow

            required property var modelData

            property real captureOpacity: 1.0
            property real captureScale: root.opening ? 1.018 : 1.0
            property real scrimOpacity: root.opening ? root.maxOpacity : 0.0
            property real tintOpacity: root.opening ? 0.24 : 0.0
            property real accentOpacity: root.opening ? 0.82 : 0.0

            screen: modelData
            visible: true
            color: "transparent"

            anchors {
                left: true
                right: true
                top: true
                bottom: true
            }

            exclusionMode: ExclusionMode.Ignore
            aboveWindows: true
            focusable: false
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            WlrLayershell.namespace: "capot-transition"

            Item {
                id: contentLayer
                anchors.fill: parent
                clip: true
                opacity: transitionWindow.captureOpacity
                scale: transitionWindow.captureScale
                transformOrigin: Item.Center

                Rectangle {
                    anchors.fill: parent
                    color: root.baseColor
                    opacity: 1.0
                }

                Rectangle {
                    anchors.fill: parent
                    color: "#000000"
                    opacity: transitionWindow.scrimOpacity
                }

                Rectangle {
                    anchors.fill: parent
                    opacity: transitionWindow.tintOpacity
                    gradient: Gradient {
                        orientation: Gradient.Vertical
                        GradientStop { position: 0.0; color: root.alphaColor(root.baseColor, 0.18) }
                        GradientStop { position: 0.28; color: root.alphaColor(root.accentSecondary, 0.06) }
                        GradientStop { position: 0.72; color: root.alphaColor(root.baseColor, 0.05) }
                        GradientStop { position: 1.0; color: root.alphaColor(root.baseColor, 0.22) }
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    color: "transparent"
                    border.width: 1
                    border.color: root.alphaColor(root.foregroundColor, Math.min(transitionWindow.scrimOpacity * 0.06, 0.06))
                }

                Rectangle {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.topMargin: 14
                    width: 104
                    height: 4
                    radius: 4
                    opacity: transitionWindow.accentOpacity

                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: root.alphaColor(root.accentPrimary, 0.24) }
                        GradientStop { position: 0.5; color: root.alphaColor(root.accentSecondary, 0.78) }
                        GradientStop { position: 1.0; color: root.alphaColor(root.accentPrimary, 0.24) }
                    }
                }
            }

            ParallelAnimation {
                id: openingAnimation
                running: false

                SequentialAnimation {
                    PauseAnimation {
                        duration: root.preDelayMs
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "captureOpacity"
                        to: 0.0
                        duration: root.fadeOutMs
                        easing.type: Easing.OutCubic
                    }
                }

                SequentialAnimation {
                    PauseAnimation {
                        duration: root.preDelayMs
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "captureScale"
                        to: 1.0
                        duration: root.fadeOutMs
                        easing.type: Easing.OutCubic
                    }
                }

                SequentialAnimation {
                    PauseAnimation {
                        duration: root.preDelayMs
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "scrimOpacity"
                        to: 0.0
                        duration: root.fadeOutMs
                        easing.type: Easing.OutCubic
                    }
                }

                SequentialAnimation {
                    PauseAnimation {
                        duration: root.preDelayMs
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "tintOpacity"
                        to: 0.0
                        duration: root.fadeOutMs
                        easing.type: Easing.OutCubic
                    }
                }

                SequentialAnimation {
                    PauseAnimation {
                        duration: root.preDelayMs
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "accentOpacity"
                        to: 0.0
                        duration: Math.max(180, Math.round(root.fadeOutMs * 0.82))
                        easing.type: Easing.OutCubic
                    }
                }
            }

            SequentialAnimation {
                id: closingAnimation
                running: false

                PauseAnimation {
                    duration: root.preDelayMs
                }

                ParallelAnimation {
                    NumberAnimation {
                        target: transitionWindow
                        property: "scrimOpacity"
                        to: root.maxOpacity
                        duration: root.fadeInMs
                        easing.type: Easing.OutCubic
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "tintOpacity"
                        to: 0.24
                        duration: root.fadeInMs
                        easing.type: Easing.OutCubic
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "accentOpacity"
                        to: 0.68
                        duration: Math.max(160, Math.round(root.fadeInMs * 0.74))
                        easing.type: Easing.OutCubic
                    }
                }

                PauseAnimation {
                    duration: root.holdMs
                }

                ParallelAnimation {
                    NumberAnimation {
                        target: transitionWindow
                        property: "captureOpacity"
                        to: 0.0
                        duration: root.fadeOutMs
                        easing.type: Easing.InOutCubic
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "captureScale"
                        to: 1.015
                        duration: root.fadeOutMs
                        easing.type: Easing.InOutCubic
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "scrimOpacity"
                        to: 0.0
                        duration: root.fadeOutMs
                        easing.type: Easing.InOutCubic
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "tintOpacity"
                        to: 0.0
                        duration: root.fadeOutMs
                        easing.type: Easing.InOutCubic
                    }

                    NumberAnimation {
                        target: transitionWindow
                        property: "accentOpacity"
                        to: 0.0
                        duration: Math.max(180, Math.round(root.fadeOutMs * 0.80))
                        easing.type: Easing.InOutCubic
                    }
                }
            }

            Component.onCompleted: {
                if (root.opening)
                    openingAnimation.start()
                else
                    closingAnimation.start()
            }
        }
    }

    Timer {
        interval: root.totalDuration
        running: true
        repeat: false
        onTriggered: Qt.quit()
    }
}
