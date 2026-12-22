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
 * connects through `nmcli dev wifi connect`. The connected row only shows
 * IP, signal and latency : everything else (password, QR code, band, priority,
 * speed test, forget) lives in Réglages › Réseau. Standalone root surface, so Escape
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

    /** Pastille d'action (réseau masqué). */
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
    readonly property string connQuality: connSignal > 0
        ? "<font color='" + sigColor.toString() + "'>" + sigWord + "</font>"
            + (connPing.length ? " · " + connPing : "")
        : ""

    /** Connexion à un réseau masqué (SSID saisi à la main). */
    property bool hiddenOpen: false

    /** Ligne sous le réseau connecté : adresse IPv4 · signal · latence. */
    property string connIp: ""
    readonly property string connLine: [connIp, connQuality].filter(function(x) { return x.length > 0; }).join(" · ")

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
     * Click dispatch for a network row. The connected network opens Réglages ›
     * Réseau (all its actions live there) ; a saved network connects at once ;
     * an open unknown network connects directly ; an unknown secured network
     * (or a saved one whose password was refused) expands the password row.
     */
    function activateNetwork(net) {
        if (!net)
            return;
        var ssid = net.name || "";
        if (net.connected) {
            openSettings();
            return;
        }
        if (expandedSsid === ssid && ssid.length) {
            expandedSsid = "";
            return;
        }
        if (knownProfiles[ssid] === true && needPwSsid !== ssid) {
            connectKnown(net);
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

    function openSettings() {
        Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island",
            "ipc", "call", "dynamique-island", "settingsPage", "reseau/wifi"]);
        root.requestClose();
    }

    /**
     * Connects a saved profile from its row. Known profiles connect by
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
            closeHidden();
            connecting = false;
            connSpinTimer.stop();
            connectFailed = false;
            needPwSsid = "";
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
        if (expandedSsid.length)
            hiddenOpen = false;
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
     * Connected-network detail: signal of the ACTIVE nmcli row plus the
     * interface IPv4, marker-prefixed so a missing half can't shift the parse.
     */
    Process {
        id: detailProc
        command: ["sh", "-c",
            "LC_ALL=C nmcli -t -f ACTIVE,SIGNAL dev wifi list --rescan no | awk -F: '$1==\"yes\"{print \"SG \" $2; exit}'; "
            + "ip -4 -o addr show dev \"$1\" scope global | awk '{split($4,a,\"/\"); print \"IP \" a[1]; exit}'",
            "sh", root.wifiIface]
        stdout: StdioCollector {
            onStreamFinished: {
                var ip = "";
                var sg = 0;
                var lines = this.text.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    if (lines[i].indexOf("IP ") === 0)
                        ip = lines[i].slice(3).trim();
                    else if (lines[i].indexOf("SG ") === 0)
                        sg = parseInt(lines[i].slice(3)) || 0;
                }
                root.connSignal = sg;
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
                font.pixelSize: 10 * root.s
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
                        readonly property bool asking: ssid.length > 0 && root.expandedSsid === ssid && !isActive
                        width: netCol.width
                        spacing: 2 * root.s

                        function syncPwField() {
                            pwField.text = root.pwDraft;
                            pwField.cursorPosition = pwField.text.length;
                            pwField.forceActiveFocus();
                        }

                        onAskingChanged: if (asking) Qt.callLater(syncPwField)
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
                            visible: netItem.isActive && root.connLine.length > 0
                            width: parent.width
                            textFormat: Text.StyledText
                            text: root.connLine
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 10 * root.s
                            font.weight: Font.Medium
                            leftPadding: 10 * root.s
                            bottomPadding: 2 * root.s
                            elide: Text.ElideRight
                            maximumLineCount: 1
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
                            font.pixelSize: 10 * root.s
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
                            font.pixelSize: 10 * root.s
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
