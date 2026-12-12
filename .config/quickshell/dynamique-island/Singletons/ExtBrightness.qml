pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Luminosité de l'ÉCRAN EXTERNE par DDC/CI (ddcutil), pour le curseur « écran externe » du dock.
 * Prérequis (une fois, en root) : paquet ddcutil, module i2c-dev chargé, utilisateur dans le groupe i2c — voir Scripts/system/ile/ddc-setup.sh.
 * Sans ddcutil ou si l'écran ne répond pas au DDC/CI, `ready` reste faux et le curseur n'apparaît pas.
 * Le bus I²C de l'écran est retrouvé dans `ddcutil detect` d'après son connecteur (ex. card1-HDMI-A-1).
 */
Singleton {
    id: root

    property string bus: ""
    property bool ready: false
    property real value: 0.5
    property int maxVal: 100
    property string error: ""

    function refresh() { if (!detect.running && Displays.connected) { detect.connector = Displays.external.name; detect.running = true; } }

    /** v : 0..1. Envoyé 250 ms après le dernier mouvement (DDC/CI est lent). */
    function setValue(v) {
        root.value = Math.max(0.02, Math.min(1, v));
        sendTimer.restart();
    }
    Timer { id: sendTimer; interval: 250; onTriggered: if (root.bus.length && !setter.running) { setter.command = ["ddcutil", "--bus", root.bus, "--noverify", "setvcp", "10", String(Math.round(root.value * root.maxVal))]; setter.running = true; } }
    Process { id: setter }

    Process {
        id: detect
        property string connector: ""
        command: ["sh", "-c", "command -v ddcutil >/dev/null 2>&1 || exit 3; ddcutil detect --brief 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                var blocks = this.text.split(/\n(?=Display )/), found = "";
                for (var i = 0; i < blocks.length; i++) {
                    var b = blocks[i];
                    var conn = /connector:\s*(\S+)/i.exec(b), bus = /I2C bus:\s*\/dev\/i2c-(\d+)/.exec(b);
                    if (conn && bus && conn[1].indexOf(detect.connector) >= 0) { found = bus[1]; break; }
                }
                root.bus = found;
                root.ready = false;
                if (found.length) get.running = true;
            }
        }
        onExited: function (code) { if (code === 3) { root.error = "ddcutil absent"; root.ready = false; } }
    }
    Process {
        id: get
        command: ["ddcutil", "--bus", root.bus, "getvcp", "10", "--brief"]
        stdout: StdioCollector {
            onStreamFinished: {
                var m = /VCP 10 C (\d+) (\d+)/.exec(this.text);
                if (m) { root.maxVal = parseInt(m[2]) || 100; root.value = Math.max(0, Math.min(1, parseInt(m[1]) / root.maxVal)); root.ready = true; }
                else root.ready = false;
            }
        }
    }

    Connections { target: Displays; function onConnectedChanged() { if (Displays.connected) refreshLater.restart(); else { root.ready = false; root.bus = ""; } } }
    Timer { id: refreshLater; interval: 6000; onTriggered: root.refresh() }
    Timer { interval: 60000; running: true; repeat: true; onTriggered: if (Displays.connected && !root.ready) root.refresh() }
}
