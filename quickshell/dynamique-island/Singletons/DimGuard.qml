pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

/**
 * Filet de sécurité de l'assombrissement avant extinction (idle-dim.sh) : si hypridle rate son « on-resume », l'écran restait
 * coincé à 35 % de gamma. Ici, au moindre mouvement après 3 s d'inactivité, idle-dim.sh restore est relancé (sans effet
 * quand rien n'est assombri).
 */
Singleton {
    id: root

    readonly property bool ready: true
    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/alimentation/idle-dim.sh"

    IdleMonitor {
        timeout: 3
        onIsIdleChanged: if (!isIdle) restoreProc.running = true
    }
    Process {
        id: restoreProc
        command: [root.script, "restore"]
    }
}
