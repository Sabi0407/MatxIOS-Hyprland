pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * UN processus Python pour les assistants de l'île (Scripts/system/ile/island-helpers.py, 24/12/2026 ; avant : un
 * interpréteur par assistant, ~24 Mo à eux trois, 12 Mo maintenant) : copies rsync, applis gourmandes en réseau et, si
 * Flags.downloadsOn, téléchargements du navigateur. Chaque ligne « étiquette<TAB>JSON » repart par le signal line() vers
 * Copies.qml, NetHogs.qml et Downloads.qml. Relancé 10 s après un arrêt ; tout de suite quand la liste change.
 */
Singleton {
    id: root
    signal line(string tag, string data)
    readonly property var parts: Flags.downloadsOn ? ["copies", "nethogs", "downloads"] : ["copies", "nethogs"]
    onPartsChanged: { if (proc.running) proc.running = false; soon.restart(); }

    Process {
        id: proc
        running: true
        command: [Quickshell.env("HOME") + "/.config/Scripts/system/ile/island-helpers.py"].concat(root.parts)
        stdout: SplitParser {
            onRead: function (l) {
                var i = l.indexOf("\t");
                if (i > 0) root.line(l.slice(0, i), l.slice(i + 1));
            }
        }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 10000; onTriggered: proc.running = true }
    Timer { id: soon; interval: 300; onTriggered: proc.running = true }
}
