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
    onDownChanged: { var r = root._fmtStable(root.down, root._downMo); root._downMo = r.mo; root.downText = r.text; }
    onUpChanged: { var r = root._fmtStable(root.up, root._upMo); root._upMo = r.mo; root.upText = r.text; }
    /** Apparition / disparition de la bulle, sur les valeurs lissées de CHAQUE mesure. */
    function activity(d, u) {
        var m = Math.max(d, u);
        if (m >= 51200) { root.active = true; idleTimer.stop(); }
        else if (root.active && m < 20480 && !idleTimer.running) idleTimer.start();
        else if (m >= 20480) idleTimer.stop();
    }
    Timer { id: idleTimer; interval: 6000; onTriggered: root.active = false }

    property real _rx: -1
    /** Valeurs lissées internes (mises à jour à chaque mesure) ; down/up n'en sont que la version publiée. */
    property real _sd: 0
    property real _su: 0
    /** Seuils où l'affichage change : apparition (20 et 50 Ko/s), couleur (100 Ko/s), bulle « occupée » (250 et 500 Ko/s). */
    readonly property var _marks: [20480, 51200, 102400, 262144, 524288]
    function _changed(old, v, mo) {
        if (root._fmtStable(old, mo).text !== root._fmtStable(v, mo).text) return true;
        for (var i = 0; i < root._marks.length; i++)
            if ((old >= root._marks[i]) !== (v >= root._marks[i])) return true;
        return false;
    }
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

    /** Interface de la route par défaut, lue dans /proc/net/route (table main, comme `ip -4 route show default table main`) sans
     *  lancer de processus (23/12/2026 : avant, sh + ip + awk toutes les 10 s). Route par défaut = destination et masque à 0,
     *  drapeau UP ; la plus faible métrique l'emporte. On saute l'interface « kill switch » de ProtonVPN (pvpn…ksintrf0 :
     *  interface factice qui porte une route par défaut à faible métrique mais aucun trafic → le débit restait à 0) ; on
     *  retombe sur l'interface physique. */
    function _pickIface(txt) {
        var best = "", bestMetric = Infinity, lines = txt.split("\n");
        for (var i = 1; i < lines.length; i++) {
            var f = lines[i].trim().split(/\s+/);
            if (f.length < 8 || f[1] !== "00000000" || f[7] !== "00000000") continue;
            if (!(parseInt(f[3], 16) & 1) || /ksintrf/.test(f[0])) continue;
            var m = parseInt(f[6], 10);
            if (m < bestMetric) { bestMetric = m; best = f[0]; }
        }
        return best;
    }
    FileView {
        id: routeFile
        path: "/proc/net/route"
        onLoaded: {
            var i = root._pickIface(text());
            if (i !== root.iface) { root.iface = i; root._rx = -1; root._hist = []; }
        }
    }
    Timer { interval: 10000; running: Flags.netSpeedOn; repeat: true; onTriggered: routeFile.reload() }
    // Bulle coupée : plus de lecture ; au rallumage, on repart de zéro (pas de pic sur l'écart).
    Connections {
        target: Flags
        function onNetSpeedOnChanged() {
            root._rx = -1; root._hist = []; root.down = 0; root.up = 0; root._sd = 0; root._su = 0;
            if (Flags.netSpeedOn) routeFile.reload();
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
            var nd = first ? id : root._sd * 0.7 + id * 0.3, nu = first ? iu : root._su * 0.7 + iu * 0.3;
            root._sd = nd; root._su = nu;
            root.activity(nd, nu);
            // Publié seulement si le texte affiché change ou qu'un seuil est franchi (24/12/2026) : avant, la valeur lissée
            // changeait à chaque seconde et faisait redessiner l'île en permanence, même quand rien ne bougeait à l'écran.
            if (first || root._changed(root.down, nd, root._downMo)) root.down = nd;
            if (first || root._changed(root.up, nu, root._upMo)) root.up = nu;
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
