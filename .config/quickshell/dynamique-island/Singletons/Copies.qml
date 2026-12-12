pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../lib/format.js" as Fmt

/**
 * Copies rsync suivies (island-copies.py) : un journal rsync --info=progress2
 * déposé ou lié dans ~/.cache/dynamique-island/copies/<nom>.log apparaît dans
 * la bulle « Copie » de l'île, avec un <nom>.total optionnel pour un
 * pourcentage juste. La fin (ligne EXIT=<code>) envoie une notification ;
 * la copie reste affichée jusqu'à ce qu'on la ferme (dismiss), sauf la
 * sauvegarde USB (saveusb) : réussie, elle se ferme seule 10 s après la fin
 * (autoCloseNames) ; en échec elle reste, pour voir l'erreur.
 */
Singleton {
    id: root

    readonly property string dir: Quickshell.env("HOME") + "/.cache/dynamique-island/copies"
    /** [{ name, bytes, total, pct, bps, eta, exit }] */
    property var items: []
    readonly property bool shown: items.length > 0
    readonly property var cur: items.length > 0 ? items[0] : null
    readonly property bool running: items.some(function (c) { return c.exit === null; })

    function fmtBytes(b) {
        if (b >= 1e12) return (b / 1e12).toFixed(2).replace(".", ",") + " To";
        if (b >= 1e9) return (b / 1e9).toFixed(b >= 1e11 ? 0 : 1).replace(".", ",") + " Go";
        return Math.round(b / 1e6) + " Mo";
    }
    function fmtRate(b) { return b > 0 ? (b / 1e6).toFixed(0) + " Mo/s" : ""; }
    function fmtEta(sec) { return Fmt.fmtEta(sec); }
    /** Ferme une copie terminée : retire son journal (et son total) du dossier suivi. */
    function dismiss(c) {
        if (!c) return;
        Quickshell.execDetached(["rm", "-f", root.dir + "/" + c.name + ".log", root.dir + "/" + c.name + ".total"]);
    }

    /** Copies fermées automatiquement 10 s après une fin réussie. */
    readonly property var autoCloseNames: ["Sauvegarde USB", "Restauration USB"]
    /** nom → heure (ms) à laquelle la fermer */
    property var closeAt: ({})
    Timer {
        interval: 1000
        repeat: true
        running: Object.keys(root.closeAt).length > 0
        onTriggered: {
            var now = Date.now(), m = Object.assign({}, root.closeAt);
            for (var k in m) {
                if (now < m[k]) continue;
                var c = root.items.filter(function (x) { return x.name === k; })[0];
                if (c && c.exit === 0) root.dismiss(c);
                delete m[k];
            }
            root.closeAt = m;
        }
    }

    /** Copies déjà notifiées comme finies. */
    property var notified: ({})
    /** Première lecture faite : ce qui est déjà fini à ce moment-là ne
     *  déclenche pas de notification (redémarrage de l'île). */
    property bool firstRead: false
    onItemsChanged: {
        var n = Object.assign({}, root.notified);
        if (!root.firstRead) {
            root.firstRead = true;
            for (var j = 0; j < items.length; j++)
                if (items[j].exit !== null) n[items[j].name] = true;
            root.notified = n;
            return;
        }
        for (var i = 0; i < items.length; i++) {
            var c = items[i];
            if (c.exit !== null && !n[c.name]) {
                n[c.name] = true;
                if (c.exit === 0 && root.autoCloseNames.indexOf(c.name) >= 0) {
                    var m = Object.assign({}, root.closeAt);
                    m[c.name] = Date.now() + 10000;
                    root.closeAt = m;
                }
                Quickshell.execDetached(["notify-send", "-a", "Copies", "-i", "drive-harddisk-symbolic",
                    c.exit === 0 ? "Copie terminée" : "Copie en échec",
                    c.exit === 0 ? c.name + " · " + root.fmtBytes(c.bytes) : c.name + " · rsync code " + c.exit]);
            } else if (c.exit === null && n[c.name]) {
                delete n[c.name];
            }
        }
        root.notified = n;
    }

    Process {
        id: proc
        running: true
        command: [Quickshell.env("HOME") + "/.config/Scripts/system/ile/island-copies.py"]
        stdout: SplitParser {
            onRead: function (line) {
                try { root.items = JSON.parse(line); } catch (e) {}
            }
        }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 10000; onTriggered: proc.running = true }
}
