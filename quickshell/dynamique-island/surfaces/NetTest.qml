pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * Page « Test de débit » du centre de contrôle (Réglages › Réseau) : latence puis débit, seulement sur demande. Jamais en parallèle : le
 * débit sature le lien et fausserait la latence. La latence vient d'un ping court vers 1.1.1.1 ; celle de speedtest-cli, absurde sur
 * cette machine, n'est jamais montrée. speedtest-cli ne publie rien avant la fin : pendant l'étape de débit, la courbe lit les compteurs
 * de l'interface de la route par défaut (4 lectures par seconde).
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true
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

    /** Un résultat moyen est en orange, un mauvais en rouge. */
    function qualityColor(kind, v) {
        if (v < 0) return Theme.cream;
        var good = kind === "ping" ? v <= 30 : (kind === "down" ? v >= 100 : v >= 50);
        var mid = kind === "ping" ? v <= 80 : (kind === "down" ? v >= 25 : v >= 10);
        return good ? Theme.cream : (mid ? Theme.stateMid : Theme.stateBad);
    }
    /** Valeur mesurée, sinon le débit du moment, sinon un tiret. */
    function rate(v, live) { return v >= 0 ? fmtMbps(v) : (phase === "speed" && hasGraph ? fmtMbps(live) : "—"); }
    function fmtMbps(v) { return v >= 100 ? Math.round(v) + " Mb/s" : v.toFixed(1).replace(".", ",") + " Mb/s"; }

    function kbMove(dir) {}
    function kbAdjust(dir) {}
    function kbActivate() { root.runTest(); }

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
        spacing: 8 * root.s

        PageHead {
            s: root.s
            title: "TEST DE DÉBIT"
            back: root.inCard
            onBacked: root.requestBack()
        }

        Row {
            id: measures
            width: parent.width
            spacing: 6 * root.s
            readonly property real cell: (width - 2 * spacing) / 3
            CaseMesure {
                s: root.s
                width: measures.cell
                label: "Latence"
                value: root.pingMs >= 0 ? Math.round(root.pingMs) + " ms" : (root.phase === "ping" ? "…" : "—")
                ink: root.qualityColor("ping", root.pingMs)
            }
            CaseMesure {
                s: root.s
                width: measures.cell
                label: "Téléchargement"
                value: root.rate(root.downMbps, root.liveDown)
                ink: root.qualityColor("down", root.downMbps)
            }
            CaseMesure {
                s: root.s
                width: measures.cell
                label: "Envoi"
                value: root.rate(root.upMbps, root.liveUp)
                ink: root.qualityColor("up", root.upMbps)
            }
        }

        // Courbes du débit : pendant la mesure, gardées avec le résultat.
        Case {
            visible: root.hasGraph
            width: parent.width
            height: 108 * root.s
            s: root.s

            Row {
                x: 14 * root.s
                y: 9 * root.s
                spacing: 14 * root.s
                Repeater {
                    model: [["Téléchargement", Theme.vermLit, 1], ["Envoi", Theme.cream, 0.55]]
                    Row {
                        id: key
                        required property var modelData
                        spacing: 6 * root.s
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10 * root.s
                            height: 2 * root.s
                            radius: height / 2
                            color: key.modelData[1]
                            opacity: key.modelData[2]
                        }
                        Text {
                            text: key.modelData[0]
                            color: Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 10 * root.s
                            font.weight: Font.Medium
                        }
                    }
                }
            }
            Canvas {
                id: rateGraph
                anchors.fill: parent
                anchors.margins: 12 * root.s
                anchors.topMargin: 30 * root.s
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
                    ctx.strokeStyle = Theme.vermLit;
                    ctx.stroke();
                    var xe = x0 + (n - 1) * step;
                    ctx.lineTo(xe, h);
                    ctx.lineTo(x0, h);
                    ctx.closePath();
                    var g = ctx.createLinearGradient(0, 0, 0, h);
                    g.addColorStop(0, Qt.alpha(Theme.vermLit, 0.22));
                    g.addColorStop(1, Qt.alpha(Theme.vermLit, 0.0));
                    ctx.fillStyle = g;
                    ctx.fill();

                    if (root.testing) {
                        ctx.beginPath();
                        ctx.arc(xe, Y(dn[n - 1]), 3, 0, 2 * Math.PI);
                        ctx.fillStyle = Theme.vermLit;
                        ctx.fill();
                    }
                }
            }
        }

        CaseChoix {
            visible: !root.testing
            s: root.s
            width: parent.width
            lit: true
            label: root.downMbps >= 0 || root.error.length > 0 ? "Relancer le test" : "Lancer le test"
            onClicked: root.runTest()
        }
        Case {
            visible: root.testing
            width: parent.width
            height: 40 * root.s
            radius: 14 * root.s
            s: root.s
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 8 * root.s
                text: root.phase === "ping" ? "Mesure de la latence…" : "Mesure du débit, 10 à 20 s…"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                font.weight: Font.DemiBold
            }
            Jauge {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 14 * root.s
                anchors.rightMargin: 14 * root.s
                anchors.bottomMargin: 8 * root.s
                height: 3 * root.s
                s: root.s
                busy: root.testing
            }
        }

        // Erreur, ou serveur utilisé une fois le test fini.
        Text {
            visible: text.length > 0
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: root.error.length > 0 ? root.error : (root.testing ? "" : root.serverLabel)
            color: root.error.length > 0 ? Theme.stateBad : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: Font.Medium
        }
    }
}
