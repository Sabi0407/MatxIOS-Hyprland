// La YubiKey attend un toucher (SSH, GPG, FIDO hors fenêtre polkit) : lu sur la prise du paquet yubikey-touch-detector.
// Sans le paquet, la prise n'existe pas et rien ne s'affiche.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string path: Quickshell.env("XDG_RUNTIME_DIR") + "/yubikey-touch-detector.socket"
    property var pending: ({})
    readonly property bool waiting: Object.keys(pending).some(k => pending[k])

    function read(data) {
        var m, re = /(GPG|U2F|MAC)_([01])/g, next = Object.assign({}, root.pending);
        while ((m = re.exec(data)) !== null)
            next[m[1]] = m[2] === "1";
        root.pending = next;
    }

    Process {
        id: probe
        command: ["test", "-S", root.path]
        onExited: code => { if (code === 0) sock.connected = true; }
    }
    Timer {
        interval: 30000
        repeat: true
        triggeredOnStart: true
        running: !sock.connected
        onTriggered: probe.running = true
    }
    Socket {
        id: sock
        path: root.path
        onConnectedChanged: if (!connected) root.pending = ({})
        parser: SplitParser {
            splitMarker: ""
            onRead: data => root.read(data)
        }
    }
}
