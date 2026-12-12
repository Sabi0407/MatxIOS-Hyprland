pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * 網 RÉSEAU sous-surface : test de débit + latence à la demande. Deux étapes
 * chaînées (jamais en parallèle, pour ne pas fausser la latence avec le
 * débit qui sature déjà le lien) : d'abord un ping court vers 1.1.1.1 (RTT
 * propre, petits paquets), puis speedtest-cli --json (down/up, choisit son
 * propre serveur). speedtest-cli a son propre champ "ping" mais il part en
 * vrille sur cette machine (valeurs absurdes, VPN probablement en cause) —
 * on ne l'affiche jamais, seul notre ping séparé fait foi. Rien au chargement
 * (100% sur clic), comme UpdateSurface.
 *
 * Graphique en direct : speedtest-cli ne publie rien avant la fin, donc le
 * débit réel est lu sur les compteurs de l'interface de la route par défaut
 * (/sys/class/net/<iface>/statistics, 4 lectures par seconde) pendant toute
 * l'étape de débit — téléchargement puis envoi, une courbe chacun.
 * Valeurs qualifiées (vert / orange / rouge) une fois le test fini.
 */
SettingsSurface {
    id: root

    backSurface: ""
    implicitHeight: content.implicitHeight

    property bool testing: false
    property string phase: ""     // "ping" | "speed" | ""
    property string error: ""
    property real pingMs: -1
    property real downMbps: -1
    property real upMbps: -1
    property string serverLabel: ""

    // Échantillons du graphique (Mb/s), 4 par seconde
    property var downPts: []
    property var upPts: []
    property real lastRx: -1
    property real lastTx: -1
    property real lastT: 0
    readonly property real liveDown: downPts.length ? downPts[downPts.length - 1] : 0
    readonly property real liveUp: upPts.length ? upPts[upPts.length - 1] : 0
    readonly property bool hasGraph: downPts.length > 2

    /** Seuils de qualité : bon / moyen / faible. */
    function qualityColor(kind, v) {
        if (v < 0) return Theme.cream;
        var good = kind === "ping" ? v <= 30 : (kind === "down" ? v >= 100 : v >= 50);
        var mid = kind === "ping" ? v <= 80 : (kind === "down" ? v >= 25 : v >= 10);
        return good ? Theme.stateGood : (mid ? Theme.stateMid : Theme.stateBad);
    }
    function fmtMbps(v) { return v >= 100 ? Math.round(v) + " Mb/s" : v.toFixed(1).replace(".", ",") + " Mb/s"; }

    rows: [
        { item: runRow, kind: "activate", activate: function () { root.runTest(); } }
    ]

    function runTest() {
        if (root.testing)
            return;
        root.testing = true;
        root.error = "";
        root.pingMs = -1;
        root.downMbps = -1;
        root.upMbps = -1;
        root.serverLabel = "";
        root.downPts = [];
        root.upPts = [];
        root.lastRx = -1;
        root.lastTx = -1;
        root.phase = "ping";
        pingProc.running = true;
    }

    Process {
        id: pingProc
        command: ["sh", "-c", "timeout 6 ping -c 4 -W 2 1.1.1.1"]
        stdout: StdioCollector {
            onStreamFinished: {
                var m = this.text.match(/= [\d.]+\/([\d.]+)\//);
                root.pingMs = m ? parseFloat(m[1]) : -1;
            }
        }
        onExited: function (exitCode) {
            if (exitCode !== 0 && root.pingMs < 0) {
                root.error = "Connexion impossible (ping)";
                root.testing = false;
                root.phase = "";
                return;
            }
            root.phase = "speed";
            rateProc.running = true;
            speedProc.running = true;
        }
    }

    Process {
        id: speedProc
        command: ["sh", "-c", "timeout 25 speedtest-cli --json 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(this.text);
                    root.downMbps = d.download / 1e6;
                    root.upMbps = d.upload / 1e6;
                    var srv = d.server || {};
                    root.serverLabel = [srv.sponsor, srv.name].filter(function (x) { return !!x; }).join(" · ");
                } catch (e) {
                    root.error = "Échec du test de débit";
                }
            }
        }
        onExited: function (exitCode) {
            rateProc.running = false;
            if (exitCode !== 0 && root.downMbps < 0 && root.error.length === 0)
                root.error = "Échec du test de débit (pas de réseau ?)";
            root.testing = false;
            root.phase = "";
        }
    }

    /** Compteurs octets de l'interface de la route par défaut, une ligne
     *  "ms rx tx" toutes les 250 ms tant que l'étape de débit tourne. */
    Process {
        id: rateProc
        command: ["sh", "-c",
            "i=$(ip route get 1.1.1.1 2>/dev/null | awk '{for(k=1;k<NF;k++) if($k==\"dev\"){print $(k+1); exit}}'); "
            + "[ -n \"$i\" ] || exit 1; d=/sys/class/net/$i/statistics; "
            + "while :; do echo \"$(date +%s%3N) $(cat $d/rx_bytes) $(cat $d/tx_bytes)\"; sleep 0.25; done"]
        stdout: SplitParser {
            onRead: function (line) {
                var p = line.trim().split(/\s+/);
                if (p.length < 3) return;
                var t = parseFloat(p[0]), rx = parseFloat(p[1]), tx = parseFloat(p[2]);
                if (root.lastRx >= 0 && t > root.lastT) {
                    var dt = (t - root.lastT) / 1000;
                    var down = Math.max(0, (rx - root.lastRx) * 8 / 1e6 / dt);
                    var up = Math.max(0, (tx - root.lastTx) * 8 / 1e6 / dt);
                    var a = root.downPts.slice(-119); a.push(down); root.downPts = a;
                    var b = root.upPts.slice(-119); b.push(up); root.upPts = b;
                }
                root.lastRx = rx; root.lastTx = tx; root.lastT = t;
            }
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        SettingsHeader {
            s: root.s
            title: "RÉSEAU"
            showBack: true
        }

        Item { width: 1; height: 8 * root.s }

        // ── Résultats (valeur en direct pendant le test, qualifiée à la fin)
        InfoLine {
            s: root.s
            glyph: "clock"
            label: "Latence"
            value: root.pingMs >= 0 ? Math.round(root.pingMs) + " ms" : (root.phase === "ping" ? "mesure…" : "—")
            valueColor: root.qualityColor("ping", root.pingMs)
        }
        InfoLine {
            s: root.s
            glyph: "download"
            label: "Téléchargement"
            value: root.downMbps >= 0 ? root.fmtMbps(root.downMbps)
                : (root.phase === "speed" && root.hasGraph ? root.fmtMbps(root.liveDown) : "—")
            valueColor: root.downMbps >= 0 ? root.qualityColor("down", root.downMbps) : Theme.subtle
        }
        InfoLine {
            s: root.s
            glyph: "arrow-up"
            label: "Envoi"
            value: root.upMbps >= 0 ? root.fmtMbps(root.upMbps)
                : (root.phase === "speed" && root.hasGraph ? root.fmtMbps(root.liveUp) : "—")
            valueColor: root.upMbps >= 0 ? root.qualityColor("up", root.upMbps) : Theme.subtle
        }

        // ── Graphique du débit (pendant l'analyse, gardé avec le résultat)
        Item {
            width: parent.width
            visible: root.hasGraph
            height: visible ? graphCol.implicitHeight + 10 * root.s : 0

            Column {
                id: graphCol
                x: 8 * root.s
                y: 6 * root.s
                width: parent.width - 16 * root.s
                spacing: 6 * root.s

                Item {
                    width: parent.width
                    height: legendRow.implicitHeight
                    Text {
                        anchors.left: parent.left
                        anchors.leftMargin: 6 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.testing ? "ANALYSE EN COURS" : "DÉBIT MESURÉ"
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 8.5 * root.s
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6 * root.s
                    }
                    Row {
                        id: legendRow
                        anchors.right: parent.right
                        anchors.rightMargin: 6 * root.s
                        spacing: 12 * root.s
                        Repeater {
                            model: [["Descendant", Theme.onGlow, 1], ["Montant", Theme.cream, 0.55]]
                            delegate: Row {
                                required property var modelData
                                spacing: 5 * root.s
                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 10 * root.s
                                    height: 2 * root.s
                                    radius: 1
                                    color: modelData[1]
                                    opacity: modelData[2]
                                }
                                Text {
                                    text: modelData[0]
                                    color: Theme.faint
                                    font.family: Theme.font
                                    font.pixelSize: 9 * root.s
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    width: parent.width
                    height: 70 * root.s
                    radius: 12 * root.s
                    color: Theme.frameBg
                    border.width: 1
                    border.color: Theme.frameBorder

                    Canvas {
                        id: rateGraph
                        anchors.fill: parent
                        anchors.margins: 10 * root.s
                        onWidthChanged: requestPaint()
                        Connections {
                            target: root
                            function onDownPtsChanged() { rateGraph.requestPaint(); }
                            function onTestingChanged() { rateGraph.requestPaint(); }
                        }
                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.reset();
                            var dn = root.downPts, up = root.upPts, n = dn.length;
                            if (n < 2) return;
                            var w = width, h = height;
                            var top = Math.max(1, Math.max(Math.max.apply(null, dn), Math.max.apply(null, up)) * 1.15);
                            var step = w / (Math.max(n, 40) - 1);
                            var x0 = w - (n - 1) * step;
                            function Y(v) { return h - (v / top) * h; }

                            ctx.lineWidth = 1;
                            ctx.strokeStyle = Theme.hairSoft;
                            ctx.beginPath(); ctx.moveTo(0, Math.round(h / 2) + 0.5); ctx.lineTo(w, Math.round(h / 2) + 0.5); ctx.stroke();

                            function curve(p) {
                                ctx.beginPath();
                                ctx.moveTo(x0, Y(p[0]));
                                for (var i = 1; i < p.length; i++) {
                                    var xa = x0 + (i - 1) * step, xb = x0 + i * step, xm = (xa + xb) / 2;
                                    ctx.bezierCurveTo(xm, Y(p[i - 1]), xm, Y(p[i]), xb, Y(p[i]));
                                }
                            }
                            ctx.lineJoin = "round";
                            ctx.lineCap = "round";

                            // montant : trait fin, discret
                            curve(up);
                            ctx.lineWidth = 1.5;
                            ctx.strokeStyle = Qt.alpha(Theme.cream, 0.55);
                            ctx.stroke();

                            // descendant : trait principal + dégradé
                            curve(dn);
                            ctx.lineWidth = 2;
                            ctx.strokeStyle = Theme.onGlow;
                            ctx.stroke();
                            var xe = x0 + (n - 1) * step;
                            ctx.lineTo(xe, h);
                            ctx.lineTo(x0, h);
                            ctx.closePath();
                            var g = ctx.createLinearGradient(0, 0, 0, h);
                            g.addColorStop(0, Qt.alpha(Theme.onGlow, 0.22));
                            g.addColorStop(1, Qt.alpha(Theme.onGlow, 0.0));
                            ctx.fillStyle = g;
                            ctx.fill();

                            if (root.testing) {
                                ctx.beginPath();
                                ctx.arc(xe, Y(dn[n - 1]), 3, 0, 2 * Math.PI);
                                ctx.fillStyle = Theme.onGlow;
                                ctx.fill();
                            }
                        }
                    }
                }
            }
        }

        Item { width: 1; height: 6 * root.s }
        Rectangle { width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }
        Item { width: 1; height: 6 * root.s }

        SettingsRow {
            id: runRow
            surface: root
            name: root.testing
                ? (root.phase === "ping" ? "Mesure de la latence…" : "Mesure du débit… (10-20 s)")
                : (root.downMbps >= 0 ? "Relancer le test" : "Lancer le test")
            sub: root.testing ? "" : "Ping · téléchargement · envoi"
            last: true

            GlyphIcon {
                id: runGlyph
                width: 16 * root.s
                height: 16 * root.s
                name: "refresh"
                color: root.focusRowItem === runRow ? Theme.cream : Theme.iconDim
                stroke: 1.9

                RotationAnimator {
                    target: runGlyph
                    running: root.testing
                    from: 0
                    to: 360
                    duration: Motion.ms(900)
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) runGlyph.rotation = 0
                }
            }
        }

        // Erreur, ou serveur utilisé une fois le test fini
        Text {
            readonly property string msg: root.error.length > 0 ? root.error
                : (!root.testing ? root.serverLabel : "")
            visible: msg.length > 0
            width: parent.width - 32 * root.s
            anchors.horizontalCenter: parent.horizontalCenter
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: msg
            color: root.error.length > 0 ? Theme.stateBad : Theme.faint
            font.family: Theme.font
            font.pixelSize: 10 * root.s
            topPadding: 8 * root.s
            bottomPadding: 4 * root.s
        }
    }
}
