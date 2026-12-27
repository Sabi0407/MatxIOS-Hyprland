pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import "../Singletons"
import "../components"

/**
 * Page Wi-Fi, au dessin de Super+Y : une case par réseau, celle du réseau connecté en couleur (adresse, signal, latence), puis
 * « Réseau masqué ». Un réseau enregistré se connecte au clic ; un réseau inconnu et protégé demande son mot de passe dans sa case
 * (nmcli --ask). Le reste (QR code, bande, priorité, oubli…) est dans Réglages › Réseau, ouvert par la case du réseau connecté.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true

    property var barWindow

    readonly property var devices: (typeof Networking !== "undefined" && Networking && Networking.devices) ? Networking.devices.values : []
    readonly property var wifiDev: devices.find(function(d) { return d && d.type === DeviceType.Wifi }) || null
    readonly property string wifiIface: wifiDev ? (wifiDev.name || "wlan0") : "wlan0"
    readonly property bool wifiOn: (typeof Networking !== "undefined" && Networking) ? Networking.wifiEnabled : false
    readonly property var nets: (wifiDev && wifiDev.networks) ? wifiDev.networks.values : []
    /** Réseau connecté en tête, puis du plus fort au plus faible. */
    readonly property var netsSorted: nets.slice().sort(function(a, b) {
        if (a && b && a.connected !== b.connected) return a.connected ? -1 : 1;
        return ((b ? b.signalStrength : 0) || 0) - ((a ? a.signalStrength : 0) || 0)
    })
    readonly property var activeNet: nets.find(function(n) { return n && n.connected }) || null

    property string expandedSsid: ""
    property bool connecting: false
    property bool connectFailed: false
    property string connFailReason: ""
    property bool scanning: false

    /** Qualité du lien connecté : signal en mots (module réseau natif), latence vers la passerelle, VPN actif. */
    readonly property int connSignal: activeNet ? Math.round((activeNet.signalStrength || 0) * 100) : 0
    property string connPing: ""
    readonly property string sigWord: connSignal >= 75 ? "Excellent" : connSignal >= 55 ? "Bon" : connSignal >= 35 ? "Moyen" : "Faible"
    readonly property string connQuality: connSignal > 0 ? sigWord + (connPing.length ? " · " + connPing : "") : ""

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

    /** Une case vient de s'agrandir : la faire défiler en entier dans la liste. */
    function reveal(item) {
        Qt.callLater(function() {
            const over = item.y + item.height - netFlick.contentY - netFlick.height;
            if (over > 0) netFlick.contentY += over;
        });
    }

    /** Sécurité et réseaux enregistrés : lus dans le module réseau natif (24/12/2026 ; avant : deux nmcli à chaque
     *  ouverture, et un de plus après chaque balayage). */
    function netOf(ssid) { return root.nets.find(function(n) { return n && n.name === ssid; }) || null; }
    function isSecured(ssid) { var n = netOf(ssid); return !!n && n.security !== WifiSecurityType.Open; }
    function isKnown(ssid) { var n = netOf(ssid); return !!n && n.known === true; }

    function refresh() {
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
        if (isKnown(ssid) && needPwSsid !== ssid) {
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
        IleBus.call("settingsPage", ["reseau/wifi"]);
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
            Qt.callLater(function() { hidSsid.input.forceActiveFocus(); });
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
        attemptWasKnown = isKnown(ssid);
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
        attemptWasKnown = isKnown(ssid);
        pendingPw = pw;
        connProc.command = ["nmcli", "--ask", "dev", "wifi", "connect", ssid];
        connProc.running = true;
    }

    /**
     * Reload pulse: forces a fresh nmcli rescan and spins the control for up to
     * 10s. The device scanner already runs while the surface is open, so the
     * list never empties; this only refreshes results and drives the spinner.
     */
    /** À l'ouverture : la roue seulement, le balayage du module natif tourne déjà ; bouton « Actualiser » (force) :
     *  vrai nouveau balayage par nmcli. */
    function startScan(force) {
        if (!wifiOn)
            return;
        scanning = true;
        if (force)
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
            startScan(false);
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


    /** Adresse IPv4 de l'interface (le signal vient du module réseau natif ; avant : nmcli + awk + ip à chaque tour). */
    Process {
        id: detailProc
        command: ["ip", "-4", "-o", "addr", "show", "dev", root.wifiIface, "scope", "global"]
        stdout: StdioCollector {
            onStreamFinished: {
                var m = /\binet\s+([0-9.]+)\//.exec(this.text);
                root.connIp = m ? m[1] : "";
            }
        }
    }

    /** Latence vers la passerelle (3 ping rapides) et pertes : à l'ouverture puis toutes les 30 s (24/12/2026 ; avant : 6 s). */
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
        interval: 30000
        repeat: true
        triggeredOnStart: true
        running: root.active && root.activeNet !== null
        onTriggered: if (!pingProc.running) pingProc.running = true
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

    PageHead {
        id: head
        anchors.top: parent.top
        s: root.s
        height: 26 * root.s
        title: "WI-FI"
        back: root.inCard
        onBacked: root.requestBack()
        info: !root.wifiOn ? "Désactivé" : (root.activeNet ? "" : "Non connecté")

        PageRefresh {
            s: root.s
            anchors.verticalCenter: parent.verticalCenter
            visible: root.wifiOn
            busy: root.scanning
            onClicked: root.scanning ? root.stopScan() : root.startScan(true)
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

    /** Message d'échec, sous le champ qui l'a provoqué. */
    component FailText: Text {
        width: parent ? parent.width : 0
        leftPadding: 14 * root.s
        rightPadding: 14 * root.s
        text: "Échec de connexion" + (root.connFailReason.length ? " · " + root.connFailReason : "")
        color: Theme.stateBad
        font.family: Theme.font
        font.pixelSize: 10 * root.s
        font.weight: Font.Medium
        wrapMode: Text.WordWrap
        maximumLineCount: 2
        elide: Text.ElideRight
    }

    Item {
        id: listFrame
        visible: height > 0
        anchors.top: head.bottom
        anchors.topMargin: root.wifiOn ? 8 * root.s : 0
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.wifiOn ? Math.min(netCol.implicitHeight, (root.hiddenOpen || root.expandedSsid.length ? 360 : 304) * root.s) : 0

        Flickable {
            id: netFlick
            anchors.fill: parent
            contentHeight: netCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: netCol
                width: netFlick.width
                spacing: 6 * root.s

                Case {
                    visible: root.wifiOn && root.nets.length === 0
                    s: root.s
                    width: parent.width
                    height: 40 * root.s
                    radius: 14 * root.s

                    Text {
                        anchors.centerIn: parent
                        text: "Recherche de réseaux…"
                        color: Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 11 * root.s
                        font.weight: Font.Medium
                    }
                }

                Repeater {
                    model: netModel

                    /** Un réseau. Connecté : case d'accent avec adresse, signal et latence, un clic ouvre Réglages › Réseau. Mot de passe
                     *  demandé : la case s'agrandit et montre le champ. */
                    Case {
                        id: netItem
                        required property var modelData
                        readonly property string ssid: (modelData && modelData.name) ? modelData.name : ""
                        readonly property bool isActive: modelData ? modelData.connected === true : false
                        readonly property bool secured: root.isSecured(ssid)
                        readonly property bool asking: ssid.length > 0 && root.expandedSsid === ssid && !isActive

                        s: root.s
                        width: netCol.width
                        height: netBody.implicitHeight
                        radius: 14 * root.s
                        lit: netItem.isActive
                        // Ouverte, seule la ligne du nom la referme : un clic à côté du champ ne perd pas la saisie.
                        clickable: !netItem.asking
                        onClicked: root.activateNetwork(netItem.modelData)

                        function syncPwField() {
                            pwField.text = root.pwDraft;
                            pwField.input.cursorPosition = pwField.text.length;
                            pwField.input.forceActiveFocus();
                            root.reveal(netItem);
                        }
                        onAskingChanged: if (asking) Qt.callLater(syncPwField)
                        Component.onCompleted: if (asking) Qt.callLater(syncPwField)

                        Column {
                            id: netBody
                            width: parent.width

                            Item {
                                width: parent.width
                                height: (netItem.isActive && root.connLine.length > 0 ? 52 : 40) * root.s

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: netItem.asking
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.activateNetwork(netItem.modelData)
                                }

                                Column {
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14 * root.s
                                    anchors.right: rowRight.left
                                    anchors.rightMargin: 8 * root.s
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2 * root.s

                                    Text {
                                        width: parent.width
                                        text: netItem.ssid.length ? netItem.ssid : "Réseau masqué"
                                        color: Theme.cream
                                        font.family: Theme.font
                                        font.pixelSize: 11.5 * root.s
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        visible: netItem.isActive && root.connLine.length > 0
                                        width: parent.width
                                        text: root.connLine
                                        color: Qt.alpha(Theme.cream, 0.85)
                                        font.family: Theme.font
                                        font.pixelSize: 10 * root.s
                                        font.weight: Font.Medium
                                        font.features: { "tnum": 1 }
                                        elide: Text.ElideRight
                                    }
                                }

                                Row {
                                    id: rowRight
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14 * root.s
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8 * root.s

                                    Pulse {
                                        anchors.verticalCenter: parent.verticalCenter
                                        s: root.s
                                        running: root.connecting && root.attemptSsid === netItem.ssid
                                    }
                                    GlyphIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: netItem.secured
                                        width: 13 * root.s
                                        height: 13 * root.s
                                        name: "lock"
                                        color: netItem.isActive ? Theme.cream : Theme.subtle
                                        stroke: 1.9
                                    }
                                    WifiGlyph {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: 15 * root.s
                                        height: 15 * root.s
                                        s: root.s
                                        on: true
                                        litColor: Theme.cream
                                        level: (netItem.modelData && netItem.modelData.signalStrength) || 0
                                    }
                                    GlyphIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: netItem.isActive
                                        width: 12 * root.s
                                        height: 12 * root.s
                                        name: "chevron-right"
                                        color: Theme.cream
                                        stroke: 1.9
                                    }
                                }
                            }

                            CaseChamp {
                                id: pwField
                                visible: netItem.asking
                                x: 8 * root.s
                                width: parent.width - 16 * root.s
                                s: root.s
                                secret: !root.pwVisible
                                placeholder: "Mot de passe"
                                onEdited: root.pwDraft = text
                                onAccepted: root.connectWithPassword(netItem.ssid, text)

                                // Afficher / masquer ce qui est tapé (repasse en masqué à chaque saisie)
                                GlyphIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 13 * root.s
                                    height: 13 * root.s
                                    name: root.pwVisible ? "eye-off" : "eye"
                                    color: eyeArea.containsMouse ? Theme.cream : Theme.subtle
                                    stroke: 1.8

                                    MouseArea {
                                        id: eyeArea
                                        anchors.fill: parent
                                        anchors.margins: -5 * root.s
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.pwVisible = !root.pwVisible;
                                            pwField.input.forceActiveFocus();
                                        }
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
                                        anchors.margins: -5 * root.s
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.connectWithPassword(netItem.ssid, pwField.text)
                                    }
                                }
                            }
                            FailText {
                                visible: netItem.asking && root.connectFailed
                                topPadding: 6 * root.s
                                onVisibleChanged: if (visible) root.reveal(netItem)
                            }
                            Item { visible: netItem.asking; width: 1; height: 8 * root.s }
                        }
                    }
                }

                Case {
                    id: hiddenBlock
                    s: root.s
                    width: netCol.width
                    height: hiddenBody.implicitHeight
                    radius: 14 * root.s
                    clickable: !root.hiddenOpen
                    onClicked: root.toggleHidden()

                    Column {
                        id: hiddenBody
                        width: parent.width
                        spacing: 6 * root.s

                        Item {
                            width: parent.width
                            height: 40 * root.s

                            MouseArea {
                                anchors.fill: parent
                                enabled: root.hiddenOpen
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.toggleHidden()
                            }
                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: 14 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Réseau masqué"
                                color: root.hiddenOpen || hiddenBlock.hot ? Theme.cream : Theme.subtle
                                font.family: Theme.font
                                font.pixelSize: 11.5 * root.s
                                font.weight: Font.DemiBold
                            }
                            GlyphIcon {
                                anchors.right: parent.right
                                anchors.rightMargin: 14 * root.s
                                anchors.verticalCenter: parent.verticalCenter
                                width: 13 * root.s
                                height: 13 * root.s
                                name: "plus"
                                color: root.hiddenOpen || hiddenBlock.hot ? Theme.cream : Theme.subtle
                                stroke: 1.9
                                rotation: root.hiddenOpen ? 45 : 0
                                Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                            }
                        }
                        CaseChamp {
                            id: hidSsid
                            visible: root.hiddenOpen
                            x: 8 * root.s
                            width: parent.width - 16 * root.s
                            s: root.s
                            placeholder: "Nom du réseau"
                            onAccepted: hidPw.input.forceActiveFocus()
                        }
                        CaseChamp {
                            id: hidPw
                            visible: root.hiddenOpen
                            x: 8 * root.s
                            width: parent.width - 16 * root.s
                            s: root.s
                            secret: true
                            placeholder: "Mot de passe (vide si réseau ouvert)"
                            onAccepted: root.connectHidden()
                        }
                        FailText { visible: root.hiddenOpen && root.connectFailed }
                        CaseBouton {
                            visible: root.hiddenOpen
                            x: 8 * root.s
                            width: parent.width - 16 * root.s
                            s: root.s
                            main: true
                            dim: root.connecting || hidSsid.text.trim().length === 0
                            label: root.connecting ? "Connexion…" : "Connecter"
                            onClicked: root.connectHidden()
                        }
                        Item { visible: root.hiddenOpen; width: 1; height: 2 * root.s }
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
