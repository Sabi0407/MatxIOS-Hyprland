pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * Page Système (Super+Alt+M et centre de contrôle), au dessin de Super+Y : une case par mesure (Sysmon : processeur, carte graphique
 * s'il y en a une, mémoire), puis une par partition locale. Les relevés ne tournent que page ouverte.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true
    implicitHeight: content.implicitHeight

    readonly property real gap: 8 * s
    readonly property int cells: Sysmon.hasGpu ? 3 : 2
    readonly property real cellW: (content.width - (cells - 1) * gap) / cells

    onActiveChanged: Sysmon.open = active

    function temp(t) { return t > 0 ? t + " °C" : ""; }
    function tempInk(t) { return t >= 90 ? Theme.stateBad : Theme.subtle; }

    /** Partitions locales { key, label, availGb, totalGb }, au plus 3 : Home, Racine, puis un volume amovible monté, sinon Boot. */
    property var disks: []
    function refreshDisks() {
        if (!diskProc.running)
            diskProc.running = true;
    }

    /** « Actualiser » : relit tout ; l'icône tourne 0,9 s, pour qu'on voie que le clic est pris. */
    function manualRefreshAll() {
        Sysmon.primeAll();
        refreshSpin.restart();
        root.refreshDisks();
    }
    Timer { id: refreshSpin; interval: 900 }

    Process {
        id: diskProc
        command: ["bash", Quickshell.env("HOME") + "/.config/Scripts/quickshell/pillbar-disks.sh"]
        stdout: StdioCollector {
            onStreamFinished: {
                const payload = this.text.trim();
                if (!payload.length)
                    return;
                try {
                    const rank = k => k === "home" ? 0 : k === "root" ? 1 : k === "boot" ? 3 : 2;
                    root.disks = JSON.parse(payload)
                        .map(d => ({ key: d.key, label: d.label, availGb: d.avail_gb || 0, totalGb: d.total_gb || 0 }))
                        .sort((a, b) => rank(a.key) - rank(b.key)).slice(0, 3);
                } catch (e) {
                    console.warn("SysmonSurface : réponse illisible de pillbar-disks.sh : " + e);
                }
            }
        }
        onRunningChanged: diskWatchdog.running = diskProc.running
    }

    /** Filet de sécurité : df bloqué sur un volume qui ne répond plus est arrêté, sinon refreshDisks() ne repartirait jamais. */
    Timer { id: diskWatchdog; interval: 20000; onTriggered: if (diskProc.running) diskProc.running = false }
    Timer {
        interval: 5000
        repeat: true
        running: root.active
        triggeredOnStart: true
        onTriggered: root.refreshDisks()
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: root.gap

        PageHead {
            s: root.s
            title: "SYSTÈME"
            back: root.inCard
            onBacked: root.requestBack()
            info: Sysmon.uptime.length ? "Allumé depuis " + Sysmon.uptime : ""

            PageRefresh { s: root.s; busy: refreshSpin.running; onClicked: root.manualRefreshAll() }
        }

        Row {
            spacing: root.gap

            CaseJauge {
                s: root.s
                width: root.cellW
                label: Sysmon.hasGpu ? "CPU" : "Processeur"
                value: Sysmon.cpu
                unit: "%"
                note: root.temp(Sysmon.cpuTemp)
                noteInk: root.tempInk(Sysmon.cpuTemp)
                frac: Sysmon.cpu / 100
            }
            CaseJauge {
                visible: Sysmon.hasGpu
                s: root.s
                width: root.cellW
                label: "GPU"
                value: Sysmon.gpu
                unit: "%"
                note: root.temp(Sysmon.gpuTemp)
                noteInk: root.tempInk(Sysmon.gpuTemp)
                frac: Sysmon.gpu / 100
            }
            CaseJauge {
                s: root.s
                width: root.cellW
                label: "Mémoire"
                value: Sysmon.memUsedGb.toFixed(1).replace(".", ",")
                unit: "Go"
                note: Sysmon.memTotalGb > 0 && !Sysmon.hasGpu ? "sur " + Sysmon.memTotalGb.toFixed(0) : ""
                frac: Sysmon.memPct / 100
                bad: Sysmon.memPct >= 90
            }
        }

        Column {
            width: parent.width
            visible: root.disks.length > 0
            topPadding: 6 * root.s
            spacing: 6 * root.s

            PageHead { s: root.s; height: 18 * root.s; title: "DISQUES" }

            Repeater {
                model: root.disks

                CaseDisque {
                    required property var modelData
                    s: root.s
                    width: content.width
                    name: modelData.label
                    freeGb: modelData.availGb
                    totalGb: modelData.totalGb
                }
            }
        }
    }
}
