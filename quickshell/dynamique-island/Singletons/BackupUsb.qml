pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * État live de la sauvegarde USB (backup-usb.sh) pour l'île : même principe
 * que Jellysync — le script écrit un JSON à chaque évènement notable, cette
 * singleton se contente de le lire (FileView + watchChanges), aucun polling.
 * Lancement toujours manuel (terminal/alias ou raccourci Hyprland), mais le
 * script n'a plus de Zenity du tout : quand il a besoin d'une confirmation
 * sans terminal disponible (lancé depuis le raccourci), il publie la
 * question dans confirmMsg et attend qu'on touche l'un des deux fichiers
 * CONFIRM_*_FILE (voir confirmYes/confirmNo) — même mécanique que la pause
 * de Jellysync.
 */
Singleton {
    id: root

    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
    readonly property string statusFile: root.stateDir + "/backup-usb-status.json"
    readonly property string confirmYesFile: root.stateDir + "/backup-usb.confirm-yes"
    readonly property string confirmNoFile: root.stateDir + "/backup-usb.confirm-no"

    property bool running: false
    property string label: ""
    property var ok: null
    property string summary: ""
    property string confirmMsg: ""
    /** Horodatage ISO du dernier run TERMINÉ (réussi ou non) : gardé pendant
     *  un run en cours pour que "Dernière sauvegarde" ne se vide pas. */
    property string lastTs: ""

    readonly property bool confirmPending: confirmMsg.length > 0

    /** Dernière sauvegarde RÉUSSIE (Date ou null) : lue dans le log au
     *  démarrage, puis mise à jour à chaque run terminé avec succès. Sert au
     *  rappel « pas de sauvegarde depuis 7 jours » (BackupBubble). */
    property var lastOk: null
    readonly property real ageDays: lastOk ? (nowTick - lastOk.getTime()) / 86400000 : 999
    property real nowTick: Date.now()
    Timer { interval: 3600000; running: true; repeat: true; onTriggered: root.nowTick = Date.now() }
    Process {
        id: lastOkProc
        running: true
        command: ["sh", "-c", "grep -h 'Sauvegarde terminée' \"$0\" 2>/dev/null | tail -1", root.stateDir + "/backup-usb.log"]
        stdout: StdioCollector {
            onStreamFinished: {
                // [03/10/2026 11h50] Sauvegarde terminée …
                var m = this.text.match(/\[(\d{2})\/(\d{2})\/(\d{4}) (\d{2})h(\d{2})\]/);
                if (m) {
                    var d = new Date(+m[3], +m[2] - 1, +m[1], +m[4], +m[5]);
                    if (!root.lastOk || d > root.lastOk) root.lastOk = d;
                }
            }
        }
    }

    function reload() {
        try {
            var d = JSON.parse(file.text());
            root.running = !!d.running;
            root.label = d.label || "";
            root.ok = d.ok === undefined ? null : d.ok;
            root.summary = d.summary || "";
            root.confirmMsg = d.confirmMsg || "";
            if (!d.running && d.ok !== null && d.ok !== undefined && d.ts)
                root.lastTs = d.ts;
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
    /** backup-usb.sh écrit son état dans un fichier temporaire puis le RENOMME : la surveillance du fichier d'origine ne voit pas ce
     *  remplacement (le rappel « Sauvegarde : 8 j » restait affiché après une sauvegarde réussie). On relit donc l'état (131 octets) :
     *  toutes les 4 s quand la clé est branchée ou qu'une sauvegarde tourne, toutes les 60 s sinon (24/12/2026 ; avant : 4 s jour et nuit). */
    Timer { interval: root.present || root.running ? 4000 : 60000; running: true; repeat: true; onTriggered: file.reload() }

    /** Dernière copie du dépôt Backrest sur la clé (ms, 0 = jamais) : « epoch taille nom » écrit par backup-backrest.sh. */
    property real backrestTs: 0
    FileView {
        id: brFile
        path: root.stateDir + "/backup-backrest/derniere-copie"
        watchChanges: true
        printErrors: false
        function parse() { var n = parseInt((brFile.text() || "").split(/\s+/)[0]); root.backrestTs = n > 0 ? n * 1000 : 0; }
        onLoaded: parse()
        onFileChanged: { brFile.reload(); parse(); }
    }

    // ── Présence de la clé : notification au branchement, rappel si la sauvegarde est en retard et la clé absente ──
    /** Clé branchée : volume chiffré « UsbChiffree » (verrouillé) ou son contenu « Usb » (déchiffré), vus par udev. */
    property bool present: false
    property bool _presentKnown: false
    /** Au-delà de ce nombre de jours sans sauvegarde réussie, clé absente = rappel (même seuil que la pastille Sauvegarde). */
    readonly property int staleDays: 7
    readonly property string reminderFile: root.stateDir + "/usb-reminder-ts"

    Process {
        id: presProc
        running: true
        command: ["sh", "-c", "[ -e /dev/disk/by-label/UsbChiffree ] || [ -e /dev/disk/by-label/Usb ]"]
        onExited: (code) => root._setPresent(code === 0)
    }
    /** Évènements de disques (udev) : aucune interrogation périodique, on relit seulement quand un disque apparaît ou part. */
    //    Surveillance partagée : Singletons/Udev.qml.
    Connections {
        target: Udev
        function onBlock(action) { if (action === "add" || action === "remove" || action === "change") recheck.restart(); }
    }
    Timer { id: recheck; interval: 1200; onTriggered: if (!presProc.running) presProc.running = true }

    function _setPresent(p) {
        var was = root.present;
        root.present = p;
        if (!root._presentKnown) { root._presentKnown = true; return; }
        if (p && !was) root.notifyPlugged();
    }

    function _ageText() {
        if (!root.lastOk) return "Aucune sauvegarde enregistrée.";
        var d = Math.floor(root.ageDays);
        return d <= 0 ? "Dernière sauvegarde : aujourd'hui." : "Dernière sauvegarde : il y a " + d + " jour" + (d > 1 ? "s" : "") + ".";
    }

    /** Branchement : notification normale avec l'ancienneté de la dernière sauvegarde. */
    function notifyPlugged() {
        var stale = !root.lastOk || root.ageDays >= root.staleDays;
        Quickshell.execDetached(["notify-send", "-a", "Sauvegarde USB", "-i", "drive-removable-media-symbolic",
            "Clé de sauvegarde branchée", root._ageText() + (stale ? " Pense à lancer la sauvegarde." : "")]);
    }

    /** Clé absente alors que la sauvegarde est en retard : message persistant (urgence « critical » : reste jusqu'à un clic,
     *  comme la batterie faible), au plus une fois par 24 h. */
    function remindIfNeeded() {
        if (!root._presentKnown || root.present || root.running) return;
        if (root.lastOk && root.ageDays < root.staleDays) return;
        var last = 0;
        try { reminderView.reload(); last = parseInt((reminderView.text() || "").trim()) || 0; } catch (e) {}
        var now = Math.floor(Date.now() / 1000);
        if (now - last < 86400) return;
        Quickshell.execDetached(["sh", "-c", "printf %s \"$1\" > \"$2\"", "sh", String(now), root.reminderFile]);
        Quickshell.execDetached(["notify-send", "-a", "Sauvegarde USB", "-u", "critical", "-i", "drive-removable-media-symbolic",
            "Clé de sauvegarde non branchée", root._ageText() + " Branche la clé puis lance la sauvegarde."]);
    }
    FileView { id: reminderView; path: root.reminderFile; blockLoading: true; printErrors: false }
    // Un premier contrôle peu après le démarrage (dernière sauvegarde lue dans le journal), puis chaque heure.
    Timer { interval: 25000; running: true; onTriggered: root.remindIfNeeded() }
    Timer { interval: 3600000; running: true; repeat: true; onTriggered: root.remindIfNeeded() }

    function confirmYes() {
        Quickshell.execDetached(["touch", root.confirmYesFile]);
    }

    function confirmNo() {
        Quickshell.execDetached(["touch", root.confirmNoFile]);
    }
}
