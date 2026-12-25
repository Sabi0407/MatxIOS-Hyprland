pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Fenêtres masquées par Mod+D (toggle_show_desktop.sh range toutes les fenêtres
 * de l'espace dans « special:showdesktop ») : l'île affiche un témoin à la place
 * de l'heure, comme pour un scratchpad ouvert (point qui pulse + texte, voir
 * hiddenTag dans Pill.qml), 3 secondes quand les fenêtres disparaissent, puis de
 * nouveau 3 secondes quand on revient sur l'espace d'où elles venaient alors
 * qu'elles sont masquées depuis plus de Flags.hiddenRemindMin minutes. Les
 * scratchpads (spotify, signal…) et Mod+Maj+I ne comptent pas.
 * Depuis le 24/12/2026, « special:minimized » aussi : le bouton « réduire » d'une appli
 * y envoie sa fenêtre (hypr/configs/reduction.lua) ; un clic sur son icône la ramène.
 *
 * Évènements bruts Hyprland (formats vérifiés en direct, adresses sans « 0x ») :
 *   openwindow    >> ADRESSE,ID_ESPACE,CLASSE,TITRE
 *   movewindowv2  >> ADRESSE,ID_ESPACE,NOM_ESPACE   (« special:special », -99)
 *   workspacev2   >> ID_ESPACE,NOM
 *   closewindow   >> ADRESSE
 * L'espace d'origine est celui connu AVANT le déplacement (openwindow, sonde
 * hyprctl au démarrage, déplacements précédents). Les fenêtres masquées sont
 * gardées dans un petit fichier JSON pour survivre à un redémarrage de l'île.
 */
