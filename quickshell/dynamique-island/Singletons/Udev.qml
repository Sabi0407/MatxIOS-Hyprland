pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * UN seul `udevadm monitor` pour toute l'île (24/12/2026 ; avant : quatre, dont deux identiques sur les disques).
 * Chaque évènement est lu en entier (--property : un bloc CLÉ=VALEUR terminé par une ligne vide) puis distribué :
 *   block(action)   disque ou partition (UsbKey, BackupUsb)
 *   video(action)   périphérique video4linux (Camera)
 *   usb(props)      périphérique ou interface USB, toutes ses propriétés : ACTION, DEVTYPE, ID_MODEL… (Camera, PlugWatch)
 * La luminosité garde sa propre surveillance (Backlight.qml : évènements du noyau). Relancé 5 s après un arrêt.
 */
Singleton {
    id: root
    signal block(string action)
    signal video(string action)
    signal usb(var props)

    property var _cur: ({})
    function _line(l) {
        if (l === "") {
            var p = root._cur, a = p.ACTION || "", s = p.SUBSYSTEM || "";
            root._cur = ({});
            if (s === "block") root.block(a);
            else if (s === "video4linux") root.video(a);
            else if (s === "usb") root.usb(p);
            return;
        }
        var i = l.indexOf("=");
        if (i > 0) root._cur[l.slice(0, i)] = l.slice(i + 1);
        else root._cur = ({});   // en-tête « UDEV [horodatage] action chemin (sous-système) » : début d'un bloc
    }

    Process {
        id: mon
        running: true
        command: ["udevadm", "monitor", "--udev", "--property",
            "--subsystem-match=block", "--subsystem-match=usb", "--subsystem-match=video4linux"]
        stdout: SplitParser { onRead: data => root._line(data) }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 5000; onTriggered: mon.running = true }
}
