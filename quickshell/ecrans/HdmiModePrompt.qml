import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland

ShellRoot {
    id: root

    property string homePath: Quickshell.env("HOME")
    property string monitorName: Quickshell.env("HDMI_PROMPT_MONITOR")
    property string internalMonitorName: Quickshell.env("HDMI_PROMPT_INTERNAL_MONITOR")
    property string outputFile: Quickshell.env("HDMI_PROMPT_OUTPUT_FILE")
    property int timeoutSecs: {
        const parsed = parseInt(Quickshell.env("HDMI_PROMPT_TIMEOUT_SECS") || "20");
        return Number.isFinite(parsed) && parsed > 0 ? parsed : 20;
    }
    property var activeScreen: null
    property int selectedIndex: 0
    property var modeItems: [
        { "id": "etendu", "title": "Étendre l'écran", "description": "Portable + écran externe côte à côte" },
        { "id": "externe-seul", "title": "Écran externe uniquement", "description": "Coupe l'écran du portable" },
        { "id": "interne-seul", "title": "Portable uniquement", "description": "Coupe l'écran externe" }
    ]

    Loader {
        id: walLoader
        active: true
        source: "file://" + root.homePath + "/.config/wal/cache/colors.qml"
    }

    function pickWalColor(keys, fallback) {
        if (walLoader.item) {
            for (let i = 0; i < keys.length; i += 1) {
                const candidate = walLoader.item[keys[i]];
                if (candidate)
                    return candidate;
            }
        }
        return fallback;
    }

    function alphaColor(colorValue, alphaValue) {
        return Qt.rgba(colorValue.r, colorValue.g, colorValue.b, alphaValue);
    }

    property color accentPrimary: pickWalColor(["color10", "color9", "color2", "color14"], "#7bd88f")
    property color accentSecondary: pickWalColor(["color4", "color13", "color14", "color6"], "#70a5eb")
    property color baseColor: pickWalColor(["background", "color0"], "#111319")
    property color foregroundColor: pickWalColor(["foreground", "color7"], "#e6ebf2")

    function chooseMode(modeId) {
        const writerScript = root.homePath + "/.config/Scripts/hypr/hdmi-mode-prompt-write.sh";
        if (root.outputFile)
            Quickshell.execDetached([writerScript, root.outputFile, modeId]);
        Qt.quit();
    }

    function chooseIndex(index) {
        if (index < 0 || index >= root.modeItems.length)
            return;
        root.selectedIndex = index;
        chooseMode(root.modeItems[index].id);
    }

    function moveSelection(delta) {
        if (root.modeItems.length === 0)
            return;
        let next = root.selectedIndex + delta;
        if (next < 0)
            next = root.modeItems.length - 1;
        if (next >= root.modeItems.length)
            next = 0;
        root.selectedIndex = next;
    }

    function updateActiveScreen() {
        if (root.internalMonitorName) {
            for (const screen of Quickshell.screens) {
                if (screen.name === root.internalMonitorName) {
                    root.activeScreen = screen;
                    return;
                }
            }
        }

        const focused = Hyprland.focusedMonitor;
        if (focused) {
            for (const screen of Quickshell.screens) {
                if (screen.name === focused.name) {
                    root.activeScreen = screen;
                    return;
                }
            }
        }

        if (root.monitorName) {
            for (const screen of Quickshell.screens) {
                if (screen.name === root.monitorName) {
                    root.activeScreen = screen;
                    return;
                }
            }
        }

        if (Quickshell.screens.length > 0)
            root.activeScreen = Quickshell.screens[0];
    }

    Component.onCompleted: updateActiveScreen()

    Connections {
        target: Hyprland
        function onFocusedMonitorChanged() {
            root.updateActiveScreen();
        }
    }

    Timer {
        interval: root.timeoutSecs * 1000
        running: true
        repeat: false
        onTriggered: Qt.quit()
    }

    PanelWindow {
        visible: true
        screen: root.activeScreen
        color: "transparent"
        aboveWindows: true
        focusable: true
        exclusiveZone: 0
        exclusionMode: ExclusionMode.Ignore
        anchors {
            left: true
            right: true
            top: true
            bottom: true
        }

        Shortcut {
            sequence: "Escape"
            onActivated: Qt.quit()
        }

        Shortcut {
            sequence: "Tab"
            onActivated: root.moveSelection(1)
        }

        Shortcut {
            sequence: "Up"
            onActivated: root.moveSelection(-1)
        }

        Shortcut {
            sequence: "Down"
            onActivated: root.moveSelection(1)
        }

        Shortcut {
            sequence: "1"
            onActivated: root.chooseIndex(0)
        }

        Shortcut {
            sequence: "2"
            onActivated: root.chooseIndex(1)
        }

        Shortcut {
            sequence: "Return"
            onActivated: root.chooseIndex(root.selectedIndex)
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.34)

            MouseArea {
                anchors.fill: parent
                onClicked: Qt.quit()
            }
        }

        Rectangle {
            id: card

            anchors.centerIn: parent
            width: Math.min(parent.width - 40, 520)
            height: Math.min(parent.height - 40, 164 + modeColumn.implicitHeight)
            radius: 24
            border.width: 1
            border.color: root.alphaColor(root.foregroundColor, 0.13)

            gradient: Gradient {
                orientation: Gradient.Vertical
                GradientStop { position: 0.0; color: root.alphaColor(root.baseColor, 0.92) }
                GradientStop { position: 1.0; color: root.alphaColor(root.baseColor, 0.78) }
            }

            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.AllButtons
                onClicked: function(mouse) { mouse.accepted = true; }
                onPressed: function(mouse) { mouse.accepted = true; }
            }

            Rectangle {
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 12
                width: 108
                height: 4
                radius: 2
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: root.alphaColor(root.accentPrimary, 0.24) }
                    GradientStop { position: 0.5; color: root.alphaColor(root.accentSecondary, 0.82) }
                    GradientStop { position: 1.0; color: root.alphaColor(root.accentPrimary, 0.24) }
                }
            }

            Text {
                id: titleText
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 28
                text: "Ecran externe detecte"
                color: root.foregroundColor
                font.family: "JetBrainsMono Nerd Font Propo"
                font.pixelSize: 23
                font.weight: Font.DemiBold
            }

            Text {
                anchors.top: titleText.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.topMargin: 8
                text: root.monitorName ? ("Sortie: " + root.monitorName) : "Choisis un mode d'affichage"
                color: root.alphaColor(root.foregroundColor, 0.75)
                font.family: "JetBrainsMono Nerd Font Propo"
                font.pixelSize: 13
            }

            Column {
                id: modeColumn
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                anchors.topMargin: 94
                anchors.bottomMargin: 42
                spacing: 10

                Repeater {
                    model: root.modeItems

                    Rectangle {
                        width: parent.width
                        height: 52
                        radius: 14
                        color: root.selectedIndex === index
                            ? root.alphaColor(root.accentPrimary, 0.16)
                            : root.alphaColor(root.foregroundColor, 0.05)
                        border.width: 1
                        border.color: root.selectedIndex === index
                            ? root.alphaColor(root.accentSecondary, 0.62)
                            : root.alphaColor(root.foregroundColor, 0.12)

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            onEntered: root.selectedIndex = index
                            onClicked: root.chooseIndex(index)
                        }

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            text: (index + 1) + ". " + modelData.title
                            color: root.selectedIndex === index ? root.accentPrimary : root.foregroundColor
                            font.family: "JetBrainsMono Nerd Font Propo"
                            font.pixelSize: 14
                            font.weight: root.selectedIndex === index ? Font.DemiBold : Font.Normal
                        }

                        Text {
                            anchors.right: parent.right
                            anchors.rightMargin: 14
                            anchors.verticalCenter: parent.verticalCenter
                            text: modelData.description
                            color: root.alphaColor(root.foregroundColor, 0.68)
                            font.family: "JetBrainsMono Nerd Font Propo"
                            font.pixelSize: 12
                        }
                    }
                }
            }

            Text {
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottomMargin: 14
                text: "Entree: valider | Echap: fermer | timeout: " + root.timeoutSecs + "s"
                color: root.alphaColor(root.foregroundColor, 0.62)
                font.family: "JetBrainsMono Nerd Font Propo"
                font.pixelSize: 11
            }
        }
    }
}
