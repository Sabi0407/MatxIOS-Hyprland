pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

/**
 * Casque filaire (casque-watch.py, service casque-watch)  :
 * branché, micro casque détecté, volume et plafond. Test micro : 5 s
 * enregistrées puis rejouées (test-micro.sh).
 */
Singleton {
    id: root

    property bool plugged: false
    property bool mic: false
    property int vol: 0
    property int limit: 80
    /** Son sur un casque : jack branché, ou sortie Bluetooth par défaut
     *  (Galaxy Buds…) → logo casque dans l'OSD du volume. */
    readonly property bool onHeadphones: {
        var sk = Pipewire.defaultAudioSink;
        var n = sk ? (sk.name || "") : "";
        if (n.indexOf("bluez_output") === 0) return true;
        return plugged && n.indexOf("pci-") >= 0;
    }
    /** Libellés explicites de ce qui est utilisé en ce moment (Réglages › Son) : où part le son, d'où vient la voix. */
    readonly property bool outHdmi: { var sk = Pipewire.defaultAudioSink; return !!sk && (sk.name || "").toLowerCase().indexOf("hdmi") >= 0; }
    readonly property string outLabel: outHdmi ? "Casque de l'écran externe (HDMI)" : (plugged ? "Casque branché sur le PC" : "Haut-parleurs du PC")
    readonly property string outIcon: outHdmi ? "monitor" : (plugged ? "headphones" : "speaker")
    readonly property string micLabel: (plugged && mic) ? "Micro du casque" : (plugged ? "Micro du PC (ce casque n'a pas de micro)" : "Micro intégré du PC")
    /** "" | "rec" | "play" | "nocasque" */
    property string testPhase: ""

    /** Vérification des micros (audit-micro.sh) : étape en cours ("", "pc", "casque") et verdict de chaque micro. */
    property string auditPhase: ""
    property string auditPc: ""
    property string auditCasque: ""
    readonly property var auditNames: ({ excellent: "excellent", bon: "bon", faible: "faible", aucun: "aucun signal", sature: "saturé", nocasque: "pas de casque", erreur: "erreur" })
    /** kind : "pc" (micro intégré), "casque" (micro du casque) ou "tous". */
    function audit(kind) {
        if (auditProc.running || testProc.running) return;
        var k = kind || "tous";
        if (k !== "casque") auditPc = "";
        if (k !== "pc") auditCasque = "";
        auditPhase = k === "casque" ? "casque" : "pc";
        auditProc.command = [Quickshell.env("HOME") + "/.config/Scripts/system/appareils/audit-micro.sh", k];
        auditProc.running = true;
    }

    /** kind : "pc" (micro intégré), "casque" (micro du casque) ou "" (le micro actuel). */
    function testMic(kind) {
        if (testProc.running) return;
        testProc.command = [Quickshell.env("HOME") + "/.config/Scripts/system/appareils/test-micro.sh"].concat(kind ? [kind] : []);
        testProc.running = true;
    }

    FileView {
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/casque.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                var o = JSON.parse(text());
                root.plugged = !!o.plugged; root.mic = !!o.mic;
                root.vol = o.vol || 0; root.limit = o.limit || 80;
            } catch (e) {}
        }
    }
    Process {
        id: auditProc
        command: [Quickshell.env("HOME") + "/.config/Scripts/system/appareils/audit-micro.sh", "tous"]
        stdout: SplitParser {
            onRead: function (l) {
                var w = l.split(" ");
                if (w[0] === "STEP") root.auditPhase = w[1];
                else if (w[0] === "RESULT") {
                    var v = root.auditNames[w[2]] || w[2];
                    for (var i = 3; i < w.length; i++)
                        if (w[i].indexOf("snr=") === 0 && w[2] !== "aucun" && w[2] !== "sature") v += " (" + Math.round(parseFloat(w[i].slice(4))) + " dB)";
                    if (w[1] === "pc") root.auditPc = v; else if (w[1] === "casque") root.auditCasque = v;
                }
            }
        }
        onExited: root.auditPhase = ""
    }
    Process {
        id: testProc
        command: [Quickshell.env("HOME") + "/.config/Scripts/system/appareils/test-micro.sh"]
        stdout: SplitParser { onRead: function (l) { root.testPhase = l === "done" ? "" : l; } }
        onExited: root.testPhase = ""
    }
}
