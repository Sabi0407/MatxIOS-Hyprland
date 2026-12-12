pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Débit Internet en continu (bulle de droite, NetSpeedBubble) : compteurs
 * rx/tx de l'interface de la route par défaut (table main → l'interface
 * physique, wlo1 : avec un VPN, le trafic chiffré y passe aussi), lus chaque
 * seconde dans /sys/class/net. Lissage exponentiel (~4 s) pour ne pas sautiller
 * sur les rafales du Wi-Fi ; l'unité (Ko / Mo) ne change qu'avec une marge
 * (hystérésis), sinon l'affichage clignote entre « 980 Ko/s » et « 1,0 Mo/s ».
 */
Singleton {
    id: root

    property string iface: ""
    /** Octets/s, lissés. */
    property real down: 0
    property real up: 0

    /** Trafic réel en cours (bulle visible) : apparaît au-dessus de
     *  50 Ko/s dans un sens ou l'autre, disparaît après 6 s sous 20 Ko/s —
     *  pas de clignotement sur les petits échanges de fond. */
    property bool active: false
    onDownChanged: { activity(); var r = root._fmtStable(root.down, root._downMo); root._downMo = r.mo; root.downText = r.text; }
    onUpChanged: { activity(); var r = root._fmtStable(root.up, root._upMo); root._upMo = r.mo; root.upText = r.text; }
    function activity() {
        var m = Math.max(root.down, root.up);
        if (m >= 51200) { root.active = true; idleTimer.stop(); }
        else if (root.active && m < 20480 && !idleTimer.running) idleTimer.start();
        else if (m >= 20480) idleTimer.stop();
    }
    Timer { id: idleTimer; interval: 6000; onTriggered: root.active = false }

    property real _rx: -1
    property real _tx: -1
    property real _t: 0
    property var _hist: []
    /** Textes affichés (bulle) : unité stable. */
    property string downText: "0 Ko/s"
    property string upText: "0 Ko/s"
    property bool _downMo: false
    property bool _upMo: false
    /** Passe en Mo à partir de 1 Mo/s, repasse en Ko sous 0,7 Mo/s ; sous 1 Ko/s : « 0 Ko/s ». */
    function _fmtStable(v, mo) {
        var m = v / 1048576;
        var useMo = mo ? m >= 0.7 : m >= 1;
        if (useMo) return { mo: true, text: (m >= 10 ? Math.round(m) : m.toFixed(1).replace(".", ",")) + " Mo/s" };
        return { mo: false, text: (v < 1024 ? 0 : Math.round(v / 1024)) + " Ko/s" };
    }

    function fmt(v) {
        var m = v / 1048576;
        if (m >= 10) return Math.round(m) + " Mo/s";
        if (m >= 1) return m.toFixed(1).replace(".", ",") + " Mo/s";
        return Math.round(v / 1024) + " Ko/s";
    }

    Process {
        id: ifProc
        running: true
        // On saute l'interface « kill switch » de ProtonVPN (pvpn…ksintrf0 : interface factice qui porte une route par
        // défaut à faible métrique mais aucun trafic → le débit restait à 0) ; on retombe sur l'interface physique.
        command: ["sh", "-c", "ip -4 route show default table main | awk '{for(i=1;i<=NF;i++) if($i==\"dev\" && $(i+1) !~ /ksintrf/){print $(i+1); exit}}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                var i = this.text.trim();
                if (i !== root.iface) { root.iface = i; root._rx = -1; root._hist = []; }
            }
        }
    }
    Timer { interval: 10000; running: Flags.netSpeedOn; repeat: true; onTriggered: ifProc.running = true }
    // Bulle coupée : plus de lecture ; au rallumage, on repart de zéro (pas de pic sur l'écart).
    Connections {
        target: Flags
        function onNetSpeedOnChanged() {
            root._rx = -1; root._hist = []; root.down = 0; root.up = 0;
            if (Flags.netSpeedOn) ifProc.running = true;
        }
    }

    /** Compteurs lus directement dans /sys (pas de processus lancé chaque seconde). Chaque lecture est asynchrone : le débit se calcule
     *  quand les DEUX fichiers sont revenus (`loaded` donne le contenu frais ; `text()` seul renverrait la lecture précédente). */
    property int _pending: 0
    property real _nrx: -1
    property real _ntx: -1
    FileView {
        id: rxFile
        path: root.iface.length > 0 ? "/sys/class/net/" + root.iface + "/statistics/rx_bytes" : ""
        onLoaded: { root._nrx = parseFloat(text()); root._done(); }
        onLoadFailed: root._pending = 0
    }
    FileView {
        id: txFile
        path: root.iface.length > 0 ? "/sys/class/net/" + root.iface + "/statistics/tx_bytes" : ""
        onLoaded: { root._ntx = parseFloat(text()); root._done(); }
        onLoadFailed: root._pending = 0
    }
    function sample() {
        if (root._pending > 0 || root.iface.length === 0) return;
        root._pending = 2;
        rxFile.reload();
        txFile.reload();
    }
    function _done() {
        if (root._pending <= 0) return;
        if (--root._pending > 0) return;
        var rx = root._nrx, tx = root._ntx, t = Date.now();
        if (isNaN(rx) || isNaN(tx)) return;
        if (root._rx >= 0 && t > root._t) {
            var dt = (t - root._t) / 1000;
            var id = Math.max(0, (rx - root._rx) / dt), iu = Math.max(0, (tx - root._tx) / dt);
            // Lissage exponentiel : 30 % de la mesure + 70 % de l'historique (≈ 4 s) ; première mesure : telle quelle.
            var first = root._hist.length === 0;
            root._hist = [1];
            root.down = first ? id : root.down * 0.7 + id * 0.3;
            root.up = first ? iu : root.up * 0.7 + iu * 0.3;
        }
        root._rx = rx; root._tx = tx; root._t = t;
    }
    Timer {
        interval: 1000
        running: Flags.netSpeedOn && root.iface.length > 0
        repeat: true
        triggeredOnStart: true
        onTriggered: root.sample()
    }
}
