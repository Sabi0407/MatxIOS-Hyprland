pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../Singletons"
import "../components"

/**
 * 波 WIFI surface: kanji header, wifi enable toggle and the live network list
 * sorted by signal strength. Security and known-profile ground truth come from
 * nmcli; clicking a secured unknown network expands an inline password row that
 * connects through `nmcli dev wifi connect`. Standalone root surface, so Escape
 * and the backdrop dismiss it like every other surface; the pill body provides
 * the material, this item draws no background.
 */
PillSurface {
    id: root

    mTop: 13
    mLeft: 16
    mRight: 16
    mBottom: 13

    property var barWindow

    /** Pastille d'action (QR code, bande, priorité…). */
    component ActChip: Rectangle {
        id: chip
        property real s: 1
        property string label: ""
        property string tip: ""
        property bool on: false
        signal clicked()
        height: 24 * s
        radius: height / 2
        color: on ? (ca.containsMouse ? Ui.tileOnHover : Ui.tileOn) : (ca.containsMouse ? Ui.tileOffHover : Ui.tileOff)
        border.width: 1
        border.color: on ? Ui.tileOnEdge : Ui.tileEdge
        Text {
            anchors.centerIn: parent
            width: parent.width - 10 * chip.s
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: chip.label
            color: chip.on ? Ui.tileOnText : Theme.cream
            font.family: Theme.font
            font.pixelSize: 10 * chip.s
            font.weight: Font.DemiBold
        }
        MouseArea {
            id: ca
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
        Tooltip {
            s: chip.s
            placement: "below"
            title: chip.tip
            show: chip.tip.length > 0 && ca.containsMouse
        }
    }

    /** Champ de saisie encadré (même style que le mot de passe). */
    component BoxField: Item {
        id: bf
        property real s: 1
        property alias text: tf.text
        property alias placeholder: tf.placeholderText
        property bool secret: false
        signal accepted()
        function focusField() { tf.forceActiveFocus(); }
        height: 34 * s
        Rectangle {
            anchors.fill: parent
            anchors.leftMargin: 6 * bf.s
            anchors.rightMargin: 6 * bf.s
            anchors.topMargin: 2 * bf.s
            anchors.bottomMargin: 2 * bf.s
            radius: height / 2
            color: Ui.field
            border.width: 1
            border.color: tf.activeFocus ? Ui.tileOnEdge : Ui.tileEdge
        }
        TextField {
            id: tf
            anchors.left: parent.left
            anchors.leftMargin: 18 * bf.s
            anchors.right: parent.right
            anchors.rightMargin: 18 * bf.s
            anchors.verticalCenter: parent.verticalCenter
            background: null
            padding: 0
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11.5 * bf.s
            echoMode: bf.secret ? TextInput.Password : TextInput.Normal
            placeholderTextColor: Theme.faint
            selectByMouse: true
            selectionColor: Theme.verm
            onAccepted: bf.accepted()
        }
    }

    readonly property var devices: (typeof Networking !== "undefined" && Networking && Networking.devices) ? Networking.devices.values : []
    readonly property var wifiDev: devices.find(function(d) { return d && d.type === DeviceType.Wifi }) || null
    readonly property string wifiIface: wifiDev ? (wifiDev.name || "wlan0") : "wlan0"
    readonly property bool wifiOn: (typeof Networking !== "undefined" && Networking) ? Networking.wifiEnabled : false
    readonly property var nets: (wifiDev && wifiDev.networks) ? wifiDev.networks.values : []
    readonly property var netsSorted: nets.slice().sort(function(a, b) {
        return ((b ? b.signalStrength : 0) || 0) - ((a ? a.signalStrength : 0) || 0)
    })
    readonly property var activeNet: nets.find(function(n) { return n && n.connected }) || null
    readonly property string statusText: !wifiOn ? "Désactivé"
        : (activeNet ? (activeNet.name || "Connecté") : "Non connecté")

    property var securityMap: ({})
    property var knownProfiles: ({})
    property string expandedSsid: ""
    property bool connecting: false
    property bool connectFailed: false
    property string connFailReason: ""
    property bool scanning: false

    /** Qualité du lien connecté : signal en mots (nmcli), latence vers la passerelle, VPN actif. */
    property int connSignal: 0
    property string connPing: ""
    readonly property string sigWord: connSignal >= 75 ? "Excellent" : connSignal >= 55 ? "Bon" : connSignal >= 35 ? "Moyen" : "Faible"
    readonly property color sigColor: connSignal >= 55 ? Theme.stateGood : connSignal >= 35 ? Theme.stateMid : Theme.stateBad
    readonly property string vpnLabel: Vpn.protonConnected ? "VPN Proton" : (Vpn.homeConnected ? "VPN maison" : "")
    readonly property string connQuality: connSignal > 0
        ? "<font color='" + sigColor.toString() + "'>" + sigWord + "</font>"
            + (connPing.length ? " · " + connPing : "") + (vpnLabel.length ? " · " + vpnLabel : "")
        : ""

    /** Test de débit à la demande (speedtest-cli) : "" | running | done | fail. */
    property string speedState: ""
    property string speedResult: ""

    /** Réseaux visibles sur les deux bandes (ssid → vrai) ; réglages du profil enregistré de la ligne ouverte. */
    property var bothBands: ({})
    property bool profAuto: true
    property int profPrio: 0
    property string profBand: ""

    /** QR code de connexion : SSID concerné, fichier SVG, et mode « le secret lu sert au QR, pas à l'affichage ». */
    property string qrSsid: ""
    property string qrPath: ""
    property string qrWanted: ""
    property bool qrMode: false

    /** Connexion à un réseau masqué (SSID saisi à la main). */
    property bool hiddenOpen: false

    /** Detail line under the connected row: IPv4 address plus band and bitrate from nmcli. */
    property string connIp: ""
    property string connBandRate: ""
    readonly property string connDetail: {
        var p = [];
        if (connIp.length) p.push(connIp);
        if (connBandRate.length) p.push(connBandRate);
        return p.join(" · ");
    }

    /**
     * SSID of the saved network whose stored password is currently shown, plus
     * the revealed secret itself. Keying both to one SSID keeps the reveal local
     * to the row the user asked about and lets `revealResolved` distinguish "not
     * yet read" from "read but empty" so an open profile shows a clear message.
     */
    property string revealedSsid: ""
    property string revealedPw: ""
    property bool revealResolved: false

    /**
     * Draft of the password being typed for `expandedSsid`. Lives on the root so
     * the field can restore itself from the draft if the keyed list model swaps
     * the delegate's network object under it on a rescan.
     */
    property string pwDraft: ""
    /** Mot de passe en clair dans le champ (bouton œil) ; remis à faux à
     *  chaque nouvelle saisie. */
    property bool pwVisible: false
    property string pendingPw: ""
    property string attemptSsid: ""
    property bool attemptWasKnown: false
    /** Réseau enregistré dont la connexion vient d'échouer faute de mot de
     *  passe (absent ou changé) : sa ligne affiche le champ mot de passe au
     *  lieu de Connecter/Oublier. nm-applet tourne en --no-agent, c'est donc
     *  l'île qui demande le mot de passe, plus aucune fenêtre externe. */
    property string needPwSsid: ""
    property var attemptNet: null

    implicitHeight: listFrame.y + listFrame.height

    function isSecured(ssid) {
        var sec = securityMap[ssid];
        return sec !== undefined && sec !== "" && sec !== "--";
    }

    function refresh() {
        secProc.running = true;
        profProc.running = true;
        bandProc.running = true;
        if (root.wifiDev)
            detailProc.running = true;
    }

    /**
     * Splits one `nmcli -t` line at its last unescaped colon and unescapes the
     * leading field. Returns null for lines without a field separator.
     */
    function splitTerse(line) {
        for (var k = line.length - 1; k >= 0; k--) {
            if (line[k] === ":" && (k === 0 || line[k - 1] !== "\\"))
                return { head: line.slice(0, k).replace(/\\:/g, ":"), tail: line.slice(k + 1) };
        }
        return null;
    }

    /**
     * Click dispatch for a network row. A connected or saved network expands the
     * inline confirm row (disconnect/connect plus forget) rather than acting at
     * once; an open unknown network connects directly; an unknown secured network
     * expands the password row. Tapping the open row again collapses it.
     */
    function activateNetwork(net) {
        if (!net)
            return;
        var ssid = net.name || "";
        if (expandedSsid === ssid && ssid.length) {
            expandedSsid = "";
            return;
        }
        if (net.connected || knownProfiles[ssid] === true) {
            connectFailed = false;
            pwDraft = "";
            expandedSsid = ssid;
            return;
        }
        if (!isSecured(ssid)) {
            expandedSsid = "";
            if (typeof net.connect === "function")
                net.connect();
            refresh();
            return;
        }
        connectFailed = false;
        pwDraft = "";
        expandedSsid = ssid;
    }

    /**
     * Connects a saved profile from its confirm row. Known profiles connect by
     * name through the device so no password prompt is needed. The row shows a
     * spinner until the active network lands or the safety timer gives up.
     */
    function connectKnown(net) {
        if (!net)
            return;
        expandedSsid = "";
        connecting = true;
        connectFailed = false;
        attemptSsid = net.name || "";
        attemptNet = net;
        connSpinTimer.restart();
        if (typeof net.connect === "function")
            net.connect();
        refresh();
    }

    function disconnectNetwork(net) {
        if (!net)
            return;
        expandedSsid = "";
        WifiWatch.hush(12000);
        if (typeof net.disconnect === "function")
            net.disconnect();
        refresh();
    }

    /**
     * Drops the saved connection profile for `ssid`. The SSID is passed as its
     * own argv element so an odd character can neither break nor inject the
     * command. The list refreshes once nmcli exits.
     */
    function forgetNetwork(ssid) {
        if (forgetProc.running || !ssid.length)
            return;
        expandedSsid = "";
        WifiWatch.hush(12000);
        forgetProc.command = ["nmcli", "connection", "delete", "id", ssid];
        forgetProc.running = true;
    }

    /**
     * Reveals the stored password of a saved profile, or hides it again if the
     * same row is already showing. NetworkManager lets the owning user read their
     * own saved secret without root, so this runs unprivileged. The SSID is
     * passed as its own argv element so an odd character can neither break nor
     * inject the command.
     */
    function revealPassword(ssid) {
        if (!ssid.length)
            return;
        if (revealedSsid === ssid) {
            hidePassword();
            return;
        }
        hideQr();
        revealedSsid = ssid;
        revealedPw = "";
        revealResolved = false;
        revealProc.command = ["nmcli", "-s", "-g", "802-11-wireless-security.psk", "connection", "show", "id", ssid];
        // Authentification d'abord (YubiKey, ou mot de passe si la clé est
        // absente) : carte de l'île via pkexec, puis lecture du secret.
        AuthAgent.pendingLabel = "Afficher le mot de passe Wi-Fi";
        revealAuth.running = true;
    }

    function hidePassword() {
        revealedSsid = "";
        revealedPw = "";
        revealResolved = false;
        qrMode = false;
    }

    // ── QR code de connexion ─────────────────────────────────────────────
    function secType(ssid) {
        var sec = securityMap[ssid] || "";
        return (sec === "" || sec === "--") ? "nopass" : (sec.indexOf("WEP") >= 0 ? "WEP" : "WPA");
    }

    /** Affiche (ou masque) le QR du réseau enregistré : même authentification que « Afficher » le mot de passe. */
    function toggleQr(ssid) {
        if (!ssid.length)
            return;
        if (qrSsid === ssid) {
            hideQr();
            return;
        }
        hideQr();
        hidePassword();
        qrWanted = ssid;
        if (!isSecured(ssid)) {
            runQr(ssid, "");
            return;
        }
        qrMode = true;
        revealedSsid = ssid;
        revealedPw = "";
        revealResolved = false;
        revealProc.command = ["nmcli", "-s", "-g", "802-11-wireless-security.psk", "connection", "show", "id", ssid];
        AuthAgent.pendingLabel = "Afficher le QR code Wi-Fi";
        revealAuth.running = true;
    }

    function runQr(ssid, pw) {
        qrProc.ssid = ssid;
        qrProc.pw = pw;
        qrProc.command = ["python3", "-I", Quickshell.env("HOME") + "/.config/Scripts/quickshell/wifi-qr.py", ssid, secType(ssid)];
        qrProc.running = true;
    }

    function hideQr() {
        if (qrPath.length)
            Quickshell.execDetached(["rm", "-f", qrPath]);
        qrPath = "";
        qrSsid = "";
        qrMode = false;
    }

    // ── Réglages du profil enregistré (bande, priorité, reconnexion auto) ─
    function loadProfInfo(ssid) {
        if (!ssid.length || knownProfiles[ssid] !== true)
            return;
        profInfoProc.command = ["nmcli", "-g", "connection.autoconnect,connection.autoconnect-priority,802-11-wireless.band",
            "connection", "show", "id", ssid];
        profInfoProc.running = true;
    }

    function profModify(ssid, prop, value, reconnect) {
        if (modProc.running || !ssid.length)
            return;
        modProc.command = ["sh", "-c",
            "nmcli connection modify id \"$1\" \"$2\" \"$3\" && { [ \"$4\" = 1 ] && nmcli connection up id \"$1\"; true; }",
            "sh", ssid, prop, value, reconnect ? "1" : "0"];
        modProc.running = true;
    }

    function toggleAuto(ssid) {
        profAuto = !profAuto;
        profModify(ssid, "connection.autoconnect", profAuto ? "yes" : "no", false);
    }

    function togglePriority(ssid) {
        profPrio = profPrio > 0 ? 0 : 10;
        profModify(ssid, "connection.autoconnect-priority", String(profPrio), false);
    }

    /** auto → 5 GHz → 2,4 GHz → auto ; reconnecte tout de suite si c'est le réseau actif (coupure voulue : pas de notif). */
    function cycleBand(ssid, isActive) {
        profBand = profBand === "" ? "a" : (profBand === "a" ? "bg" : "");
        if (isActive)
            WifiWatch.hush(20000);
        profModify(ssid, "802-11-wireless.band", profBand, isActive);
    }

    function bandLabel(b) { return b === "a" ? "5 GHz" : (b === "bg" ? "2,4 GHz" : "Bande"); }

    // ── Test de débit ────────────────────────────────────────────────────
    function runSpeedTest() {
        if (speedProc.running)
            return;
        speedState = "running";
        speedResult = "";
        speedProc.running = true;
    }

    // ── Réseau masqué ────────────────────────────────────────────────────
    function toggleHidden() {
        hiddenOpen = !hiddenOpen;
        connectFailed = false;
        connFailReason = "";
        if (hiddenOpen) {
            expandedSsid = "";
            Qt.callLater(function() { hidSsid.focusField(); });
            hidScroll.restart();
        }
    }

    function closeHidden() {
        hiddenOpen = false;
        hidSsid.text = "";
        hidPw.text = "";
    }

    function connectHidden() {
        var ssid = hidSsid.text.trim();
        var pw = hidPw.text;
        if (!ssid.length || connProc.running)
            return;
        if (pw.length && (pw.length < 8 || (pw.length > 63 && !(pw.length === 64 && /^[0-9a-fA-F]+$/.test(pw))))) {
            connectFailed = true;
            connFailReason = pw.length < 8 ? "Mot de passe trop court (8 caractères minimum)" : "Mot de passe trop long (63 maximum)";
            return;
        }
        connecting = true;
        connectFailed = false;
        connFailReason = "";
        attemptSsid = ssid;
        attemptWasKnown = knownProfiles[ssid] === true;
        pendingPw = pw;
        connProc.command = pw.length
            ? ["nmcli", "--ask", "dev", "wifi", "connect", ssid, "hidden", "yes"]
            : ["nmcli", "dev", "wifi", "connect", ssid, "hidden", "yes"];
        connProc.running = true;
    }

    /**
     * Connects via `nmcli --ask`, feeding the password through stdin so the
     * secret never appears in the process command line (`/proc/<pid>/cmdline`
     * is world-readable for the whole connection attempt).
     */
    function connectWithPassword(ssid, pw) {
        if (connProc.running || !pw.length)
            return;
        // WPA2 : 8 à 63 caractères, ou exactement 64 en hexadécimal. Hors de
        // ces bornes NetworkManager enregistre quand même le profil puis
        // redemande le mot de passe en boucle, sans message clair.
        if (pw.length < 8 || (pw.length > 63 && !(pw.length === 64 && /^[0-9a-fA-F]+$/.test(pw)))) {
            connectFailed = true;
            connFailReason = pw.length < 8
                ? "Mot de passe trop court (8 caractères minimum)"
                : "Mot de passe trop long (" + pw.length + " caractères, 63 maximum) — collé deux fois ?";
            return;
        }
        connecting = true;
        connectFailed = false;
        connFailReason = "";
        attemptSsid = ssid;
        attemptWasKnown = knownProfiles[ssid] === true;
        pendingPw = pw;
        connProc.command = ["nmcli", "--ask", "dev", "wifi", "connect", ssid];
        connProc.running = true;
    }

    /**
     * Reload pulse: forces a fresh nmcli rescan and spins the control for up to
     * 10s. The device scanner already runs while the surface is open, so the
     * list never empties; this only refreshes results and drives the spinner.
     */
    function startScan() {
        if (!wifiOn)
            return;
        scanning = true;
        rescanProc.running = true;
        scanTimer.restart();
    }

    function stopScan() {
        scanning = false;
        scanTimer.stop();
    }

    onActiveChanged: {
        if (active) {
            refresh();
            startScan();
        } else {
            stopScan();
            expandedSsid = "";
            hideQr();
            closeHidden();
            connecting = false;
            connSpinTimer.stop();
            connectFailed = false;
            needPwSsid = "";
            hidePassword();
        }
    }

    onWifiOnChanged: if (!wifiOn) stopScan()

    /** Fait défiler jusqu'au formulaire « Réseau masqué » une fois la mise en page faite. */
    Timer {
        id: hidScroll
        interval: 80
        onTriggered: netFlick.contentY = Math.max(0, netFlick.contentHeight - netFlick.height)
    }

    onExpandedSsidChanged: {
        pwVisible = false;
        if (revealedSsid !== expandedSsid) hidePassword();
        if (qrSsid !== expandedSsid) hideQr();
        if (expandedSsid.length) {
            hiddenOpen = false;
            loadProfInfo(expandedSsid);
        }
    }

    /** The known-profile spinner ends when the attempted network reports connected; the detail line follows every active-network change. */
    onActiveNetChanged: {
        if (root.activeNet && root.attemptSsid.length && (root.activeNet.name || "") === root.attemptSsid) {
            root.connecting = false;
            connSpinTimer.stop();
        }
        if (root.active && root.wifiDev)
            detailProc.running = true;
    }

    Binding {
        target: root.wifiDev
        property: "scannerEnabled"
        value: root.active && root.wifiOn
        when: root.wifiDev !== null
    }

    Timer {
        id: scanTimer
        interval: 10000
        onTriggered: root.stopScan()
    }

    /** Échec d'un réseau enregistré : mot de passe manquant/refusé → la
     *  ligne passe en saisie du mot de passe (connexion via nmcli --ask). */
    Connections {
        target: root.attemptNet
        ignoreUnknownSignals: true
        function onConnectionFailed(reason) {
            var ssid = root.attemptNet ? (root.attemptNet.name || "") : "";
            root.connecting = false;
            connSpinTimer.stop();
            root.attemptNet = null;
            if (!ssid.length)
                return;
            var pwIssue = reason === ConnectionFailReason.NoSecrets
                || reason === ConnectionFailReason.WifiClientFailed
                || reason === ConnectionFailReason.WifiAuthTimeout
                || reason === ConnectionFailReason.WifiClientDisconnected;
            if (pwIssue && root.isSecured(ssid)) {
                root.needPwSsid = ssid;
                root.pwDraft = "";
                root.connectFailed = reason !== ConnectionFailReason.NoSecrets;
                root.connFailReason = root.connectFailed ? "mot de passe refusé" : "";
                root.expandedSsid = ssid;
            } else {
                root.connectFailed = true;
                root.connFailReason = ConnectionFailReason.toString(reason);
                root.expandedSsid = ssid;
            }
        }
    }

    /** Safety net for the known-profile spinner when a connect silently never lands. */
    Timer {
        id: connSpinTimer
        interval: 10000
        onTriggered: root.connecting = false
    }

    Process {
        id: rescanProc
        command: ["nmcli", "dev", "wifi", "rescan"]
    }

    Process {
        id: secProc
        command: ["nmcli", "-t", "-f", "SSID,SECURITY", "dev", "wifi", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                var map = {};
                var lines = this.text.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    if (!lines[i].length)
                        continue;
                    var parts = root.splitTerse(lines[i]);
                    if (parts && parts.head.length)
                        map[parts.head] = parts.tail;
                }
                root.securityMap = map;
            }
        }
    }

    Process {
        id: profProc
        command: ["nmcli", "-t", "-f", "NAME,TYPE", "connection", "show"]
        stdout: StdioCollector {
            onStreamFinished: {
                var set = {};
                var lines = this.text.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    var parts = root.splitTerse(lines[i]);
                    if (parts && parts.head.length && parts.tail === "802-11-wireless")
                        set[parts.head] = true;
                }
                root.knownProfiles = set;
            }
        }
    }

    /**
     * Connected-network detail: band and bitrate of the ACTIVE nmcli row plus the
     * interface IPv4, marker-prefixed so a missing half can't shift the parse.
     */
    Process {
        id: detailProc
        command: ["sh", "-c",
            "LC_ALL=C nmcli -t -f ACTIVE,BAND,RATE,SIGNAL dev wifi list --rescan no | awk -F: '$1==\"yes\"{print \"BR \" $2 \" · \" $3; print \"SG \" $4}'; "
            + "ip -4 -o addr show dev \"$1\" scope global | awk '{split($4,a,\"/\"); print \"IP \" a[1]; exit}'",
            "sh", root.wifiIface]
        stdout: StdioCollector {
            onStreamFinished: {
                var br = "";
                var ip = "";
                var sg = 0;
                var lines = this.text.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    if (lines[i].indexOf("BR ") === 0)
                        br = lines[i].slice(3).trim();
                    else if (lines[i].indexOf("IP ") === 0)
                        ip = lines[i].slice(3).trim();
                    else if (lines[i].indexOf("SG ") === 0)
                        sg = parseInt(lines[i].slice(3)) || 0;
                }
                root.connSignal = sg;
                root.connBandRate = br;
                root.connIp = ip;
            }
        }
    }

    /** Latence vers la passerelle (3 ping rapides) et pertes, toutes les 6 s tant que la carte est ouverte. */
    Process {
        id: pingProc
        command: ["sh", "-c",
            "gw=$(ip -4 route show default dev \"$1\" | awk '{print $3; exit}'); "
            + "[ -n \"$gw\" ] && LC_ALL=C ping -n -c 3 -i 0.2 -W 1 \"$gw\" 2>/dev/null | tail -2",
            "sh", root.wifiIface]
        stdout: StdioCollector {
            onStreamFinished: {
                var loss = /(\d+(?:\.\d+)?)% packet loss/.exec(this.text);
                var rtt = /= [\d.]+\/([\d.]+)\//.exec(this.text);
                var lp = loss ? parseFloat(loss[1]) : 0;
                if (rtt)
                    root.connPing = Math.round(parseFloat(rtt[1])) + " ms" + (lp > 0 ? " · " + Math.round(lp) + " % perdus" : "");
                else
                    root.connPing = lp >= 100 ? "passerelle muette" : "";
            }
        }
    }

    Timer {
        interval: 6000
        repeat: true
        triggeredOnStart: true
        running: root.active && root.activeNet !== null
        onTriggered: {
            if (!pingProc.running)
                pingProc.running = true;
            if (!detailProc.running && root.wifiDev)
                detailProc.running = true;
        }
    }

    /** Réseaux présents sur 2,4 GHz ET 5 GHz (pour proposer de forcer la bande). */
    Process {
        id: bandProc
        command: ["nmcli", "-t", "-f", "SSID,BAND", "dev", "wifi", "list", "--rescan", "no"]
        stdout: StdioCollector {
            onStreamFinished: {
                var seen = {};
                var lines = this.text.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    var parts = root.splitTerse(lines[i]);
                    if (!parts || !parts.head.length)
                        continue;
                    var e = seen[parts.head] || { g: false, a: false };
                    if (parts.tail.indexOf("2.4") === 0) e.g = true;
                    else if (parts.tail.indexOf("5") === 0) e.a = true;
                    seen[parts.head] = e;
                }
                var map = {};
                for (var k in seen)
                    if (seen[k].g && seen[k].a)
                        map[k] = true;
                root.bothBands = map;
            }
        }
    }

    /** Réglages du profil de la ligne ouverte : reconnexion auto, priorité, bande forcée. */
    Process {
        id: profInfoProc
        stdout: StdioCollector {
            onStreamFinished: {
                var l = this.text.split("\n");
                root.profAuto = (l[0] || "").trim() !== "no";
                root.profPrio = parseInt(l[1]) || 0;
                root.profBand = (l[2] || "").trim();
            }
        }
    }

    Process {
        id: modProc
        onExited: {
            root.loadProfInfo(root.expandedSsid);
            root.refresh();
        }
    }

    /** QR code : le mot de passe passe par stdin, jamais en argument. */
    Process {
        id: qrProc
        property string ssid: ""
        property string pw: ""
        stdinEnabled: true
        property string err: ""
        onStarted: write(qrProc.pw + "\n")
        stderr: StdioCollector { onStreamFinished: qrProc.err = this.text.trim() }
        stdout: StdioCollector {
            onStreamFinished: {
                var path = this.text.trim();
                qrProc.pw = "";
                if (path.length && root.qrWanted === qrProc.ssid) {
                    root.qrPath = path;
                    root.qrSsid = qrProc.ssid;
                } else if (!path.length) {
                    // Aucun fichier : on le dit au lieu de ne rien afficher.
                    Quickshell.execDetached(["notify-send", "-a", "Wi-Fi", "QR code impossible", qrProc.err.length ? qrProc.err.split("\n").pop() : "Le générateur n'a rien renvoyé"]);
                    root.qrWanted = "";
                }
            }
        }
    }

    /** Test de débit (speedtest-cli) : mesure la sortie réelle, donc via le VPN s'il est actif. */
    Process {
        id: speedProc
        command: ["timeout", "90", "speedtest-cli", "--simple"]
        stdout: StdioCollector {
            onStreamFinished: {
                var d = /Download: ([\d.]+)/.exec(this.text);
                var u = /Upload: ([\d.]+)/.exec(this.text);
                if (d && u) {
                    root.speedResult = "↓ " + Math.round(parseFloat(d[1])) + " · ↑ " + Math.round(parseFloat(u[1])) + " Mb/s";
                    root.speedState = "done";
                } else {
                    root.speedState = "fail";
                }
            }
        }
    }

    Process {
        id: connProc
        stdinEnabled: true
        stdout: StdioCollector {}
        stderr: StdioCollector { id: connErr }
        onStarted: {
            if (root.pendingPw.length)
                write(root.pendingPw + "\n");
            root.pendingPw = "";
        }
        onExited: function(exitCode) {
            root.connecting = false;
            if (exitCode === 0) {
                root.needPwSsid = "";
                root.expandedSsid = "";
                root.pwDraft = "";
                root.closeHidden();
                root.connectFailed = false;
                root.connFailReason = "";
                root.refresh();
            } else {
                root.connectFailed = true;
                var err = connErr.text.split("\n").filter(function(l) { return l.trim().length > 0; });
                var last = err.length ? err[err.length - 1].trim() : "";
                root.connFailReason = last.replace(/^Error:\s*/, "").replace(/\.$/, "");
                if (!root.attemptWasKnown && root.attemptSsid.length) {
                    cleanupProc.command = ["nmcli", "connection", "delete", "id", root.attemptSsid];
                    cleanupProc.running = true;
                }
            }
        }
    }

    /**
     * A failed `nmcli dev wifi connect` still leaves a connection profile
     * named after the SSID behind; without deleting it the network would be
     * treated as known on the next click and silently fail forever.
     */
    Process {
        id: cleanupProc
        onExited: root.refresh()
    }

    /**
     * Drops a saved profile on Forget. The list refreshes on exit so the row
     * loses its known/connected state and its lock falls back to dim.
     */
    Process {
        id: forgetProc
        onExited: root.refresh()
    }

    /**
     * Reads one saved profile's PSK on demand. The result is held only as long as
     * the row stays open; an empty result means the profile is open or stores no
     * recoverable secret, surfaced by the row as a plain note.
     */
    Process {
        id: revealAuth
        command: ["pkexec", "/usr/bin/true"]
        onExited: (code) => {
            AuthAgent.pendingLabel = "";
            if (code === 0 && root.revealedSsid.length) {
                revealProc.running = true;
            } else {
                root.hidePassword();
                if (code === 126 || code === 127)
                    Quickshell.execDetached(["notify-send", "-a", "Wi-Fi", "Mot de passe non affiché", "Authentification annulée"]);
            }
        }
    }

    Process {
        id: revealProc
        stdout: StdioCollector {
            onStreamFinished: {
                var pw = this.text.replace(/\n+$/, "");
                if (root.qrMode) {
                    // Le secret ne sert qu'au QR : jamais affiché en clair.
                    root.revealedSsid = "";
                    root.revealedPw = "";
                    root.revealResolved = false;
                    root.qrMode = false;
                    if (pw.length === 0) {
                        Quickshell.execDetached(["notify-send", "-a", "Wi-Fi", "QR code impossible", "Mot de passe de ce réseau introuvable dans NetworkManager"]);
                        root.qrWanted = "";
                        return;
                    }
                    root.runQr(root.qrWanted, pw);
                    return;
                }
                root.revealedPw = pw;
                root.revealResolved = true;
            }
        }
    }

    onNetsChanged: if (active) secRefresh.restart()

    Timer {
        id: secRefresh
        interval: 1200
        onTriggered: if (root.active) secProc.running = true
    }

    /**
     * Keys the network list by SSID so a rescan diffs into the existing rows
     * rather than tearing every delegate down and rebuilding it. Delegates keep
     * their identity across scans, so the inline confirm or password row stays
     * open under the network the user tapped.
     */
    ScriptModel {
        id: netModel
        objectProp: "name"
        values: root.netsSorted
    }

    Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 24 * root.s

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * root.s

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Wi-Fi"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.6 * root.s
            }

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "· " + root.statusText
                color: root.activeNet ? Theme.vermLit : Theme.faint
                font.family: Theme.font
                font.pixelSize: 9.5 * root.s
                font.weight: Font.Medium
                elide: Text.ElideRight
            }
        }

        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12 * root.s

            Item {
                anchors.verticalCenter: parent.verticalCenter
                visible: root.wifiOn
                width: 16 * root.s
                height: 16 * root.s

                GlyphIcon {
                    id: reloadGlyph
                    anchors.fill: parent
                    name: "reboot"
                    color: root.scanning ? Theme.flameGlow : (reloadArea.containsMouse ? Theme.cream : Theme.iconDim)
                    stroke: 1.8

                    RotationAnimator {
                        target: reloadGlyph
                        running: root.scanning
                        from: 0
                        to: 360
                        duration: Motion.ms(1000)
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) reloadGlyph.rotation = 0
                    }
                }

                MouseArea {
                    id: reloadArea
                    anchors.fill: parent
                    anchors.margins: -6 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.scanning ? root.stopScan() : root.startScan()
                }
            }

            LinkToggle {
                s: root.s
                anchors.verticalCenter: parent.verticalCenter
                on: root.wifiOn
                onToggled: {
                    if (typeof Networking !== "undefined" && Networking)
                        Networking.wifiEnabled = !Networking.wifiEnabled;
                }
            }
        }
    }

    Rectangle {
        id: divider
        anchors.top: header.bottom
        anchors.topMargin: 9 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Ui.flat ? "transparent" : Theme.hair
    }

    Item {
        id: listFrame
        anchors.top: divider.bottom
        anchors.topMargin: 8 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.wifiOn ? Math.min(Math.max(netCol.implicitHeight, 26 * root.s), (root.hiddenOpen ? 340 : 280) * root.s) : 0

        Text {
            anchors.centerIn: parent
            visible: root.wifiOn && root.nets.length === 0
            text: "Recherche de réseaux…"
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
        }

        Flickable {
            id: netFlick
            anchors.fill: parent
            contentHeight: netCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: netCol
                width: netFlick.width
                spacing: 2 * root.s

                Repeater {
                    model: netModel

                    Column {
                        id: netItem
                        required property var modelData
                        readonly property string ssid: (modelData && modelData.name) ? modelData.name : ""
                        readonly property bool isActive: modelData ? modelData.connected === true : false
                        readonly property bool secured: root.isSecured(ssid)
                        readonly property bool known: root.knownProfiles[ssid] === true
                        readonly property bool bandsBoth: root.bothBands[ssid] === true
                        readonly property bool expanded: ssid.length > 0 && root.expandedSsid === ssid
                        readonly property bool confirming: expanded && (isActive || known) && root.needPwSsid !== ssid
                        readonly property bool asking: expanded && !confirming
                        width: netCol.width
                        spacing: 2 * root.s

                        function syncPwField() {
                            pwField.text = root.pwDraft;
                            pwField.cursorPosition = pwField.text.length;
                            pwField.forceActiveFocus();
                        }

                        onExpandedChanged: if (asking) Qt.callLater(syncPwField)
                        Component.onCompleted: if (asking) Qt.callLater(syncPwField)

                        Rectangle {
                            width: parent.width
                            height: 30 * root.s
                            radius: 8 * root.s
                            color: netItem.isActive ? Qt.rgba(Theme.verm.r, Theme.verm.g, Theme.verm.b, 0.14)
                                : (rowHover.hovered ? Theme.frameBg : "transparent")

                            HoverHandler { id: rowHover }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.activateNetwork(netItem.modelData)
                            }

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 10 * root.s
                                anchors.right: rowRight.left
                                anchors.rightMargin: 8 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                text: netItem.ssid.length ? netItem.ssid : "Réseau masqué"
                                color: netItem.isActive ? Theme.vermLit : Theme.subtle
                                font.family: Theme.font
                                font.pixelSize: 11.5 * root.s
                                font.weight: netItem.isActive ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                            }

                            Row {
                                id: rowRight
                                anchors.right: parent.right
                                anchors.rightMargin: 10 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 7 * root.s

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: root.connecting && root.attemptSsid === netItem.ssid
                                    width: 4 * root.s
                                    height: 4 * root.s
                                    radius: width / 2
                                    color: Theme.flameGlow

                                    SequentialAnimation on opacity {
                                        running: root.connecting && root.attemptSsid === netItem.ssid
                                        loops: Animation.Infinite
                                        NumberAnimation { from: 0.35; to: 1; duration: Motion.pulse; easing.type: Easing.InOutSine }
                                        NumberAnimation { from: 1; to: 0.35; duration: Motion.pulse; easing.type: Easing.InOutSine }
                                    }
                                }

                                Item {
                                    anchors.verticalCenter: parent.verticalCenter
                                    anchors.verticalCenterOffset: -1.4 * root.s
                                    visible: netItem.secured
                                    width: 14 * root.s
                                    height: 14 * root.s

                                    GlyphIcon {
                                        anchors.fill: parent
                                        name: "lock-outline"
                                        color: netItem.isActive ? Theme.vermLit : Theme.iconDim
                                        stroke: 1.9
                                    }
                                }

                                WifiGlyph {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 15 * root.s
                                    height: 15 * root.s
                                    s: root.s
                                    on: true
                                    level: (netItem.modelData && netItem.modelData.signalStrength) || 0
                                }
                            }
                        }

                        Text {
                            visible: netItem.isActive && root.connDetail.length > 0
                            width: parent.width
                            text: root.connDetail
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 9.5 * root.s
                            font.weight: Font.Medium
                            leftPadding: 10 * root.s
                            bottomPadding: 2 * root.s
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Text {
                            visible: netItem.isActive && root.connQuality.length > 0
                            width: parent.width
                            textFormat: Text.StyledText
                            text: root.connQuality
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 9.5 * root.s
                            font.weight: Font.Medium
                            leftPadding: 10 * root.s
                            bottomPadding: 2 * root.s
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }

                        Text {
                            id: speedLine
                            visible: netItem.isActive
                            width: parent.width
                            text: root.speedState === "running" ? "Test du débit en cours…"
                                : root.speedState === "done" ? root.speedResult + "  ↻"
                                : root.speedState === "fail" ? "Test impossible · réessayer"
                                : "Tester le débit"
                            color: speedArea.containsMouse ? Theme.cream : (root.speedState === "done" ? Theme.flameCore : Theme.faint)
                            font.family: Theme.font
                            font.pixelSize: 9.5 * root.s
                            font.weight: Font.Medium
                            leftPadding: 10 * root.s
                            bottomPadding: 2 * root.s
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            MouseArea {
                                id: speedArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.runSpeedTest()
                            }
                        }

                        Row {
                            id: confirmBtns
                            visible: netItem.confirming
                            width: parent.width - 20 * root.s
                            x: 10 * root.s
                            height: 30 * root.s
                            spacing: 6 * root.s
                            readonly property int nBtns: netItem.known ? 3 : 2
                            // Le bouton principal (« Déconnecter ») prend plus de place que les deux autres.
                            readonly property real avail: width - (nBtns - 1) * spacing
                            readonly property real bwMain: Math.floor(avail * (nBtns === 3 ? 0.42 : 0.55))
                            readonly property real bw: Math.floor((avail - bwMain) / (nBtns - 1))

                            Rectangle {
                                id: primaryBtn
                                anchors.verticalCenter: parent.verticalCenter
                                width: confirmBtns.bwMain
                                height: 24 * root.s
                                radius: height / 2
                                color: primaryArea.containsMouse ? Ui.tileOnHover : Ui.tileOn
                                border.width: 1
                                border.color: Ui.tileOnEdge
                                Text {
                                    anchors.centerIn: parent
                                    width: parent.width - 12 * root.s
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: netItem.isActive ? "Déconnecter" : "Connecter"
                                    color: Ui.tileOnText
                                    font.family: Theme.font
                                    font.pixelSize: 10 * root.s
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    id: primaryArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: netItem.isActive
                                        ? root.disconnectNetwork(netItem.modelData)
                                        : root.connectKnown(netItem.modelData)
                                }
                            }

                            Rectangle {
                                id: revealBtn
                                anchors.verticalCenter: parent.verticalCenter
                                visible: netItem.known
                                readonly property bool shown: root.revealedSsid === netItem.ssid
                                width: confirmBtns.bw
                                height: 24 * root.s
                                radius: height / 2
                                color: revealArea.containsMouse ? Ui.tileOffHover : Ui.tileOff
                                border.width: 1
                                border.color: Ui.tileEdge
                                Text {
                                    anchors.centerIn: parent
                                    width: parent.width - 12 * root.s
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: revealBtn.shown ? "Masquer" : "Afficher"
                                    color: Theme.cream
                                    font.family: Theme.font
                                    font.pixelSize: 10 * root.s
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    id: revealArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.revealPassword(netItem.ssid)
                                }
                            }

                            Rectangle {
                                id: forgetBtn
                                anchors.verticalCenter: parent.verticalCenter
                                width: confirmBtns.bw
                                height: 24 * root.s
                                radius: height / 2
                                color: forgetArea.containsMouse
                                    ? Qt.rgba(Theme.verm.r, Theme.verm.g, Theme.verm.b, 0.2)
                                    : Qt.rgba(Theme.verm.r, Theme.verm.g, Theme.verm.b, 0.12)
                                border.width: 1
                                border.color: Qt.rgba(Theme.vermLit.r, Theme.vermLit.g, Theme.vermLit.b, 0.45)
                                Text {
                                    anchors.centerIn: parent
                                    width: parent.width - 12 * root.s
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: "Oublier"
                                    color: Theme.vermLit
                                    font.family: Theme.font
                                    font.pixelSize: 10 * root.s
                                    font.weight: Font.DemiBold
                                }
                                MouseArea {
                                    id: forgetArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.forgetNetwork(netItem.ssid)
                                }
                            }
                        }

                        Row {
                            id: manageBtns
                            visible: netItem.confirming && netItem.known
                            width: parent.width - 20 * root.s
                            x: 10 * root.s
                            height: 28 * root.s
                            spacing: 6 * root.s
                            readonly property int nBtns: netItem.bandsBoth ? 4 : 3
                            readonly property real bw: Math.floor((width - (nBtns - 1) * spacing) / nBtns)

                            ActChip {
                                anchors.verticalCenter: parent.verticalCenter
                                s: root.s
                                width: manageBtns.bw
                                label: "QR code"
                                tip: "Partager ce Wi-Fi par QR code"
                                on: root.qrSsid === netItem.ssid
                                onClicked: root.toggleQr(netItem.ssid)
                            }
                            ActChip {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: netItem.bandsBoth
                                s: root.s
                                width: manageBtns.bw
                                label: root.bandLabel(root.profBand)
                                tip: "Bande : auto, 5 GHz ou 2,4 GHz (clique pour changer)"
                                on: root.profBand !== ""
                                onClicked: root.cycleBand(netItem.ssid, netItem.isActive)
                            }
                            ActChip {
                                anchors.verticalCenter: parent.verticalCenter
                                s: root.s
                                width: manageBtns.bw
                                label: "Priorité"
                                tip: "Choisi en premier quand plusieurs réseaux connus sont à portée"
                                on: root.profPrio > 0
                                onClicked: root.togglePriority(netItem.ssid)
                            }
                            ActChip {
                                anchors.verticalCenter: parent.verticalCenter
                                s: root.s
                                width: manageBtns.bw
                                label: "Auto"
                                tip: "Se reconnecter automatiquement"
                                on: root.profAuto
                                onClicked: root.toggleAuto(netItem.ssid)
                            }
                        }

                        Item {
                            readonly property bool shown: netItem.confirming && root.qrSsid === netItem.ssid && root.qrPath.length > 0
                            visible: shown
                            width: parent.width
                            height: shown ? 252 * root.s : 0

                            Rectangle {
                                id: qrPlate
                                anchors.horizontalCenter: parent.horizontalCenter
                                y: 4 * root.s
                                width: 220 * root.s
                                height: width
                                radius: 16 * root.s
                                color: "#ffffff"
                                Image {
                                    anchors.fill: parent
                                    anchors.margins: 8 * root.s
                                    source: root.qrPath.length ? "file://" + root.qrPath : ""
                                    sourceSize: Qt.size(660, 660)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                }
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.hideQr()
                                }
                            }
                            Text {
                                anchors.top: qrPlate.bottom
                                anchors.topMargin: 5 * root.s
                                anchors.horizontalCenter: parent.horizontalCenter
                                text: "Scanne avec l'appareil photo du téléphone · clic sur le code pour le fermer"
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 9.5 * root.s
                            }
                        }

                        Item {
                            readonly property bool shown: netItem.confirming && !root.qrMode && root.revealedSsid === netItem.ssid
                            visible: shown
                            width: parent.width
                            height: shown ? 24 * root.s : 0

                            Text {
                                id: revealCaption
                                anchors.left: parent.left
                                anchors.leftMargin: 10 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                text: "MOT DE PASSE"
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 9 * root.s
                                font.weight: Font.Medium
                                font.capitalization: Font.AllUppercase
                                font.letterSpacing: 1 * root.s
                            }

                            Text {
                                visible: root.revealResolved && root.revealedPw.length === 0
                                anchors.right: parent.right
                                anchors.rightMargin: 10 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                text: "aucun mot de passe enregistré"
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 10 * root.s
                                font.weight: Font.Medium
                            }

                            TextEdit {
                                visible: root.revealedPw.length > 0
                                anchors.left: revealCaption.right
                                anchors.leftMargin: 10 * root.s
                                anchors.right: parent.right
                                anchors.rightMargin: 10 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                horizontalAlignment: TextEdit.AlignRight
                                readOnly: true
                                selectByMouse: true
                                selectionColor: Theme.verm
                                wrapMode: TextEdit.NoWrap
                                clip: true
                                text: root.revealedSsid === netItem.ssid ? root.revealedPw : ""
                                color: Theme.flameCore
                                font.family: Theme.font
                                font.pixelSize: 11.5 * root.s
                                font.weight: Font.Medium
                            }
                        }

                        Item {
                            visible: netItem.asking
                            width: parent.width
                            height: 40 * root.s

                            // Champ encadré (avant : texte nu, on ne voyait pas où taper).
                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: 6 * root.s
                                anchors.rightMargin: 6 * root.s
                                anchors.topMargin: 3 * root.s
                                anchors.bottomMargin: 3 * root.s
                                radius: height / 2
                                color: Ui.field
                                border.width: 1
                                border.color: pwField.activeFocus ? Ui.tileOnEdge : Ui.tileEdge
                            }

                            TextField {
                                id: pwField
                                anchors.left: parent.left
                                anchors.leftMargin: 18 * root.s
                                anchors.right: pwRight.left
                                anchors.rightMargin: 8 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                background: null
                                padding: 0
                                color: Theme.cream
                                font.family: Theme.font
                                font.pixelSize: 11.5 * root.s
                                echoMode: root.pwVisible ? TextInput.Normal : TextInput.Password
                                placeholderText: "Mot de passe"
                                placeholderTextColor: Theme.faint
                                selectByMouse: true
                                selectionColor: Theme.verm
                                onTextEdited: root.pwDraft = text
                                onAccepted: root.connectWithPassword(netItem.ssid, text)
                            }

                            Row {
                                id: pwRight
                                anchors.right: parent.right
                                anchors.rightMargin: 16 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 7 * root.s

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: root.connecting && netItem.asking
                                    width: 4 * root.s
                                    height: 4 * root.s
                                    radius: width / 2
                                    color: Theme.flameGlow

                                    SequentialAnimation on opacity {
                                        running: root.connecting && netItem.asking
                                        loops: Animation.Infinite
                                        NumberAnimation { from: 0.35; to: 1; duration: Motion.pulse; easing.type: Easing.InOutSine }
                                        NumberAnimation { from: 1; to: 0.35; duration: Motion.pulse; easing.type: Easing.InOutSine }
                                    }
                                }

                                // Afficher / masquer ce qui est tapé (repasse en masqué à chaque saisie)
                                GlyphIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 13 * root.s
                                    height: 13 * root.s
                                    name: root.pwVisible ? "eye-off" : "eye"
                                    color: eyeArea.containsMouse ? Theme.cream : Theme.iconDim
                                    stroke: 1.8

                                    MouseArea {
                                        id: eyeArea
                                        anchors.fill: parent
                                        anchors.margins: -6 * root.s
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.pwVisible = !root.pwVisible;
                                            pwField.forceActiveFocus();
                                        }
                                    }
                                    Tooltip {
                                        s: root.s
                                        placement: "below"
                                        title: root.pwVisible ? "Masquer le mot de passe" : "Afficher le mot de passe"
                                        show: eyeArea.containsMouse
                                    }
                                }

                                GlyphIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 14 * root.s
                                    height: 14 * root.s
                                    name: "return"
                                    color: enterArea.containsMouse ? Theme.cream : Theme.vermLit
                                    stroke: 1.8

                                    MouseArea {
                                        id: enterArea
                                        anchors.fill: parent
                                        anchors.margins: -6 * root.s
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.connectWithPassword(netItem.ssid, pwField.text)
                                    }
                                }
                            }
                        }

                        Text {
                            visible: netItem.asking && root.connectFailed
                            width: parent.width
                            text: "Échec de connexion" + (root.connFailReason.length ? " · " + root.connFailReason : "")
                            color: Theme.vermLit
                            font.family: Theme.font
                            font.pixelSize: 9.5 * root.s
                            leftPadding: 10 * root.s
                            wrapMode: Text.WordWrap
                            rightPadding: 10 * root.s
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                    }
                }

                Column {
                    id: hiddenBlock
                    width: netCol.width
                    spacing: 4 * root.s

                    Rectangle {
                        width: parent.width
                        height: 30 * root.s
                        radius: 8 * root.s
                        color: hiddenHover.hovered ? Theme.frameBg : "transparent"

                        HoverHandler { id: hiddenHover }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.toggleHidden()
                        }
                        GlyphIcon {
                            anchors.left: parent.left
                            anchors.leftMargin: 10 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            width: 12 * root.s
                            height: 12 * root.s
                            name: "plus"
                            color: root.hiddenOpen ? Theme.vermLit : Theme.iconDim
                            stroke: 1.9
                        }
                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 30 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Réseau masqué"
                            color: root.hiddenOpen ? Theme.vermLit : Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 11 * root.s
                            font.weight: Font.Medium
                        }
                    }

                    Column {
                        visible: root.hiddenOpen
                        width: parent.width
                        spacing: 4 * root.s

                        BoxField {
                            id: hidSsid
                            width: parent.width
                            s: root.s
                            placeholder: "Nom du réseau (SSID)"
                            onAccepted: hidPw.focusField()
                        }
                        BoxField {
                            id: hidPw
                            width: parent.width
                            s: root.s
                            secret: true
                            placeholder: "Mot de passe (vide si réseau ouvert)"
                            onAccepted: root.connectHidden()
                        }
                        Text {
                            visible: root.connectFailed && root.hiddenOpen
                            width: parent.width
                            text: "Échec de connexion" + (root.connFailReason.length ? " · " + root.connFailReason : "")
                            color: Theme.vermLit
                            font.family: Theme.font
                            font.pixelSize: 9.5 * root.s
                            leftPadding: 10 * root.s
                            rightPadding: 10 * root.s
                            wrapMode: Text.WordWrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                        }
                        Row {
                            x: 10 * root.s
                            width: parent.width - 20 * root.s
                            height: 28 * root.s
                            spacing: 6 * root.s
                            ActChip {
                                anchors.verticalCenter: parent.verticalCenter
                                s: root.s
                                width: Math.floor((parent.width - parent.spacing) * 0.6)
                                on: true
                                label: root.connecting ? "Connexion…" : "Connecter"
                                onClicked: root.connectHidden()
                            }
                            ActChip {
                                anchors.verticalCenter: parent.verticalCenter
                                s: root.s
                                width: Math.floor((parent.width - parent.spacing) * 0.4)
                                label: "Annuler"
                                onClicked: root.closeHidden()
                            }
                        }
                    }
                }
            }
        }

        WheelScroller {
            anchors.fill: parent
            s: root.s
            flick: netFlick
        }
    }

}
