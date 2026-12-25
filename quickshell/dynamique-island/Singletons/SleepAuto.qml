pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Interrupteur « Mise en veille automatique » (Réglages › Verrouillage › Inactivité).
 * Coupé = le fichier ~/.local/state/idle-suspend.disabled existe : idle-suspend.sh (lancé par hypridle après
 * les délais réglés au même endroit) ne met alors jamais le PC en veille. L'écran peut toujours s'éteindre et se
 * verrouiller ; pour bloquer aussi cela, voir « Mode éveillé » (Flags.keepAwake).
 */
Singleton {
    id: root

    readonly property string flag: Quickshell.env("HOME") + "/.local/state/idle-suspend.disabled"
    /** Vrai tant que la veille automatique est active (fichier absent). */
    property bool enabled: true

    function refresh() { if (!chk.running) chk.running = true; }
    function set(on) {
        setProc.command = on ? ["rm", "-f", root.flag]
            : ["sh", "-c", "mkdir -p \"$(dirname '" + root.flag + "')\" && : > '" + root.flag + "'"];
        root.enabled = on;           // retour immédiat ; la relecture confirme
        setProc.running = true;
    }

    Process {
        id: chk
        command: ["sh", "-c", "test -e '" + root.flag + "' && echo off || echo on"]
        stdout: StdioCollector { onStreamFinished: root.enabled = this.text.trim() !== "off" }
    }
    Process {
        id: setProc
        onExited: root.refresh()
    }
    Timer { interval: 15000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
}
