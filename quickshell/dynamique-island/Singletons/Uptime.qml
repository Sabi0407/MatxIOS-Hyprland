pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/** Durée depuis le démarrage du PC (lue dans /proc/uptime, la veille y est comptée) : Réglages › Énergie et carte Alimentation du dock. */
Singleton {
    id: root

    property real seconds: 0
    readonly property date bootAt: new Date(Date.now() - seconds * 1000)

    function dur(sec) {
        var m = Math.floor(sec / 60), h = Math.floor(m / 60), d = Math.floor(h / 24);
        if (d > 0) return d + " j " + (h % 24) + " h " + (m % 60) + " min";
        if (h > 0) return h + " h " + (m % 60 < 10 ? "0" : "") + (m % 60) + " min";
        return Math.max(1, m) + " min";
    }
    readonly property string text: dur(seconds)
    /** « depuis 07:02 » (ou « depuis hier 23:40 ») */
    readonly property string since: {
        var b = bootAt, n = new Date();
        var hhmm = Qt.formatTime(b, "HH:mm");
        if (b.toDateString() === n.toDateString()) return "depuis " + hhmm;
        var y = new Date(n.getTime() - 86400000);
        return b.toDateString() === y.toDateString() ? "depuis hier " + hhmm : "depuis le " + Qt.formatDate(b, "dd/MM") + " " + hhmm;
    }

    function refresh() { if (!rd.running) rd.running = true; }
    Process {
        id: rd
        command: ["sh", "-c", "cut -d' ' -f1 /proc/uptime"]
        stdout: StdioCollector { onStreamFinished: { var v = parseFloat(this.text); if (!isNaN(v)) root.seconds = v; } }
    }
    Timer { interval: 30000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
}
