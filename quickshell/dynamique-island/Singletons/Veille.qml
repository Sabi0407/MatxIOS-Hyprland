pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Mise en veille et réveil de la machine (24/12/2026) : UN `dbus-monitor` sur le signal PrepareForSleep de logind pour
 * toute l'île (avant : un par écran, dans Pill.qml). `suspending()` juste avant la veille, `resumed()` au réveil.
 * Utilisé par Pill (horloge à recaler), WifiWatch (pas d'alerte de coupure Wi-Fi juste après le réveil) et NightLight
 * (vérification du filtre au réveil). Relancé 2 s après un arrêt.
 */
Singleton {
    id: root
    signal suspending()
    signal resumed()

    Process {
        id: watcher
        running: true
        command: ["dbus-monitor", "--system",
            "type='signal',sender='org.freedesktop.login1',member='PrepareForSleep'"]
        stdout: SplitParser {
            onRead: (line) => {
                if (line.indexOf("boolean false") >= 0) root.resumed();
                else if (line.indexOf("boolean true") >= 0) root.suspending();
            }
        }
        onExited: restart.start()
    }
    Timer { id: restart; interval: 2000; onTriggered: watcher.running = true }
}
