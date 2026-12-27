pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * Disques du serveur (Super+Alt+H) : une case par partage Samba monté dans /mnt/jelly, avec sa place libre. Données :
 * island-disques.py (df sous timeout, relu toutes les 10 s tant que la page est ouverte).
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    implicitHeight: content.implicitHeight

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

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 6 * root.s

        PageHead {
            s: root.s
            height: 18 * root.s
            title: "DISQUES DU SERVEUR"
            info: root.loaded ? "" : "Lecture…"
        }

        Repeater {
            model: root.loaded ? root.disks : 2

            CaseDisque {
                required property var modelData
                /** Le disque de la case ; nul pour les deux cases d'attente (modèle = 2), même pendant le passage aux vraies données. */
                readonly property var disk: root.loaded && modelData !== null && typeof modelData === "object" ? modelData : null
                s: root.s
                width: content.width
                name: disk ? disk.label || "" : ""
                ok: !disk || disk.ok === true
                freeGb: disk ? disk.avail_gb || 0 : 0
                totalGb: disk ? disk.total_gb || 0 : 0
            }
        }
    }
}
