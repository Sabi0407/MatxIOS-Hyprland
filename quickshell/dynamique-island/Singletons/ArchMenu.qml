pragma Singleton
import QtQuick
import Quickshell

/**
 * Menu Arch de l'île (logo Arch du dock) : GitHub, clé USB et mises à jour système, en carte dans l'île
 * (mode « archmenu » de Pill.qml, comme une notification). Reste ouvert tant que la souris est dessus (ou qu'une question
 * de la sauvegarde USB attend) ; se referme 9 s après l'ouverture si on n'y va pas, 4 s après que la souris l'a quitté.
 * Une action en cours ne le retient plus (22/12/2026) : son avancement reste dans la pilule. Échap ou clic dehors : fermé.
 */
Singleton {
    id: root

    property bool open: false
    property string mon: ""
    /** "menu" | "maj" (détail des mises à jour). */
    property string view: "menu"
    property bool hovered: false
    property string hint: ""

    readonly property bool busy: GitSync.running || BackupUsb.running || BackupUsb.confirmPending || Updates.running

    /** Une sauvegarde plus vieille que ça est signalée par une pastille rouge sur sa tuile. */
    readonly property real staleDays: 7
    property real nowMs: Date.now()
    readonly property bool gitStale: GitSync.lastPrive.ts > 0 && (nowMs - GitSync.lastPrive.ts * 1000) > staleDays * 86400000
    readonly property bool usbStale: BackupUsb.ageDays >= BackupUsb.staleDays

    function show(m) { root.mon = m || ""; root.view = "menu"; root.hint = ""; root.nowMs = Date.now(); root.open = true; Updates.checkIfStale(10); if (!Homelab.locked) Homelab.checkIfStale(Homelab.staleMinutes); idle.interval = 9000; idle.restart(); }
    onHoveredChanged: if (!root.hovered && root.open) { idle.interval = 4000; idle.restart(); }
    function hide() { root.open = false; root.hovered = false; root.hint = ""; idle.stop(); }
    function toggle(m) { if (root.open) root.hide(); else root.show(m); }
    function say(t) { root.hint = t; hintTimer.restart(); idle.restart(); }
    function touch() { if (root.open) idle.restart(); }

    Timer { id: hintTimer; interval: 4000; onTriggered: root.hint = "" }
    Timer {
        id: idle
        interval: 9000
        onTriggered: { if (root.hovered || BackupUsb.confirmPending) idle.restart(); else root.hide(); }
    }

    // ── Témoin dans la pilule (à la place de l'heure) : l'action lancée depuis le menu, puis son résultat 6 s
    function clip(t) { t = String(t || ""); return t.length > 34 ? t.slice(0, 33) + "…" : t; }
    readonly property var runningNow: GitSync.running ? { g: "github", t: "GitHub · " + (GitSync.step || "synchro") }
        : BackupUsb.running ? { g: "usb", t: "Clé USB · " + (BackupUsb.label || "sauvegarde") }
        : Updates.running ? { g: "arch", t: "Mises à jour" + (Updates.step && Updates.stepLabel !== "MAJ" ? " · " + Updates.stepLabel : "") + UpdateEta.etaText(UpdateEta.pc.remain) }
        : hlBusy ? { g: "server", t: hlText }
        : null
    /** Mise à jour ou nettoyage des serveurs homelab en cours (island-homelab.sh run / clean). */
    readonly property bool hlBusy: Homelab.running || Homelab.cleaning
    readonly property var hlCur: Homelab.progress.filter(function (p) { return p.state === "running"; })[0] || null
    readonly property string hlText: Homelab.cleaning ? "Homelab · nettoyage"
        : "Homelab · " + (hlCur ? hlCur.name : "vérification") + (Homelab.total > 0 ? "  " + Homelab.done + "/" + Homelab.total : "") + (Homelab.running ? UpdateEta.etaText(UpdateEta.hl.remain) : "")
    /** Avancement connu de l'action en cours (0..1), -1 sinon : synchro GitHub, dépôt i sur n (à mi-chemin du dépôt courant). */
    readonly property real tagFrac: (GitSync.running && GitSync.n > 0) ? Math.min(0.95, (Math.max(1, GitSync.i) - 0.5) / GitSync.n)
        : (Updates.running && !GitSync.running && !BackupUsb.running && UpdateEta.pc.count > 0) ? UpdateEta.pc.frac
        : (!GitSync.running && !BackupUsb.running && !Updates.running && Homelab.running && UpdateEta.hl.count > 0) ? UpdateEta.hl.frac : -1
    property string resGlyph: ""
    property string resText: ""
    property bool resOk: true
    property bool resShown: false
    /** 0 rien, 1 en cours, 2 réussi, 3 échec. */
    readonly property int tagState: runningNow ? 1 : (resShown ? (resOk ? 2 : 3) : 0)
    readonly property string tagGlyph: runningNow ? runningNow.g : (resShown ? resGlyph : "")
    readonly property string tagText: runningNow ? clip(runningNow.t) : (resShown ? resText : "")
    /** Le témoin n'apparaît que menu fermé (le menu montre déjà l'état de chaque tuile). */
    readonly property bool tagShown: tagState > 0 && !open
    /** Tâche longue (22/12/2026) : 5 s à la place de l'heure, puis elle « rentre » dans sa bulle (TaskBubble) jusqu'à la
     *  fin, résultat compris. Une tâche finie avant 5 s garde son résultat dans l'île, comme avant. */
    property bool inBubble: false
    /** Vrai juste après le passage dans la bulle : seule cette apparition joue l'animation d'arrivée. */
    property bool justMoved: false
    onTagStateChanged: {
        if (tagState === 1 && !inBubble && !introTimer.running) introTimer.restart();
        if (tagState === 0) { introTimer.stop(); inBubble = false; }
    }
    Timer {
        id: introTimer
        interval: 5000
        onTriggered: if (root.tagState === 1) { root.justMoved = true; root.inBubble = true; movedTimer.restart(); }
    }
    Timer { id: movedTimer; interval: 1500; onTriggered: root.justMoved = false }

    property string _pending: ""
    function finished(key) { root._pending = key; settle.interval = key === "usb" ? 4500 : 900; settle.restart(); }
    Timer {
        id: settle
        onTriggered: {
            var k = root._pending, g = "", n = "", ok = true;
            if (k === "git") { g = "github"; n = "GitHub"; ok = GitSync.ok; }
            else if (k === "usb") { g = "usb"; n = "Clé USB"; ok = BackupUsb.ok !== 0; }
            else if (k === "upd") { g = "arch"; n = "Mises à jour"; ok = Updates.ok !== false && Updates.ok !== 0; }
            else if (k === "hl") { g = "server"; n = "Homelab"; ok = Homelab.ok !== false; }
            else return;
            root.resGlyph = g; root.resText = n + " · " + (ok ? "terminé" : "échec"); root.resOk = ok; root.resShown = true;
            resTimer.restart();
        }
    }
    Timer { id: resTimer; interval: 6000; onTriggered: root.resShown = false }
    Connections {
        target: GitSync
        function onRunningChanged() {
            if (GitSync.running) { root._chainSawGit = true; return; }
            root.finished("git");
            if (root.chain === "git") root.chainNext(GitSync.ok);
        }
    }
    Connections { target: BackupUsb; function onRunningChanged() { if (!BackupUsb.running) root.finished("usb"); } }
    Connections { target: Updates; function onRunningChanged() { if (!Updates.running) root.finished("upd"); } }
    Connections { target: root; function onHlBusyChanged() { if (!root.hlBusy) root.finished("hl"); } }

    // ── « Tout sauvegarder » : GitHub (qui lance saveconfig avant les dotfiles), puis la clé USB si GitHub a réussi.
    /** "" | "git" | "usb" : étape de l'enchaînement en cours. */
    property string chain: ""
    property bool _chainSawGit: false
    function notify(titre, texte) { Quickshell.execDetached(["notify-send", "-a", "Sauvegarde", "-i", "backup", "-t", "7000", titre, texte]); }
    function saveAll() {
        if (GitSync.running || BackupUsb.running || BackupUsb.confirmPending) { say("Une sauvegarde est déjà en cours"); return; }
        root.chain = "git"; root._chainSawGit = false;
        chainStart.restart();
        GitSync.sync([]);
        idle.restart();
    }
    /** Le script n'a jamais signalé son démarrage : on abandonne l'enchaînement au lieu de l'attendre sans fin. */
    Timer {
        id: chainStart
        interval: 25000
        onTriggered: if (root.chain === "git" && !root._chainSawGit && !GitSync.running) { root.chain = ""; root.notify("Tout sauvegarder", "La synchro GitHub n'a pas démarré."); }
    }
    function chainNext(gitOk) {
        root.chain = "";
        if (!gitOk) { root.notify("Tout sauvegarder : GitHub a échoué", "La clé USB n'est pas lancée."); return; }
        if (!BackupUsb.present) { root.notify("GitHub terminé", "Clé USB absente : branche « Usb » puis lance la sauvegarde USB."); return; }
        if (UsbKey.locked) { UsbKey.ask(); root.hide(); return; }
        root.usbBackup();
    }

    function usbBackup() {
        if (BackupUsb.running || BackupUsb.confirmPending) { say(BackupUsb.confirmPending ? "Réponds d'abord à la question de la sauvegarde" : "Une sauvegarde USB est déjà en cours"); return; }
        if (!BackupUsb.present) { say("Branche la clé « Usb » d'abord"); return; }
        if (UsbKey.locked) { UsbKey.ask(); hide(); return; }
        // Sans BACKUP_SKIP_START_CONFIRM : la question de confirmation s'affiche DANS le menu (Confirmer / Annuler), qui reste ouvert.
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/sauvegarde/backup-usb.sh"]);
        idle.restart();
    }
    /** Âge en jours, sans phrase : « 0 j », « 8 j » (« – » si jamais). */
    function days(ms) { return ms > 0 ? Math.floor((Date.now() - ms) / 86400000) + " j" : "–"; }
    function ago(ms) {
        if (!ms) return "";
        var m = Math.round((Date.now() - ms) / 60000);
        if (m < 1) return "à l'instant";
        if (m < 60) return "il y a " + m + " min";
        var h = Math.round(m / 60);
        if (h < 24) return "il y a " + h + " h";
        var d = Math.round(h / 24);
        return d === 1 ? "hier" : "il y a " + d + " j";
    }
}
