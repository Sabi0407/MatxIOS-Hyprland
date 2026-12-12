pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * Carte de test de débit/latence flottant au centre de l'écran, taille fixe
 * (900x600, même gabarit que Signal en scratchpad) plutôt qu'accrochée au
 * pill comme le reste des surfaces — demandé explicitement pour lire tous
 * les chiffres d'un coup d'œil. Même logique de test que l'ancien NetTest
 * (sous-page Système > Réseau, gardée pour l'accès rapide depuis la carte
 * wifi) mais dupliquée ici : NetTest hérite de SettingsSurface (chrome de
 * navigation par onglets) qui ne convient pas à une carte autonome.
 *
 * Ping séparé du débit (jamais en parallèle) pour ne pas fausser la latence
 * avec le lien déjà saturé par le débit. speedtest-cli a son propre champ
 * "ping" mais part en vrille derrière un VPN (mesuré ~30s pour un run
 * complet sur cette machine, d'où le timeout à 55s, pas 25 — trop court
 * faisait systématiquement échouer le test).
 */
Item {
    id: root

    property real s: 1
    signal requestClose

    width: 900
    height: 600

    property bool testing: false
    property string phase: ""     // "ping" | "speed" | ""
    property string error: ""
    property real pingMs: -1
    property real downMbps: -1
    property real upMbps: -1
    property string serverLabel: ""
    property string serverCountry: ""
    property real serverDistanceKm: -1
    property string isp: ""
    property string publicIp: ""
    property double lastTestedMs: 0

    readonly property bool hasResult: !root.testing && root.downMbps >= 0

    function runTest() {
        if (root.testing)
            return;
        root.testing = true;
        root.error = "";
        root.pingMs = -1;
        root.downMbps = -1;
        root.upMbps = -1;
        root.serverLabel = "";
        root.serverCountry = "";
        root.serverDistanceKm = -1;
        root.isp = "";
        root.publicIp = "";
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
            speedProc.running = true;
        }
    }

    Process {
        id: speedProc
        command: ["sh", "-c", "timeout 55 speedtest-cli --secure --json 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(this.text);
                    root.downMbps = d.download / 1e6;
                    root.upMbps = d.upload / 1e6;
                    var srv = d.server || {};
                    root.serverLabel = [srv.sponsor, srv.name].filter(function (x) { return !!x; }).join(" · ");
                    root.serverCountry = srv.country || "";
                    root.serverDistanceKm = srv.d !== undefined ? srv.d : -1;
                    var cli = d.client || {};
                    root.isp = cli.isp || "";
                    root.publicIp = cli.ip || "";
                    root.lastTestedMs = Date.now();
                } catch (e) {
                    root.error = "Échec du test de débit";
                }
            }
        }
        onExited: function (exitCode) {
            if (exitCode !== 0 && root.downMbps < 0 && root.error.length === 0)
                root.error = "Échec du test de débit (pas de réseau ?)";
            root.testing = false;
            root.phase = "";
        }
    }

    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 26 * root.s
        height: 22 * root.s

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * root.s

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "TEST DE DÉBIT"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.6 * root.s
            }
        }

        Item {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 22 * root.s
            height: 22 * root.s

            GlyphIcon {
                anchors.fill: parent
                name: "close"
                color: closeArea.containsMouse ? Theme.cream : Theme.faint
                stroke: 1.8
            }
            MouseArea {
                id: closeArea
                anchors.fill: parent
                anchors.margins: -6 * root.s
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.requestClose()
            }
        }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width - 52 * root.s
        spacing: 26 * root.s
        visible: !root.hasResult

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 68 * root.s
            height: 68 * root.s
            radius: width / 2
            color: Qt.alpha(Theme.vermLit, 0.16)

            GlyphIcon {
                id: runGlyph
                anchors.centerIn: parent
                width: 30 * root.s
                height: 30 * root.s
                name: "refresh"
                color: Theme.vermLit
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

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.testing
                ? (root.phase === "ping" ? "Mesure de la latence…" : "Mesure du débit… (jusqu'à 1min)")
                : "Prêt à tester"
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 15 * root.s
            font.weight: Font.DemiBold
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            visible: root.error.length > 0
            text: root.error
            color: Theme.vermLit
            font.family: Theme.font
            font.pixelSize: 11.5 * root.s
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !root.testing
            width: runLabel.implicitWidth + 40 * root.s
            height: 38 * root.s
            radius: 12 * root.s
            color: runArea.containsMouse ? Qt.darker(Theme.vermLit, 1.15) : Theme.vermLit

            Text {
                id: runLabel
                anchors.centerIn: parent
                text: root.error.length > 0 ? "Réessayer" : "Lancer le test"
                color: Theme.bright
                font.family: Theme.font
                font.weight: Font.DemiBold
                font.pixelSize: 12.5 * root.s
            }
            MouseArea {
                id: runArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.runTest()
            }
        }
    }

    Column {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 72 * root.s
        anchors.leftMargin: 26 * root.s
        anchors.rightMargin: 26 * root.s
        spacing: 22 * root.s
        visible: root.hasResult

        Row {
            width: parent.width
            spacing: 14 * root.s

            component StatCard: Rectangle {
                id: card
                required property string glyph
                required property string label
                required property string value
                width: (parent.width - 28 * root.s) / 3
                height: 128 * root.s
                radius: Ui.shape(18) * root.s
                color: Ui.slab(1)
                border.width: 1
                border.color: Ui.flat ? ("transparent") : (Theme.border)

                Column {
                    anchors.centerIn: parent
                    spacing: 10 * root.s

                    GlyphIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 20 * root.s
                        height: 20 * root.s
                        name: card.glyph
                        color: Theme.vermLit
                        stroke: 1.9
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: card.value
                        color: Theme.cream
                        font.family: Theme.font
                        font.weight: Font.Bold
                        font.pixelSize: 24 * root.s
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: card.label
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.Medium
                        font.capitalization: Font.AllUppercase
                        font.letterSpacing: 0.8 * root.s
                    }
                }
            }

            StatCard { glyph: "clock"; label: "Latence"; value: root.pingMs >= 0 ? Math.round(root.pingMs) + " ms" : "—" }
            StatCard { glyph: "download"; label: "Téléchargement"; value: root.downMbps.toFixed(1) + " Mb/s" }
            StatCard { glyph: "arrow-up"; label: "Envoi"; value: root.upMbps.toFixed(1) + " Mb/s" }
        }

        Rectangle { width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }

        component InfoRow: Item {
            id: row
            required property string glyphName
            required property string rowLabel
            required property string rowValue
            width: parent ? parent.width : 0
            height: 30 * root.s

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 10 * root.s

                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 15 * root.s
                    height: 15 * root.s
                    name: row.glyphName
                    color: Theme.iconDim
                    stroke: 1.8
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.rowLabel
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 11.5 * root.s
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 140 * root.s
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideMiddle
                text: row.rowValue
                color: Theme.cream
                font.family: Theme.font
                font.weight: Font.DemiBold
                font.pixelSize: 12 * root.s
                font.features: { "tnum": 1 }
            }
        }

        InfoRow {
            glyphName: "wifi"
            rowLabel: "Serveur"
            rowValue: root.serverLabel.length > 0
                ? root.serverLabel + (root.serverCountry.length > 0 ? " · " + root.serverCountry : "")
                    + (root.serverDistanceKm >= 0 ? " (" + Math.round(root.serverDistanceKm) + " km)" : "")
                : "—"
        }
        InfoRow { glyphName: "ethernet"; rowLabel: "Fournisseur"; rowValue: root.isp.length > 0 ? root.isp : "—" }
        InfoRow { glyphName: "computer"; rowLabel: "IP publique"; rowValue: root.publicIp.length > 0 ? root.publicIp : "—" }
        InfoRow {
            glyphName: "watch"
            rowLabel: "Dernière mesure"
            rowValue: root.lastTestedMs > 0 ? new Date(root.lastTestedMs).toLocaleTimeString(Qt.locale(), "HH:mm") : "—"
        }

        Item {
            width: parent.width
            height: 46 * root.s

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: rerunLabel.implicitWidth + 36 * root.s
                height: 36 * root.s
                radius: 12 * root.s
                color: rerunArea.containsMouse ? Qt.alpha(Theme.vermLit, 0.30) : Qt.alpha(Theme.vermLit, 0.18)

                Text {
                    id: rerunLabel
                    anchors.centerIn: parent
                    text: "Relancer le test"
                    color: Theme.cream
                    font.family: Theme.font
                    font.weight: Font.DemiBold
                    font.pixelSize: 11.5 * root.s
                }
                MouseArea {
                    id: rerunArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.runTest()
                }
            }
        }
    }
}