Singleton {
    id: root

    /** Pour que le singleton soit instancié au démarrage (voir shell.qml). */
    readonly property bool ready: true

    readonly property var hiddenNames: ["special:showdesktop", "special:minimized"]
    readonly property string stateFile: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/hidden-windows.json"

    /** adresse → { ws: id d'espace normal, cls } pour les fenêtres visibles. */
    property var known: ({})
    /** adresse → { origin, since (ms), title, cls } pour les fenêtres masquées. */
    property var hidden: ({})
    property double lastRemind: 0
    property bool probed: false

    /** Témoin affiché dans l'île (Pill.qml) : texte principal, détail, visible 3 s. */
    property string tagMain: ""
    property string tagSub: ""
    property bool tagShown: false
    function showTag(main, sub) {
        root.tagMain = main;
        root.tagSub = sub;
        root.tagShown = true;
        tagTimer.restart();
    }
    Timer {
        id: tagTimer
        interval: 3000
        onTriggered: root.tagShown = false
    }

    /** Journal de diagnostic (~/.local/state/hidden-windows.log) : une ligne par
     *  évènement de masquage reçu, pour comprendre pourquoi une notification manque. */
    function dbg(msg) {
        Quickshell.execDetached(["sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s %s\n' \"$(date '+%F %T')\" \"$0\" >> \"$1\" && tail -n 200 \"$1\" > \"$1.tmp\" && mv -f \"$1.tmp\" \"$1\"",
            msg, (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/hidden-windows.log"]);
    }

    function norm(a) { return a.indexOf("0x") === 0 ? a.slice(2) : a; }

    function save() {
        Quickshell.execDetached(["sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$0\" > \"$1\"",
            JSON.stringify(root.hidden), root.stateFile]);
    }


    function ago(ms) {
        var min = Math.round(ms / 60000);
        if (min < 60) return min + " min";
        var h = Math.floor(min / 60), m = min % 60;
        return h + " h" + (m ? " " + ("0" + m).slice(-2) : "");
    }

    /** Mod+D déplace plusieurs fenêtres d'un coup : on les regroupe (même lot si
     *  elles arrivent à moins de 450 ms) avant d'afficher un seul témoin. */
    property var batch: []
    function onHidden(addr, wsName) {
        var origin = root.known[addr] ? root.known[addr].ws : -1;
        var cls = root.known[addr] ? root.known[addr].cls : "";
        var h = Object.assign({}, root.hidden);
        h[addr] = { origin: origin, since: Date.now(), title: "", cls: cls };
        root.hidden = h;
        root.save();
        root.batch = root.batch.concat([addr]);
        batchTimer.restart();
    }
    Timer {
        id: batchTimer
        interval: 450
        onTriggered: lookup.running = true
    }

    function onShown(addr, wsId) {
        var k = Object.assign({}, root.known);
        k[addr] = { ws: wsId, cls: (k[addr] && k[addr].cls) || (root.hidden[addr] && root.hidden[addr].cls) || "" };
        root.known = k;
        if (root.hidden[addr]) {
            var h = Object.assign({}, root.hidden);
            delete h[addr];
            root.hidden = h;
            root.save();
        }
    }

    function onClosed(addr) {
        var k = Object.assign({}, root.known);
        delete k[addr];
        root.known = k;
        if (root.hidden[addr]) {
            var h = Object.assign({}, root.hidden);
            delete h[addr];
            root.hidden = h;
            root.save();
        }
    }

    /** On arrive sur l'espace `wsId` : rappel des fenêtres masquées depuis assez longtemps. */
    function onArrived(wsId) {
        if (!Flags.hiddenNotify || Date.now() - root.lastRemind < 4000)
            return;
        var now = Date.now(), minMs = Math.max(1, Flags.hiddenRemindMin) * 60000;
        var due = [];
        for (var a in root.hidden) {
            var w = root.hidden[a];
            if (w.origin === wsId && now - w.since >= minMs)
                due.push(w);
        }
        root.dbg("arrivée espace " + wsId + " : " + due.length + " fenêtre(s) à rappeler (seuil " + Flags.hiddenRemindMin + " min)");
        if (!due.length)
            return;
        due.sort(function (x, y) { return x.since - y.since; });
        root.lastRemind = now;
        root.showTag("Masqué ici", "");
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var d = (event.data || "");
            if (event.name === "openwindow") {
                var p = d.split(",");
                var k = Object.assign({}, root.known);
                k[root.norm(p[0])] = { ws: parseInt(p[1]), cls: p[2] || "" };
                root.known = k;
            } else if (event.name === "movewindowv2") {
                var m = d.split(",");
                var addr = root.norm(m[0]), wsName = m.slice(2).join(",");
                root.dbg("movewindowv2 " + d + " notify=" + Flags.hiddenNotify + " dnd=" + Flags.dnd);
                if (root.hiddenNames.indexOf(wsName) >= 0)
                    root.onHidden(addr, wsName);
                else if (wsName.indexOf("special:") !== 0)
                    root.onShown(addr, parseInt(m[1]));
            } else if (event.name === "closewindow") {
                root.onClosed(root.norm(d.trim()));
            } else if (event.name === "workspacev2") {
                var id = parseInt(d.split(",")[0]);
                if (!isNaN(id) && id >= 1)
                    root.onArrived(id);
            }
        }
    }

    // ── Titres des fenêtres du lot, puis témoin dans l'île.
    Process {
        id: lookup
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                var addrs = root.batch;
                root.batch = [];
                var titles = {}, classes = {};
                try {
                    var arr = JSON.parse(this.text);
                    for (var i = 0; i < arr.length; i++) {
                        var a = root.norm(arr[i].address);
                        titles[a] = arr[i].title || "";
                        classes[a] = arr[i]["class"] || "";
                    }
                } catch (e) {}
                var first = "";
                var n = 0;
                for (var j = 0; j < addrs.length; j++) {
                    var w = root.hidden[addrs[j]];
                    if (!w)
                        continue;
                    w.title = titles[addrs[j]] || w.title;
                    w.cls = classes[addrs[j]] || w.cls;
                    if (!first)
                        first = w.title || w.cls;
                    n++;
                }
                root.save();
                root.dbg("lot de " + n + " fenêtre(s) masquée(s)");
                if (n > 0 && Flags.hiddenNotify)
                    root.showTag(n === 1 ? "Masqué" : "Masqué ×" + n, "");
            }
        }
    }

    // ── Au démarrage : espaces d'origine des fenêtres visibles, et fenêtres
    // déjà masquées (reprises du fichier d'état pour garder leur ancienneté).
    FileView {
        id: stateView
        path: root.stateFile
        blockLoading: true
        printErrors: false
    }

    Process {
        id: probe
        running: true
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                var saved = {};
                try { saved = JSON.parse(stateView.text()); } catch (e) {}
                var k = {}, h = {};
                try {
                    var arr = JSON.parse(this.text);
                    for (var i = 0; i < arr.length; i++) {
                        var c = arr[i], a = root.norm(c.address), wsName = (c.workspace && c.workspace.name) || "";
                        if (root.hiddenNames.indexOf(wsName) >= 0) {
                            var s = saved[a];
                            h[a] = { origin: s ? s.origin : -1, since: s ? s.since : Date.now(), title: c.title || "", cls: c.class || "" };
                        } else if (wsName.indexOf("special:") !== 0 && c.workspace) {
                            k[a] = { ws: c.workspace.id, cls: c.class || "" };
                        }
                    }
                } catch (e) {}
                root.known = k;
                root.hidden = h;
                root.probed = true;
                root.save();
            }
        }
    }
}
