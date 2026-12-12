pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Webcam coupée au niveau du système (tuile « Caméra », section
 * Confidentialité) : camera-toggle.sh désautorise le périphérique USB, plus
 * aucune application ne peut l'ouvrir. L'écriture dans /sys passe par
 * pkexec (carte d'authentification de l'île, YubiKey) — lancé par un Process
 * suivi, jamais execDetached (parent mort → pkexec refuse de tourner).
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/appareils/camera-toggle.sh"
    /** "on" | "off" | "absent" */
    property string state: "on"
    property bool toggling: false
    /** Sens de la bascule en cours (pour la notification). */
    property bool wantOn: false
    readonly property bool present: state !== "absent"
    readonly property bool enabled: state === "on"
    /** Une application a la caméra ouverte (point vert dans l'île). */
    property bool inUse: false
    /** Noms des programmes qui ont la caméra ouverte (survol du voyant). */
    property string users: ""
    onInUseChanged: { if (inUse) { if (!usersProc.running) usersProc.running = true; } else users = ""; }
    Process {
        id: usersProc
        command: ["sh", "-c", "for d in /dev/video*; do [ -e \"$d\" ] && fuser \"$d\" 2>/dev/null; done | tr -s ' \\n' '\\n' | sort -u | while read -r p; do [ -n \"$p\" ] && ps -o comm= -p \"$p\"; done | sort -u | paste -sd, - | sed 's/,/, /g'"]
        stdout: StdioCollector { onStreamFinished: root.users = this.text.trim() }
    }
    Process {
        id: useProc
        command: ["sh", "-c", "for d in /dev/video*; do [ -e \"$d\" ] && fuser -s \"$d\" 2>/dev/null && exit 0; done; exit 1"]
        onExited: (code) => root.inUse = code === 0
    }
    /** Sondage de SECOURS seulement (60 s) : l'état vrai arrive par les évènements ci-dessous (ouverture / fermeture du périphérique). */
    Timer { interval: 60000; running: true; repeat: true; triggeredOnStart: true; onTriggered: if (!useProc.running) useProc.running = true }
    Timer { id: useDebounce; interval: 150; onTriggered: if (!useProc.running) useProc.running = true }
    /** Ouverture ou fermeture de /dev/video* par une application (inotify : aucun sondage). Code 3 = aucun périphérique (module retiré) :
     *  on attend alors l'évènement udev « nouveau périphérique vidéo » (rewatch) au lieu de boucler. `timeout` relance la surveillance
     *  toutes les 10 min par prudence. */
    Process {
        id: openWatch
        running: true
        command: ["sh", "-c", "set -- /dev/video*; [ -e \"$1\" ] || exit 3; exec timeout 600 inotifywait -m -q -e open -e close --format x \"$@\""]
        stdout: SplitParser { onRead: useDebounce.restart() }
        onExited: (code) => { if (code !== 3) openWatchRestart.start(); }
    }
    Timer { id: openWatchRestart; interval: 2000; onTriggered: openWatch.running = true }
    /** Périphérique vidéo apparu ou disparu : repart sur la bonne liste de fichiers. */
    function rewatch() {
        if (openWatch.running) openWatch.running = false;
        else openWatchRestart.restart();
        useDebounce.restart();
    }

    function toggle() {
        if (toggling || !present) return;
        toggling = true;
        wantOn = !enabled;
        setProc.command = ["pkexec", root.script, enabled ? "off" : "on"];
        setProc.running = true;
    }

    Process {
        id: setProc
        onExited: (code) => {
            root.toggling = false;
            statusProc.running = true;
            // Plus de notification de réussite : l'île affiche déjà l'état de la caméra.
            if (code === 126 || code === 127)
                Quickshell.execDetached(["notify-send", "-a", "Caméra", "Caméra inchangée", "Authentification annulée"]);
        }
    }
    Process {
        id: statusProc
        running: true
        command: [root.script, "status"]
        stdout: StdioCollector { onStreamFinished: root.state = this.text.trim() || "absent" }
    }
    /** Sondage de SECOURS (60 s) : le module uvcvideo chargé / retiré (Super+F10) et le périphérique autorisé / coupé arrivent par udev. */
    Timer { interval: 60000; running: true; repeat: true; onTriggered: if (!statusProc.running) statusProc.running = true }
    Timer { id: statusDebounce; interval: 500; onTriggered: if (!statusProc.running) statusProc.running = true }
    Process {
        id: camEvents
        running: true
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=video4linux", "--subsystem-match=usb"]
        stdout: SplitParser {
            onRead: line => {
                if (!/^UDEV\s+\[[^\]]+\]\s+(add|remove|bind|unbind|change)\b/.test(line)) return;
                statusDebounce.restart();
                // Nouveau périphérique vidéo (module rechargé) : la surveillance d'ouverture repart tout de suite sur le bon fichier.
                if (line.indexOf("(video4linux)") >= 0) root.rewatch();
            }
        }
        onExited: camEventsRestart.start()
    }
    Timer { id: camEventsRestart; interval: 5000; onTriggered: camEvents.running = true }
}
