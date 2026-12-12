pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Limite de charge matérielle de la batterie (ASUS : charge_control_end_threshold).
 * La batterie s'arrête de charger à cette valeur, ce qui ralentit son usure.
 *
 * - Valeur en vigueur : lue dans le sysfs.
 * - Valeur choisie : enregistrée dans /etc/battery-charge-limit, relue au
 *   démarrage par battery-charge-threshold.service (sinon l'ASUS repart à 100 %).
 * - Écriture sans mot de passe : le service donne au groupe wheel le droit
 *   d'écrire le sysfs et le fichier /etc (installé une fois, voir
 *   ~/.config/Scripts/system/alimentation/charge-limit-install.sh).
 * Si la valeur matérielle s'écarte de la valeur choisie (après une veille,
 * par exemple), elle est réappliquée.
 */
Singleton {
    id: root

    readonly property string sysPath: "/sys/class/power_supply/BAT0/charge_control_end_threshold"
    readonly property string savePath: "/etc/battery-charge-limit"
    readonly property var choices: [80, 85, 90, 95, 100]

    /** Limite en vigueur (0 = non prise en charge). */
    property int value: 0
    /** Limite choisie (fichier /etc). */
    property int saved: 0
    /** L'utilisateur peut écrire la limite (installation faite). */
    property bool writable: false
    readonly property bool supported: value > 0
    property string error: ""

    function refresh() { if (!probe.running) probe.running = true; }

    /** Réapplication automatique (valeur perdue) : sans notification. */
    property bool silent: false
    function set(v, quiet) {
        root.silent = quiet === true;
        if (!root.writable) {
            root.error = "Installation requise (une fois, en root)";
            return;
        }
        root.error = "";
        writer.command = ["sh", "-c", "printf '%s\\n' \"$1\" > \"$2\" && printf '%s\\n' \"$1\" > \"$3\"",
            "sh", String(v), root.sysPath, root.savePath];
        writer.running = true;
    }

    Process {
        id: probe
        command: ["sh", "-c",
            "cat \"$1\" 2>/dev/null || echo 0; cat \"$2\" 2>/dev/null || echo 0; "
            + "[ -w \"$1\" ] && [ -w \"$2\" ] && echo 1 || echo 0",
            "sh", root.sysPath, root.savePath]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = text.trim().split("\n");
                root.value = parseInt(l[0]) || 0;
                root.saved = parseInt(l[1]) || 0;
                root.writable = l[2] === "1";
                // Réappliquer la valeur choisie si le matériel l'a perdue.
                if (root.writable && root.saved > 0 && root.value > 0 && root.saved !== root.value && !writer.running)
                    root.set(root.saved, true);
            }
        }
    }

    Process {
        id: writer
        stderr: StdioCollector { id: writeErr }
        onExited: function (code) {
            if (code !== 0)
                root.error = writeErr.text.trim().split("\n").pop() || "Écriture refusée";
            root.refresh();
        }
    }

    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
