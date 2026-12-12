pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

/**
 * Consommation de données par SSID : additionne les octets rx+tx de
 * l'interface Wi-Fi active toutes les 10 s et les attribue au
 * réseau actuellement connecté, persistée dans un petit JSON (même
 * patron que Flags.qml) pour survivre aux redémarrages de Quickshell.
 * Le compteur d'interface ne distingue pas les SSID lui-même : c'est ce
 * singleton qui fait la comptabilité en observant quel réseau est actif
 * à chaque échantillon.
 * Deux compteurs : `totals` (depuis toujours, détail Wi-Fi) et `daily`
 * (aujourd'hui, remis à zéro chaque jour à minuit — affiché sous la
 * tuile Wi-Fi : « MonWiFi · 1,2 Go aujourd'hui »).
 *
 * lastRaw/lastIface ne sont volontairement PAS persistés : un compteur
 * d'interface qui repart de 0 (reconnexion, reboot) doit juste réarmer
 * la base sans jamais compter une fausse valeur négative comme delta.
 */
Singleton {
    id: root

    readonly property var netDevices: (typeof Networking !== "undefined" && Networking && Networking.devices) ? Networking.devices.values : []
    readonly property var wifiDev: netDevices.find(function (d) { return d && d.type === DeviceType.Wifi; }) || null
    readonly property var wifiNets: (wifiDev && wifiDev.networks) ? wifiDev.networks.values : []
    readonly property var wifiActive: wifiNets.find(function (n) { return n && n.connected; }) || null
    readonly property string wifiIface: wifiDev ? (wifiDev.name || "") : ""
    readonly property string currentSsid: wifiActive ? (wifiActive.name || "") : ""

    property alias totals: adapter.totals
    property alias daily: adapter.daily
    property alias day: adapter.day

    function today() {
        var d = new Date();
        return d.getFullYear() + "-" + ("0" + (d.getMonth() + 1)).slice(-2) + "-" + ("0" + d.getDate()).slice(-2);
    }
    /** « 850 Mo », « 1,24 Go » */
    function fmt(b) {
        if (b >= 1e9) return (b / 1e9).toFixed(2).replace(".", ",") + " Go";
        if (b >= 1e6) return Math.round(b / 1e6) + " Mo";
        return Math.round(b / 1e3) + " Ko";
    }

    property real lastRaw: -1
    property string lastIface: ""

    /** Liste triée décroissant, en Go, pour l'affichage (voir WifiInfo.qml). */
    function gbList() {
        var out = [];
        var keys = Object.keys(root.totals || {});
        for (var i = 0; i < keys.length; i++)
            out.push({ ssid: keys[i], gb: root.totals[keys[i]] / 1e9 });
        out.sort(function (a, b) { return b.gb - a.gb; });
        return out;
    }

    function onSample(ssid, text) {
        var parts = text.trim().split(/\s+/).map(Number);
        if (parts.length < 2 || isNaN(parts[0]) || isNaN(parts[1]))
            return;
        var raw = parts[0] + parts[1];
        if (root.lastRaw >= 0 && root.lastIface === root.wifiIface && raw >= root.lastRaw && ssid.length > 0) {
            var delta = raw - root.lastRaw;
            var next = Object.assign({}, root.totals);
            next[ssid] = (next[ssid] || 0) + delta;
            root.totals = next;
            // Compteur du jour : repart de zéro au changement de date.
            var t = root.today();
            var d = root.day === t ? Object.assign({}, root.daily) : {};
            d[ssid] = (d[ssid] || 0) + delta;
            root.daily = d;
            root.day = t;
        }
        root.lastRaw = raw;
        root.lastIface = root.wifiIface;
    }

    Process {
        id: sampleProc
        property string ssid: ""
        stdout: StdioCollector {
            onStreamFinished: root.onSample(sampleProc.ssid, this.text)
        }
    }

    Timer {
        interval: 10000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (root.wifiIface.length === 0 || root.currentSsid.length === 0) {
                root.lastRaw = -1;
                root.lastIface = "";
                return;
            }
            if (sampleProc.running)
                return;
            sampleProc.ssid = root.currentSsid;
            sampleProc.command = ["sh", "-c",
                "cat /sys/class/net/\"$1\"/statistics/rx_bytes /sys/class/net/\"$1\"/statistics/tx_bytes 2>/dev/null",
                "sh", root.wifiIface];
            sampleProc.running = true;
        }
    }

    FileView {
        id: file
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/wifi-usage.json"
        blockLoading: true
        watchChanges: true
        printErrors: false

        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: function (error) {
            if (error === FileViewError.FileNotFound)
                writeAdapter();
        }

        JsonAdapter {
            id: adapter
            property var totals: ({})
            property var daily: ({})
            property string day: ""
        }
    }
}
