pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Confirmation avant de tout vider (Super+Alt+Suppr) : presse-papiers (historique + contenu courant) ET corbeille.
 * Carte « Oui / Non » sous l'île (WipeConfirmCard), même sortie que les notifications. L'île prend le clavier en exclusif
 * le temps de la question. Les épinglés du presse-papiers sont conservés (Cliphist.wipe).
 */
Singleton {
    id: root

    readonly property string trashDir: Quickshell.env("HOME") + "/.local/share/Trash"

    property bool active: false
    property string mon: ""
    /** Nombre d'éléments dans la corbeille personnelle (relevé à l'ouverture de la carte), -1 tant que inconnu. */
    property int trashCount: -1
    readonly property int clipCount: Cliphist.entries.filter(function (e) { return e.pinned !== true; }).length

    function start(monitor) {
        root.mon = monitor || "";
        root.trashCount = -1;
        countProc.running = false;
        countProc.running = true;
        root.active = true;
    }

    function cancel() { root.active = false; }

    /** « Oui » : vide le presse-papiers puis la corbeille, et prévient une seule fois. */
    function confirm() {
        if (!root.active) return;
        root.active = false;
        Cliphist.wipeQuiet = true;
        Cliphist.wipe();
        trashProc.running = true;
    }

    Process {
        id: countProc
        command: ["sh", "-c", "ls -A \"$1/files\" 2>/dev/null | wc -l", "_", root.trashDir]
        stdout: StdioCollector {
            onStreamFinished: { var v = parseInt(this.text); root.trashCount = isNaN(v) ? 0 : v; }
        }
    }

    Process {
        id: trashProc
        command: ["sh", "-c", "d=\"$1\"; chmod -R u+w \"$d/files\" 2>/dev/null; find \"$d/files\" \"$d/info\" -mindepth 1 -delete 2>/dev/null; rm -f \"$d/directorysizes\"", "_", root.trashDir]
        onExited: (code) => {
            Cliphist.wipeQuiet = false;
            Quickshell.execDetached(["notify-send", "-a", "Presse-papiers", "-i", "edit-clear-all-symbolic",
                "Presse-papiers et corbeille vidés",
                Cliphist.pins.length ? "Les épinglés du presse-papiers sont conservés." : "L'historique et la corbeille sont vides."]);
        }
    }
}
