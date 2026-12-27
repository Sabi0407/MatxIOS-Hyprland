pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import Quickshell.Bluetooth
import "../Singletons"
import "../components"

/**
 * Page Bluetooth, au dessin de Super+Y : une case par appareil, celles des appareils connectés en couleur. Un appareil connu ouvre ses
 * actions dans sa case ; un nouveau se jumelle au clic (bluetoothctl : jumeler, faire confiance, connecter). La recherche démarre à
 * l'ouverture et s'arrête seule au bout de 25 s.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true

    readonly property var adapter: (typeof Bluetooth !== "undefined" && Bluetooth) ? Bluetooth.defaultAdapter : null
    readonly property var devices: (typeof Bluetooth !== "undefined" && Bluetooth && Bluetooth.devices) ? Bluetooth.devices.values : []

    /**
     * BlueZ hands the cache out in arbitrary order; sort connected first,
     * then paired, then named devices, nameless MACs last so a discovery scan
     * doesn't churn the useful rows around.
     */
    readonly property var devicesSorted: devices.slice().sort(function(a, b) {
        function rank(d) {
            if (!d) return 3;
            if (d.connected) return 0;
            if (d.paired) return 1;
            return (d.name && d.name.length) ? 2 : 3;
        }
        var r = rank(a) - rank(b);
        if (r !== 0) return r;
        return String((a && a.name) || "").localeCompare(String((b && b.name) || ""));
    })
    readonly property bool discovering: adapter ? adapter.discovering === true : false
    readonly property bool enabledNow: adapter ? adapter.enabled === true : false

    property string pairingAddress: ""
    property string failedAddress: ""

    /**
     * Address of the known device whose case is open on its two actions
     * (disconnect or connect, plus forget).
     */
    property string expandedAddress: ""

    implicitHeight: listFrame.y + listFrame.height

    /** Une case vient de s'agrandir : la faire défiler en entier dans la liste. */
    function reveal(item) {
        Qt.callLater(function() {
            const over = item.y + item.height - devFlick.contentY - devFlick.height;
            if (over > 0) devFlick.contentY += over;
        });
    }

    /**
     * Maps the BlueZ device-class icon name onto a baked glyph: audio gear reads
     * as a speaker, input devices as their shape, displays and computers as a
     * monitor, players as a note; anything unknown falls back to bluetooth.
     */
    function iconFor(d) {
        var ic = (d && d.icon) ? String(d.icon) : "";
        if (ic.indexOf("audio-") === 0 || ic === "audio-card") return "speaker";
        if (ic === "input-mouse") return "mouse";
        if (ic === "input-keyboard") return "keyboard";
        if (ic === "input-gaming") return "gamepad";
        if (ic === "video-display" || ic === "computer") return "monitor";
        if (ic === "multimedia-player") return "music";
        return "bluetooth";
    }

    /** État en clair, sous le nom de l'appareil. */
    function stateText(d) {
        if (d && typeof BluetoothDeviceState !== "undefined") {
            if (d.state === BluetoothDeviceState.Connecting) return "Connexion…";
            if (d.state === BluetoothDeviceState.Disconnecting) return "Déconnexion…";
        }
        return d && d.connected ? "Connecté" : d && d.paired ? "Jumelé" : "À proximité";
    }

    function batteryLevel(d) {
        if (!d || d.battery === undefined || d.battery === null) return -1;
        var b = d.battery;
        if (b <= 0) return -1;
        if (b <= 1) b = b * 100;
        return Math.round(b);
    }

    /**
     * Click dispatch for a device row. A connected or paired device toggles
     * the inline confirm row rather than acting at once; an unpaired device
     * runs the bluetoothctl pair-trust-connect flow.
     */
    function activateDevice(d) {
        if (!d)
            return;
        if (d.connected || d.paired) {
            var addr = d.address || "";
            expandedAddress = (addr.length && expandedAddress === addr) ? "" : addr;
            return;
        }
        pairDevice(d);
    }

    function connectDevice(d) {
        expandedAddress = "";
        if (d && typeof d.connect === "function")
            d.connect();
    }

    function disconnectDevice(d) {
        expandedAddress = "";
        if (d && typeof d.disconnect === "function")
            d.disconnect();
    }

    /**
     * Unpairs through the Quickshell device object, the same layer the
     * connect and disconnect calls use; BlueZ drops the bond and the row
     * falls back to its Pair chip.
     */
    function forgetDevice(d) {
        expandedAddress = "";
        if (d && typeof d.forget === "function")
            d.forget();
    }

    /**
     * Turns the adapter on or off. BlueZ rejects the enable call outright while
     * RFKILL soft-blocks the controller (the off-blocked state), so first drop
     * the rfkill block and only then ask BlueZ to power on.
     */
    function toggleAdapter() {
        if (!root.adapter)
            return;
        if (root.adapter.enabled) {
            root.adapter.enabled = false;
            return;
        }
        if (typeof BluetoothAdapterState !== "undefined"
                && root.adapter.state === BluetoothAdapterState.Blocked) {
            rfkillProc.command = ["rfkill", "unblock", "bluetooth"];
            rfkillProc.running = true;
        } else {
            root.adapter.enabled = true;
        }
    }

    Process {
        id: rfkillProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: function() {
            root.adapter.enabled = true;
        }
    }

    function pairDevice(d) {
        if (!d || !d.address || pairProc.running)
            return;
        pairingAddress = d.address;
        failedAddress = "";
        pairProc.command = ["sh", "-c",
            'timeout 30 bluetoothctl pair "$1" && bluetoothctl trust "$1" && timeout 30 bluetoothctl connect "$1"',
            "sh", d.address];
        pairProc.running = true;
    }

    onActiveChanged: {
        if (active) {
            if (adapter && adapter.enabled) {
                adapter.discovering = true;
                scanTimer.restart();
            }
        } else {
            scanTimer.stop();
            expandedAddress = "";
            if (adapter && adapter.discovering)
                adapter.discovering = false;
        }
    }

    Timer {
        id: scanTimer
        interval: 25000
        repeat: false
        onTriggered: if (root.adapter) root.adapter.discovering = false
    }

    Timer {
        id: failTimer
        interval: 4000
        repeat: false
        onTriggered: root.failedAddress = ""
    }

    Process {
        id: pairProc
        stdout: StdioCollector {}
        stderr: StdioCollector {}
        onExited: function(exitCode) {
            var addr = root.pairingAddress;
            root.pairingAddress = "";
            if (exitCode !== 0) {
                root.failedAddress = addr;
                failTimer.restart();
            }
        }
    }

    PageHead {
        id: head
        anchors.top: parent.top
        s: root.s
        height: 26 * root.s
        title: "BLUETOOTH"
        back: root.inCard
        onBacked: root.requestBack()
        info: root.enabledNow ? "" : "Désactivé"

        PageRefresh {
            s: root.s
            anchors.verticalCenter: parent.verticalCenter
            visible: root.enabledNow
            busy: root.discovering
            onClicked: {
                root.adapter.discovering = !root.adapter.discovering;
                if (root.adapter.discovering)
                    scanTimer.restart();
                else
                    scanTimer.stop();
            }
        }
        LinkToggle {
            s: root.s
            anchors.verticalCenter: parent.verticalCenter
            on: root.enabledNow
            onToggled: root.toggleAdapter()
        }
    }

    Item {
        id: listFrame
        visible: height > 0
        anchors.top: head.bottom
        anchors.topMargin: root.enabledNow ? 8 * root.s : 0
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.enabledNow ? Math.min(devCol.implicitHeight, 304 * root.s) : 0

        Flickable {
            id: devFlick
            anchors.fill: parent
            contentHeight: devCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: devCol
                width: devFlick.width
                spacing: 6 * root.s

                Case {
                    visible: root.enabledNow && root.devices.length === 0
                    s: root.s
                    width: parent.width
                    height: 40 * root.s
                    radius: 14 * root.s

                    Text {
                        anchors.centerIn: parent
                        text: root.discovering ? "Recherche…" : "Aucun appareil trouvé"
                        color: Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 11 * root.s
                        font.weight: Font.Medium
                    }
                }

                Repeater {
                    model: root.devicesSorted

                    /** Un appareil. Connecté : case d'accent. Connu : un clic agrandit la case et montre ses deux actions. Nouveau : un clic
                     *  le jumelle. */
                    Case {
                        id: devItem
                        required property var modelData
                        readonly property bool isConnected: modelData ? modelData.connected === true : false
                        readonly property bool isPaired: modelData ? modelData.paired === true : false
                        readonly property bool isNew: !isConnected && !isPaired
                        readonly property string addr: (modelData && modelData.address) ? modelData.address : ""
                        readonly property bool pairing: addr.length > 0 && root.pairingAddress === addr
                        readonly property bool failed: addr.length > 0 && root.failedAddress === addr
                        readonly property bool busy: (modelData && typeof BluetoothDeviceState !== "undefined")
                            ? (modelData.state === BluetoothDeviceState.Connecting
                                || modelData.state === BluetoothDeviceState.Disconnecting)
                            : false
                        readonly property bool confirming: addr.length > 0 && root.expandedAddress === addr
                        readonly property int battery: root.batteryLevel(modelData)

                        s: root.s
                        width: devCol.width
                        height: devBody.implicitHeight
                        radius: 14 * root.s
                        lit: devItem.isConnected
                        clickable: !devItem.confirming
                        onClicked: root.activateDevice(devItem.modelData)
                        onHeightChanged: if (confirming) root.reveal(devItem)

                        Column {
                            id: devBody
                            width: parent.width

                            Item {
                                width: parent.width
                                height: 48 * root.s

                                MouseArea {
                                    anchors.fill: parent
                                    enabled: devItem.confirming
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.activateDevice(devItem.modelData)
                                }
                                GlyphIcon {
                                    id: devIcon
                                    anchors.left: parent.left
                                    anchors.leftMargin: 14 * root.s
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 18 * root.s
                                    height: 18 * root.s
                                    name: root.iconFor(devItem.modelData)
                                    color: devItem.isNew ? Theme.subtle : Theme.cream
                                    stroke: 1.7
                                }
                                Column {
                                    anchors.left: devIcon.right
                                    anchors.leftMargin: 12 * root.s
                                    anchors.right: devRight.left
                                    anchors.rightMargin: 8 * root.s
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 2 * root.s

                                    Text {
                                        width: parent.width
                                        text: devItem.modelData ? (devItem.modelData.deviceName || devItem.modelData.name || "Inconnu") : "Inconnu"
                                        color: Theme.cream
                                        font.family: Theme.font
                                        font.pixelSize: 11.5 * root.s
                                        font.weight: Font.DemiBold
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        width: parent.width
                                        text: devItem.failed ? "Échec du jumelage"
                                            : devItem.pairing ? "Jumelage…"
                                            : root.stateText(devItem.modelData)
                                        color: devItem.failed ? Theme.stateBad : devItem.lit ? Qt.alpha(Theme.cream, 0.85) : Theme.subtle
                                        font.family: Theme.font
                                        font.pixelSize: 10 * root.s
                                        font.weight: Font.Medium
                                        elide: Text.ElideRight
                                    }
                                }
                                Row {
                                    id: devRight
                                    anchors.right: parent.right
                                    anchors.rightMargin: 14 * root.s
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 8 * root.s

                                    Pulse {
                                        anchors.verticalCenter: parent.verticalCenter
                                        s: root.s
                                        running: devItem.pairing || devItem.busy
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: devItem.isConnected && devItem.battery >= 0
                                        text: devItem.battery + " %"
                                        color: devItem.battery <= 20 ? Theme.stateBad : Theme.cream
                                        font.family: Theme.font
                                        font.pixelSize: 11.5 * root.s
                                        font.weight: Font.DemiBold
                                        font.features: { "tnum": 1 }
                                    }
                                    Text {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: devItem.isNew && !devItem.pairing
                                        text: "Jumeler"
                                        color: devItem.hot ? Theme.cream : Theme.vermLit
                                        font.family: Theme.font
                                        font.pixelSize: 10.5 * root.s
                                        font.weight: Font.DemiBold
                                    }
                                    GlyphIcon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        visible: !devItem.isNew
                                        width: 12 * root.s
                                        height: 12 * root.s
                                        name: "chevron-down"
                                        color: devItem.lit || devItem.hot ? Theme.cream : Theme.subtle
                                        stroke: 1.9
                                        rotation: devItem.confirming ? 180 : 0
                                        Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                                    }
                                }
                            }

                            Row {
                                visible: devItem.confirming
                                x: 8 * root.s
                                spacing: 6 * root.s
                                bottomPadding: 8 * root.s

                                CaseBouton {
                                    s: root.s
                                    width: (devItem.width - 22 * root.s) / 2
                                    label: devItem.isConnected ? "Déconnecter" : "Connecter"
                                    onClicked: devItem.isConnected ? root.disconnectDevice(devItem.modelData) : root.connectDevice(devItem.modelData)
                                }
                                CaseBouton {
                                    s: root.s
                                    width: (devItem.width - 22 * root.s) / 2
                                    label: "Oublier"
                                    onClicked: root.forgetDevice(devItem.modelData)
                                }
                            }
                        }
                    }
                }
            }
        }

        WheelScroller {
            anchors.fill: parent
            s: root.s
            flick: devFlick
        }
    }
}
