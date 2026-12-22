// Réaction au branchement : chargeur, casque filaire et périphérique USB (souris, clavier, manette, téléphone…) s'annoncent un
// instant dans l'île (capsule d'OSD, icône propre à chaque cas). Les clés de stockage ont déjà leur carte, les écrans leur animation
// (Displays.qml) : ils sont laissés de côté. Rien au démarrage ni pendant une présentation ; interrupteur : Réglages › Son.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

Singleton {
    id: root

    /** Pour que shell.qml l'instancie au démarrage. */
    readonly property bool ready: true

    /** Vrai 10 s après le démarrage : les périphériques déjà là ne déclenchent rien. */
    property bool armed: false
    Timer { interval: 10000; running: true; onTriggered: root.armed = true }

    function react(icon, text) {
        if (!root.armed || !Flags.plugReact || Presentation.on) return;
        OsdMsg.icon = icon;
        OsdMsg.text = text;
        OsdMsg.target = "";
        OsdMsg.pulse();
    }

    // ── Chargeur (le temps de laisser l'état se stabiliser : branchement = quelques changements d'état d'affilée)
    readonly property bool ac: Battery.present && (Battery.charging || Battery.full || Battery.state === UPowerDeviceState.PendingCharge)
    property bool _ac: ac
    onAcChanged: acDebounce.restart()
    Timer {
        id: acDebounce
        interval: 700
        onTriggered: {
            if (root.ac === root._ac) return;
            root._ac = root.ac;
            root.react(root.ac ? "battery-charging" : "battery", (root.ac ? "Chargeur branché" : "Sur batterie") + "  ·  " + Battery.pct + " %");
        }
    }

    // ── Casque filaire (le micro se détecte un peu après le jack)
    property bool _jack: Casque.plugged
    Connections {
        target: Casque
        function onPluggedChanged() { jackDebounce.restart(); }
    }
    Timer {
        id: jackDebounce
        interval: 900
        onTriggered: {
            if (Casque.plugged === root._jack) return;
            root._jack = Casque.plugged;
            root.react(Casque.plugged ? "headphones" : "speaker",
                Casque.plugged ? "Casque branché" + (Casque.mic ? "  ·  micro détecté" : "") : "Casque débranché");
        }
    }

    // ── Périphériques USB (udev) : un bloc de propriétés par évènement, terminé par une ligne vide
    property var _blk: ({})
    function usbLine(l) {
        if (l === "") { root.usbEvent(root._blk); root._blk = ({}); return; }
        var i = l.indexOf("=");
        if (i > 0) root._blk[l.slice(0, i)] = l.slice(i + 1);
    }
    function usbEvent(b) {
        if (b.DEVTYPE !== "usb_device" || (b.ACTION !== "add" && b.ACTION !== "remove")) return;
        var itf = b.ID_USB_INTERFACES || "";
        // Stockage (classe 08), concentrateur (09), caméra (0e), Bluetooth/sans fil (e0) : déjà gérés ou internes au PC
        if (/:(08|09|0e|e0)[0-9a-f]{4}:/.test(itf)) return;
        var name = String(b.ID_MODEL_FROM_DATABASE || b.ID_MODEL || "").replace(/_/g, " ").trim();
        if (name === "") return;
        root.react("usb", (b.ACTION === "add" ? "USB branché" : "USB débranché") + "  ·  " + name);
    }
    Process {
        id: usbMon
        running: true
        command: ["udevadm", "monitor", "--udev", "--property", "--subsystem-match=usb/usb_device"]
        stdout: SplitParser { onRead: data => root.usbLine(data) }
        onExited: usbRestart.start()
    }
    Timer { id: usbRestart; interval: 5000; onTriggered: usbMon.running = true }
}
