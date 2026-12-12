pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * 系 SYSTEM surface: a flat washi card of live machine vitals fed by the Sysmon
 * singleton. The header carries the kanji, label and uptime. Below it sit
 * dials for CPU, home disk, GPU and memory load, each a 270deg arc on a thread
 * track with rounded caps, the sweep eased over the value change; the centre
 * shows the value, a unit and a sub line. CPU/GPU/mem use the mixer's
 * vermLit-to-vermBurn heat gradient. A hairline stripe underneath reports
 * VRAM on a machine with a discrete GPU only. Below, the internal partitions
 * (Home, Racine, Boot, removable volumes) get their own row of the same arc
 * dials, in a flat tier colour (normal/onGlow/vermLit) since "almost full"
 * reads better as a fixed warning colour than a heat gradient. Polling lives
 * in the singleton and only runs while this surface is open.
 */
PillSurface {
    id: root

    mTop: 14
    mLeft: 16
    mRight: 16
    mBottom: 16

    implicitHeight: content.implicitHeight

    readonly property var dialKeys: Sysmon.hasGpu ? ["cpu", "gpu", "mem"] : ["cpu", "mem"]
    readonly property var cellKeys: Sysmon.hasVram ? ["vram"] : []

    onActiveChanged: Sysmon.open = active

    /** Partitions locales { key, label, mount, availGb, totalGb, pct }, au plus 3 : Home, Racine, puis un volume amovible monté, sinon Boot. */
    property var disks: []
    function refreshDisks() {
        if (!diskProc.running)
            diskProc.running = true;
    }

    /** Clic sur « Actualiser » : relit tout (l'icône tourne au moins 0,9 s pour qu'on voie que le clic a été pris en compte). */
    readonly property bool refreshBusy: diskProc.running || refreshMinSpin.running
    function manualRefreshAll() {
        Sysmon.primeAll();
        refreshMinSpin.restart();
        root.refreshDisks();
    }
    Timer { id: refreshMinSpin; interval: 900 }

    Process {
        id: diskProc
        command: ["bash", Quickshell.env("HOME") + "/.config/Scripts/quickshell/pillbar-disks.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                var payload = this.text.trim();
                if (!payload.length)
                    return;
                try {
                    var rank = function (k) { return k === "home" ? 0 : k === "root" ? 1 : k === "boot" ? 3 : 2; };
                    var list = JSON.parse(payload).map(function (d) {
                        return { key: d.key, label: d.label, mount: d.mount, availGb: d.avail_gb || 0, totalGb: d.total_gb || 0, pct: d.pct || 0 };
                    });
                    list.sort(function (a, b) { return rank(a.key) - rank(b.key); });
                    root.disks = list.slice(0, 3);
                } catch (e) {
                    console.warn("SysmonSurface: pillbar-disks.sh a renvoye un JSON invalide: " + e);
                }
            }
        }
        onRunningChanged: diskWatchdog.running = diskProc.running
    }

    /** Filet de securite : si le script reste bloque (df sur un volume qui ne repond plus), on force l'arret plutot que de laisser refreshDisks() coince par le garde « diskProc.running ». */
    Timer {
        id: diskWatchdog
        interval: 20000
        onTriggered: if (diskProc.running) diskProc.running = false
    }

    // Panneau ouvert : partitions relues toutes les 5 s (un simple df local).
    Timer {
        interval: 5000
        repeat: true
        running: root.active
        triggeredOnStart: true
        onTriggered: root.refreshDisks()
    }

    /**
     * The soul ember rests with the 系 header kanji: the kanji is the lantern,
     * the bead its flame, hovering just above the glyph with its wick rising into
     * it. Anchored to the header rather than the dial row so the ember sits in the
     * same deliberate spot whether three dials or two are shown (the header never
     * changes with GPU presence). With glyphs off the kanji is hidden, so the
     * anchor falls back to the SYSTEM label's left edge, vertically centred on the
     * header, and never floats. Mapped into surface-local space so the host can
     * offset it by the surface origin.
     */
    readonly property point soulPoint: {
        void root.width;
        void root.height;
        return sysLabel.mapToItem(root, -8 * root.s, sysLabel.height / 2);
    }

    ameForm: open ? "soul" : "off"
    amePoint: soulPoint

    component Dial: Item {
        id: dial

        property real arc: 0
        property string big: ""
        property string unit: ""
        property string sub: ""
        property string label: ""
        property bool shrink: false
        /** Par defaut le degrade flamme vermBurn->vermLit (cpu/gpu/mem). Les
         *  jauges disque veulent plutot une couleur pleine qui reflete un
         *  palier (normal/presque plein/plein), pas un degrade thermique. */
        property bool useFlatColor: false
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
                    if (dial.useFlatColor) {
                        ctx.strokeStyle = dial.flatColor;
                    } else {
                        var diag = r * 0.7071;
                        var grad = ctx.createLinearGradient(cx - diag, cy + diag, cx + diag, cy - diag);
                        grad.addColorStop(0, Theme.vermBurn);
                        grad.addColorStop(0.35, Theme.vermBurn);
                        grad.addColorStop(1, Theme.vermLit);
                        ctx.strokeStyle = grad;
                    }
                    ctx.beginPath();
                    ctx.arc(cx, cy, r, start, start + full * v / 100, false);
                    ctx.stroke();
                }
            }
        }

        /**
         * The big value owns the dial's exact centre so it reads as the focal
         * number whatever its width, with the label and sub line stacked
         * directly beneath it; centring the value rather than the whole column
         * means a one- or three-digit value never drifts off the eye line.
         */
        Row {
            id: bigRow
            anchors.centerIn: parent
            /** Ring gap is at the bottom, so its optical middle sits above the hole centre; lift the value there. */
            anchors.verticalCenterOffset: -12 * root.s
            spacing: 1 * root.s

            Text {
                id: bigText
                text: dial.big
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: (dial.shrink ? 16 : 20) * root.s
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
                font.pixelSize: 8.5 * root.s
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
        width: parent.width
        spacing: 0

        Item {
            width: parent.width
            height: 24 * root.s

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 9 * root.s

                Text {
                    id: sysLabel
                    anchors.verticalCenter: parent.verticalCenter
                    text: "SYSTEME"
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.DemiBold
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.8 * root.s
                }
            }

            Text {
                id: uptimeText
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: Sysmon.uptime
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 9.5 * root.s
                font.weight: Font.Bold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.1 * root.s
                font.features: { "tnum": 1 }
            }

            /** Rafraîchir : force une lecture immédiate plutôt que d'attendre
             *  le prochain tick (CPU/RAM/GPU toutes les 500ms-1s déjà quasi
             *  temps réel, mais les partitions ne se relisent que toutes les
             *  5 s). Tourne tant que la lecture des disques est en cours. */
            Item {
                id: sysRefreshBtn
                anchors.right: uptimeText.left
                anchors.rightMargin: 12 * root.s
                anchors.verticalCenter: parent.verticalCenter
                width: refreshRow.implicitWidth
                height: 16 * root.s

                Row {
                    id: refreshRow
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 5 * root.s
                    GlyphIcon {
                        id: sysRefreshGlyph
                        anchors.verticalCenter: parent.verticalCenter
                        width: 11 * root.s
                        height: 11 * root.s
                        name: "refresh"
                        color: root.refreshBusy ? Theme.flameGlow : (sysRefreshArea.containsMouse ? Theme.cream : Theme.iconDim)
                        stroke: 1.9
                        RotationAnimator {
                            target: sysRefreshGlyph
                            running: root.refreshBusy
                            from: 0
                            to: 360
                            duration: Motion.ms(900)
                            loops: Animation.Infinite
                            onRunningChanged: if (!running) sysRefreshGlyph.rotation = 0
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Actualiser"
                        color: root.refreshBusy ? Theme.flameGlow : (sysRefreshArea.containsMouse ? Theme.cream : Theme.subtle)
                        font.family: Theme.font
                        font.pixelSize: 9.5 * root.s
                        font.weight: Font.DemiBold
                    }
                }

                MouseArea {
                    id: sysRefreshArea
                    anchors.fill: parent
                    anchors.margins: -6 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.manualRefreshAll()
                }
            }
        }

        Item { width: 1; height: 16 * root.s }

        Item {
            width: parent.width
            height: 110 * root.s

            Repeater {
                model: root.dialKeys

                Dial {
                    required property int index
                    required property var modelData
                    readonly property string key: modelData
                    readonly property int val: key === "cpu" ? Sysmon.cpu : key === "gpu" ? Sysmon.gpu : Sysmon.memPct

                    // 2 cadrans : regroupés au centre ; 3 : répartis sur toute la largeur.
                    x: root.dialKeys.length > 2
                        ? index * (parent.width - width) / (root.dialKeys.length - 1)
                        : (parent.width - root.dialKeys.length * width - (root.dialKeys.length - 1) * 36 * root.s) / 2 + index * (width + 36 * root.s)

                    arc: val
                    big: key === "mem" ? Sysmon.memUsedGb.toFixed(1) : "" + val
                    unit: key === "mem" ? "" : "%"
                    shrink: key !== "mem" && val >= 100
                    label: key
                    sub: key === "cpu" ? (Sysmon.cpuTemp >= 0 ? Sysmon.cpuTemp + "°C" : "")
                        : key === "gpu" ? (Sysmon.gpuTemp >= 0 ? Sysmon.gpuTemp + "°C" : "")
                        : "/ " + Sysmon.memTotalGb.toFixed(0) + " GB"
                }
            }
        }

        Column {
            width: parent.width
            visible: root.cellKeys.length > 0

            Item { width: 1; height: 18 * root.s }

            Rectangle {
                width: parent.width
                height: 1
                color: Ui.flat ? "transparent" : Theme.hair
            }

            Item { width: 1; height: 13 * root.s }

            Item {
                width: parent.width
                height: 30 * root.s

                Repeater {
                    model: root.cellKeys

                    Item {
                        id: cell
                        required property int index
                        required property var modelData
                        readonly property string key: modelData

                        width: parent.width / root.cellKeys.length
                        height: parent.height
                        x: index * width

                        Rectangle {
                            anchors.left: parent.left
                            anchors.top: parent.top
                            anchors.topMargin: 2 * root.s
                            anchors.bottomMargin: 2 * root.s
                            height: parent.height - 4 * root.s
                            width: 1
                            visible: cell.index > 0
                            color: Theme.hairSoft
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 6 * root.s

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "VRAM · GB"
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 8 * root.s
                                font.weight: Font.Bold
                                font.capitalization: Font.AllUppercase
                                font.letterSpacing: 0.9 * root.s
                            }

                            Text {
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: Sysmon.vramUsedGb.toFixed(1) + " / " + Sysmon.vramTotalGb.toFixed(0)
                                color: Theme.cream
                                font.family: Theme.font
                                font.pixelSize: 13 * root.s
                                font.weight: Font.ExtraBold
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                }
            }
        }

        Item { width: 1; height: 18 * root.s }


        /**
         * Partitions locales en arc, même forme que la rangée cpu/mem au-dessus,
         * en couleur pleine par palier (pas le dégradé flamme) : normal, puis
         * onGlow sous 25 % libre, vermLit sous 10 % libre, pour lire « bientôt
         * plein » d'un coup d'œil comme la batterie.
         */
        Item {
            width: parent.width
            height: 110 * root.s

            Repeater {
                model: root.disks

                Dial {
                    required property int index
                    required property var modelData
                    readonly property real freePct: modelData.totalGb > 0 ? (modelData.availGb / modelData.totalGb) * 100 : 0

                    x: root.disks.length > 2
                        ? index * (parent.width - width) / (root.disks.length - 1)
                        : (parent.width - root.disks.length * width - (root.disks.length - 1) * 36 * root.s) / 2 + index * (width + 36 * root.s)

                    arc: Math.max(0, Math.min(100, 100 - freePct))
                    useFlatColor: true
                    flatColor: freePct < 10 ? Theme.vermLit : freePct < 25 ? Theme.onGlow : Theme.subtle
                    big: modelData.availGb.toFixed(modelData.availGb >= 10 ? 0 : 1)
                    unit: "Go"
                    shrink: modelData.availGb >= 100
                    label: modelData.label
                    sub: "/ " + modelData.totalGb.toFixed(modelData.totalGb >= 10 ? 0 : 1) + " Go"
                }
            }
        }
    }
}
