pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * État live de la sauvegarde Obsidian → SanDisk (backup-obsidian.sh) : même
 * principe que BackupUsb — le script écrit un JSON à chaque évènement notable,
 * cette singleton le lit (FileView + watchChanges), aucun polling. La
 * fréquence automatique vit dans Flags.obsidianAutoMin ; le timer systemd
 * obsidian-backup.timer lance le script en --auto toutes les 15 min et c'est
 * lui qui décide si une sauvegarde est due.
 */
Singleton {
    id: root

    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
    readonly property string statusFile: root.stateDir + "/backup-obsidian-status.json"
    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/system/sauvegarde/backup-obsidian.sh"

    property bool running: false
    property string label: ""
    property var ok: null
    property string summary: ""
    /** Dernier run TERMINÉ avec succès (Date ou null). */
    property var lastOk: null

    function reload() {
        try {
            var d = JSON.parse(file.text());
            root.running = !!d.running;
            root.label = d.label || "";
            root.ok = d.ok === undefined ? null : d.ok;
            root.summary = d.summary || "";
            if (!d.running && d.ok === 1 && d.ts) {
                var t = new Date(d.ts);
                if (!root.lastOk || t > root.lastOk) root.lastOk = t;
            }
        } catch (e) {}
    }

    FileView {
        id: file
        path: root.statusFile
        blockLoading: true
        watchChanges: true
        printErrors: false
        onLoaded: root.reload()
        onFileChanged: root.reload()
    }

    function run(args) {
        if (root.running) return;
        Quickshell.execDetached([root.script].concat(args || []));
    }
}
