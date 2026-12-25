pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * DISQUES (centre de l'île, Super+Alt+H) : l'espace utilisé des trois disques du serveur (partages Samba montés dans
 * /mnt/jelly : Média, Média 2, SSD) en cadrans à arc de 270°, même forme que les partitions de la carte Système.
 * Couleur pleine par palier : normal, puis onGlow sous 25 % libre, vermLit sous 10 %. Données : island-disques.py
 * (df sous timeout, relu toutes les 10 s tant que la carte est ouverte).
 */
SettingsSurface {
    id: root

    backSurface: ""
    implicitHeight: content.implicitHeight + 6 * root.s

    property var disks: []
    property bool loaded: false

    function load() {
        if (!proc.running)
            proc.running = true;
    }
    onActiveChanged: if (active) root.load()
    Timer { interval: 10000; running: root.active; repeat: true; onTriggered: root.load() }

    Process {
        id: proc
        command: ["python3", "-I", Quickshell.env("HOME") + "/.config/Scripts/quickshell/island-disques.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.disks = JSON.parse(this.text);
                    root.loaded = true;
                } catch (e) {}
            }
        }
        onRunningChanged: watchdog.running = proc.running
    }
    Timer { id: watchdog; interval: 15000; onTriggered: if (proc.running) proc.running = false }

    function sizeText(gb) {
        return gb >= 1000 ? (gb / 1000).toFixed(1).replace(".", ",") + " To" : gb.toFixed(0) + " Go";
    }

    component Dial: Item {
        id: dial

        property real arc: 0
        property string big: ""
        property string unit: ""
        property string sub: ""
        property string label: ""
        property color flatColor: Theme.subtle

        property real display: 0
        onArcChanged: display = arc
        Component.onCompleted: display = arc
        onDisplayChanged: face.requestPaint()
        onFlatColorChanged: face.requestPaint()
        Behavior on display { NumberAnimation { duration: Math.round(700 * Motion.mult); easing.type: Easing.OutCubic } }

        width: 110 * root.s
        height: 110 * root.s

        Canvas {
            id: face
            anchors.fill: parent
            antialiasing: true

            onPaint: {
                var ctx = getContext("2d");
                ctx.clearRect(0, 0, width, height);
                var cx = width / 2;
                var cy = height / 2;
                var lw = 8 * root.s;
                var r = Math.min(width, height) / 2 - lw / 2 - root.s;
                var start = 135 * Math.PI / 180;
                var full = 270 * Math.PI / 180;
                ctx.lineCap = "round";
                ctx.lineWidth = lw;
                ctx.strokeStyle = Qt.alpha(Theme.wash, 0.13);
                ctx.beginPath();
                ctx.arc(cx, cy, r, start, start + full, false);
                ctx.stroke();
                var v = Math.max(0, Math.min(100, dial.display));
                if (v > 0.5) {
                    ctx.strokeStyle = dial.flatColor;
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, start, start + full * v / 100, false);
                    ctx.stroke();
                }
            }
        }

        Row {
            id: bigRow
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -12 * root.s
            spacing: 1 * root.s

            Text {
                id: bigText
                text: dial.big
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: (dial.big.length > 3 ? 16 : 20) * root.s
                font.weight: Font.ExtraBold
                font.letterSpacing: -0.5 * root.s
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.baseline: bigText.baseline
                visible: dial.unit.length > 0
                text: dial.unit
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                font.weight: Font.Bold
            }
        }

        Column {
            anchors.top: bigRow.bottom
            anchors.topMargin: 3 * root.s
            anchors.horizontalCenter: bigRow.horizontalCenter
            spacing: 3 * root.s

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: dial.label
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.Bold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1 * root.s
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: dial.sub
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * root.s
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
            }
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        SettingsHeader {
            s: root.s
            title: "DISQUES"
            showBack: true
        }

        Item { width: 1; height: 14 * root.s }

        Item {
            width: parent.width
            height: 110 * root.s

            CenterLabel {
                anchors.centerIn: parent
                s: root.s
                visible: !root.loaded
                text: "Lecture…"
            }

            Repeater {
                model: root.disks

                Dial {
                    required property int index
                    required property var modelData
                    readonly property real freePct: modelData.ok && modelData.total_gb > 0 ? modelData.avail_gb / modelData.total_gb * 100 : 100

                    x: root.disks.length > 1 ? index * (parent.width - width) / (root.disks.length - 1) : (parent.width - width) / 2

                    arc: modelData.ok ? modelData.pct : 0
                    flatColor: !modelData.ok ? Theme.stateBad : freePct < 10 ? Theme.vermLit : freePct < 25 ? Theme.onGlow : Theme.subtle
                    big: modelData.ok ? modelData.avail_gb.toFixed(modelData.avail_gb >= 10 ? 0 : 1) : "—"
                    unit: modelData.ok ? "Go" : ""
                    label: modelData.label
                    sub: modelData.ok ? "/ " + root.sizeText(modelData.total_gb) : "hors ligne"
                }
            }
        }

        Item { width: 1; height: 8 * root.s }
    }
}
