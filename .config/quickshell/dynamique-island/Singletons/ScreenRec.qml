pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Screen-recorder backend, shared by the 録 RECORD surface, the pill's hover
 * cluster record indicator and the record OSD. gpu-screen-recorder is the
 * encoder (cross-vendor nvenc/vaapi/cpu); this singleton owns the capture
 * settings, builds the argv from them, starts and stops the recorder and keeps
 * a live `recording` flag polled from the real process so an externally started
 * or stopped recorder is reflected too.
 *
 * The capture target is chosen at leisure BEFORE any countdown, so the user
 * picks WHAT to record with no recording running yet. The surface calls one of
 * two resolvers, each emitting `targetReady(token)` on a valid pick or
 * `targetAborted()` on cancel: `prepareScreen(name)` resolves synchronously to a
 * monitor connector name (`-w DP-1`, falling back to `-w screen`);
 * `prepareWindow()` feeds the Hyprland client rectangles to `slurp` for one
 * combined Window / Region pick — clicking a window snaps to it, dragging draws
 * a freeform region — and resolves to that `WxH+X+Y` geometry. Only after
 * `targetReady` does the surface run its countdown and call `start(token)`, so
 * the order is pick → countdown → record. Audio uses gsr's device aliases (`default_output` for desktop,
 * `default_input` for the mic) so no device id is ever hardcoded; the surface's
 * faders set the captured level by driving the default sink/source through
 * Pipewire. Stop sends SIGINT, which makes gsr finalise and save the file, then
 * notify-send announces the saved file; a recorder that exits non-zero before it
 * ever started reports its stderr and resets. The on-pill record OSD shows the
 * started/stopped state, so the start is not also pushed as a notification.
 *
 * The output directory is the Flags-persisted `recordDir`, falling back to
 * `$HOME/Videos/Recordings`; `pickDir()` runs a native folder picker (kdialog
 * or zenity) and writes the chosen path back to Flags so the displayed path,
 * Open action and recent list all follow it. A `recording` poll reconciles an
 * externally started or stopped recorder so the state is never stale.
 *
 * The recent list carries a cover thumbnail per clip: `refreshRecent()` first
 * runs the thumb script (ffmpeg extracts a single frame into a cache dir under
 * `$XDG_CACHE_HOME/dynamique-island/rec-thumbs`, skipping clips already cached) and only
 * then re-reads the list, so each entry's `thumb` path is on disk by the time
 * the filmstrip binds to it. Entries are `{ path, name, mtime, sizeLabel,
 * thumb }`.
 */
Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string defaultDir: home + "/Videos/Recordings"
    readonly property string thumbDir: (Quickshell.env("XDG_CACHE_HOME") || (home + "/.cache")) + "/dynamique-island/rec-thumbs/"
    readonly property string thumbScript: Config.hyprPath("scripts", "rec-thumbs.sh")
    readonly property string outDir: {
        var d = Flags.recordDir;
        return d && d.length > 0 ? d : defaultDir;
    }

    onOutDirChanged: refreshRecent()

    property int fps: Flags.recordFps
    onFpsChanged: Flags.recordFps = fps
    property string quality: Flags.recordQuality
    onQualityChanged: Flags.recordQuality = quality
    property bool captureCursor: Flags.recordCursor
    onCaptureCursorChanged: Flags.recordCursor = captureCursor
    property bool micOn: Flags.recordMic
    onMicOnChanged: Flags.recordMic = micOn
    property bool desktopOn: Flags.recordDesktop
    onDesktopOnChanged: Flags.recordDesktop = desktopOn

    property bool recording: false
    property bool recorderOpen: false
    property string currentFile: ""

    /** Cible de l'enregistrement en cours (nom d'écran ou « LxH+X+Y ») ; celle du compte à rebours est `pendingTarget`. */
    property string activeToken: ""
    function isGeom(t) { return /^[0-9]+x[0-9]+\+[0-9]+\+[0-9]+$/.test(String(t)); }
    /** Ce que le cadre (RecFrame) entoure : la cible du compte à rebours, puis celle de l'enregistrement. */
    readonly property string frameToken: recording ? activeToken : (counting ? pendingTarget : "")
    /** Rectangle global de la cible { x, y, w, h, screen } (screen = écran entier) ; null sans cible. */
    readonly property var frameRect: {
        var t = root.frameToken;
        if (!t.length)
            return null;
        if (root.isGeom(t)) {
            var m = t.match(/^([0-9]+)x([0-9]+)\+([0-9]+)\+([0-9]+)$/);
            return { x: parseInt(m[3]), y: parseInt(m[4]), w: parseInt(m[1]), h: parseInt(m[2]), screen: false };
        }
        var sc = Quickshell.screens;
        for (var i = 0; i < sc.length; i++)
            if (sc[i].name === t)
                return { x: sc[i].x, y: sc[i].y, w: sc[i].width, h: sc[i].height, screen: true };
        return sc.length > 0 ? { x: sc[0].x, y: sc[0].y, w: sc[0].width, h: sc[0].height, screen: true } : null;
    }
    /** Dernier cadre mémorisé : « 1280 × 720 » pour la tuile « Dernière zone » ; vide s'il n'y en a pas. */
    readonly property string lastRegionLabel: {
        var m = String(Flags.recordLastRegion).match(/^([0-9]+)x([0-9]+)\+/);
        return m ? m[1] + " × " + m[2] : "";
    }
    /** Libellé du préréglage actif (fps + qualité) ; « Perso » si les réglages ne correspondent à aucun. */
    readonly property string presetLabel: fps === 30 && quality === "medium" ? "Léger"
        : fps === 60 && quality === "high" ? "Standard"
        : fps === 60 && quality === "ultra" ? "Max" : "Perso"
    function cyclePreset() {
        if (presetLabel === "Léger") { quality = "high"; fps = 60; }
        else if (presetLabel === "Standard") { quality = "ultra"; fps = 60; }
        else { quality = "medium"; fps = 30; }
    }
    /** Arrêt automatique : 0 (jamais) → 1 → 5 → 15 → 30 → 60 min. */
    function cycleMaxMin() {
        var steps = [0, 1, 5, 15, 30, 60];
        Flags.recordMaxMin = steps[(steps.indexOf(Flags.recordMaxMin) + 1) % steps.length];
    }
    property bool autoStopped: false
    property bool diskStopped: false
    property real freeBytes: -1
    function say(title, text, urgent) {
        Quickshell.execDetached(["notify-send", "-a", "Dynamic-Island", "-u", urgent ? "critical" : "normal", title, text || ""]);
    }

    /** Pause (gsr : SIGUSR2 bascule pause/reprise, même fichier à la fin). */
    property bool paused: false
    /** Durée enregistrée en secondes, figée pendant la pause : la source
     *  unique pour la bulle d'enregistrement et la bande du pill. */
    property int elapsed: 0
    /** Taille du fichier en cours (octets), relue toutes les 2 s. */
    property real fileBytes: 0
    // Ne pas déranger pendant l'enregistrement : emprunté via DndHold (rendu
    // à l'arrêt sans couper celui d'un partage d'écran en cours).
    /** Clip tout juste enregistré, en attente d'un nom (carte de l'île) ;
     *  renameMon = écran où la proposer. */
    property string renamePending: ""
    property string renameMon: ""

    function togglePause() {
        if (!recording)
            return;
        pauseProc.command = ["pkill", "-USR2", "-f", "(^|/)gpu-screen-recorder"];
        pauseProc.running = true;
        paused = !paused;
    }

    /** Renomme le dernier clip (nom libre, assaini ; l'extension reste .mp4,
     *  jamais d'écrasement). Vide = garder le nom horodaté. */
    function renameLast(name) {
        var src = renamePending;
        renamePending = "";
        var clean = String(name || "").replace(/[\/\\:*?"<>|\n\r\t]+/g, " ").replace(/\s+/g, " ").trim();
        if (!src.length || !clean.length)
            return;
        var dst = src.substring(0, src.lastIndexOf("/") + 1) + clean + ".mp4";
        renameProc.command = ["mv", "-n", "--", src, dst];
        renameProc.running = true;
    }
    function skipRename() { renamePending = ""; }

    Process { id: pauseProc }
    Process {
        id: renameProc
        onExited: Qt.callLater(root.refreshRecent)
    }
    Timer {
        interval: 1000
        repeat: true
        running: root.recording && !root.paused
        onTriggered: root.elapsed += 1
    }
    onElapsedChanged: {
        if (recording && !paused && !autoStopped && Flags.recordMaxMin > 0 && elapsed >= Flags.recordMaxMin * 60) {
            autoStopped = true;
            say("Arrêt automatique", "Durée maximale atteinte (" + Flags.recordMaxMin + " min).");
            stop();
        }
    }
    /** Garde-fou disque : relu toutes les 10 s pendant l'enregistrement. */
    Timer {
        interval: 10000
        repeat: true
        running: root.recording
        onTriggered: if (!diskProc.running) { diskProc.phase = "live"; diskProc.running = true; }
    }
    Process {
        id: diskProc
        property string phase: "start"
        command: ["sh", "-c", "df -B1 --output=avail \"$1\" 2>/dev/null | tail -n 1", "_", root.outDir]
        stdout: StdioCollector { onStreamFinished: root.diskResult(diskProc.phase, parseFloat(this.text)) }
    }
    function diskResult(phase, avail) {
        root.freeBytes = isNaN(avail) ? -1 : avail;
        if (phase === "start") {
            if (root.freeBytes >= 0 && root.freeBytes < 1.5e9) {
                say("Disque presque plein", "Moins de 1,5 Go libre dans le dossier d'enregistrement : rien n'a été lancé.", true);
                root.activeToken = "";
                return;
            }
            if (Flags.recordSounds) {
                Sounds.play("service-login", true);
                launchTimer.restart();   // le son ne doit pas finir dans la vidéo
            } else {
                recProc.running = true;
            }
        } else if (root.freeBytes >= 0 && root.freeBytes < 4e8 && root.recording && !root.diskStopped) {
            root.diskStopped = true;
            say("Disque presque plein", "Enregistrement arrêté pour ne pas saturer le disque.", true);
            root.stop();
        }
    }
    Timer {
        id: launchTimer
        interval: 700
        onTriggered: recProc.running = true
    }
    Timer {
        interval: 2000
        repeat: true
        triggeredOnStart: true
        running: root.recording
        onTriggered: if (!sizeProc.running) sizeProc.running = true
    }
    Process {
        id: sizeProc
        command: ["stat", "-c", "%s", root.currentFile]
        stdout: StdioCollector { onStreamFinished: root.fileBytes = parseFloat(this.text) || 0 }
    }
    property var recent: []
    readonly property int recentCount: recent.length

    /**
     * Pre-roll countdown, owned here rather than in the surface so the quick-record
     * keybind flow gets it for free with no surface open. `beginCountdown(token)`
     * runs after any target resolves; at zero the recorder starts. `pendingTarget`
     * holds the resolved capture token across the tick-down. `counting` gates the
     * countdown UI in both the surface action bar and the standalone top toast.
     */
    property int countdown: 0
    readonly property bool counting: countdown > 0
    property string pendingTarget: ""

    /**
     * Standalone quick-capture state, read by both pills. `quickMon` is the focused
     * monitor's connector name the keybind targeted, so only that pill renders the
     * chooser and the countdown toast. `quickChoosing` shows the source chooser. The recorder surface stays out
     * of this entirely.
     */
    property bool quickChoosing: false
    property string quickMon: ""
    /** Ce que le choix prépare : « video » (enregistrement) ou « photo » (capture, Mod+S). */
    property string quickKind: "video"

    signal targetReady(string token)
    signal targetAborted()

    /**
     * Run the pre-roll for a freshly resolved capture token. Zero countdown starts
     * gsr at once; otherwise the token is parked and the timer ticks it down to the
     * start. Fired from this singleton's own `targetReady`, so every caller — the
     * recorder surface or the quick-record keybind — counts down the same way.
     */
    function beginCountdown(token) {
        pendingTarget = token;
        var n = Flags.recordCountdown;
        if (n > 0) {
            countdown = n;
            cdTimer.restart();
        } else {
            countdown = 0;
            cdTimer.stop();
            start(token);
            pendingTarget = "";
        }
    }

    /**
     * Abort an in-flight pre-roll: stop the timer, clear the countdown and the
     * parked token. Used by a cancelled pick and the surface's tap-to-cancel.
     */
    function cancel() {
        cdTimer.stop();
        countdown = 0;
        pendingTarget = "";
    }

    Timer {
        id: cdTimer
        interval: 1000
        repeat: true
        running: false
        onTriggered: {
            root.countdown -= 1;
            if (root.countdown <= 0) {
                cdTimer.stop();
                root.start(root.pendingTarget);
                root.pendingTarget = "";
            }
        }
    }

    Connections {
        target: root
        function onTargetReady(token) {
            root.pickerOpen = false;
            if (root.isGeom(token))
                Flags.recordLastRegion = token;   // cadre mémorisé : « Dernière zone » et sélecteur
            root.beginCountdown(token);
        }
        function onTargetAborted() {
            root.pickerOpen = false;
            root.cancel();
        }
    }

    onRecordingChanged: {
        if (recording) {
            cancel();
            quickChoosing = false;
            elapsed = 0;
            fileBytes = 0;
            paused = false;
            renamePending = "";
            autoStopped = false;
            diskStopped = false;
            DndHold.acquire("rec");
        } else {
            paused = false;
            DndHold.release("rec");
            activeToken = "";
            if (Flags.recordSounds && currentFile.length > 0)
                Sounds.play("complete", true);
        }
    }

    /**
     * Connected monitors as `{ name, w, h, label }` for the Screen sub-chooser.
     * gsr's `-w <name>` records a monitor by its connector name, so the chooser
     * passes the chosen `name` straight into `prepareScreen()`. A single screen
     * needs no chooser; the surface uses the lone entry directly.
     */
    readonly property var monitors: {
        var out = [];
        var sc = Quickshell.screens;
        for (var i = 0; i < sc.length; i++) {
            var s = sc[i];
            var pc = s.name.indexOf("eDP") === 0;
            out.push({ name: s.name, w: s.width, h: s.height, label: s.name + " · " + s.width + "×" + s.height,
                       titre: sc.length < 2 ? "Écran" : (pc ? "Écran du PC" : "Écran externe"), icon: pc ? "computer" : "monitor" });
        }
        // Écran du portable en premier.
        return out.sort(function (a, b) { return (b.icon === "computer") - (a.icon === "computer"); });
    }

    /**
     * gsr quality preset for the surface's quality value. The UI labels Ultra and
     * Lossless above gsr's named presets, so Ultra maps to gsr `very_high` and
     * Lossless to gsr `ultra` (its highest QP quality); gsr has no literal
     * lossless preset.
     */
    readonly property var qualityPreset: ({
        medium: "medium",
        high: "high",
        ultra: "very_high",
        lossless: "ultra"
    })

    function timestamp() {
        return Qt.formatDateTime(new Date(), "yyyy-MM-dd_HH-mm-ss");
    }

    function audioArg() {
        var sources = [];
        if (desktopOn)
            sources.push("default_output");
        if (micOn)
            sources.push("default_input");
        return sources.join("|");
    }

    /**
     * True while a recording is live or a region/window picker is still up, so
     * the surface and the resolvers never stack a second pick on a busy backend.
     */
    readonly property bool picking: windowProc.running
    /** Le sélecteur de zone (HyprQuickShot en mode vidéo) est ouvert. */
    property bool pickerOpen: false
    Timer { id: pickerGuard; interval: 180000; onTriggered: root.pickerOpen = false }
    readonly property bool busy: recording || recProc.running || picking || pickerOpen

    /**
     * Resolve a whole-screen target synchronously to a monitor connector name
     * (or `screen` when none was passed) and announce it. No picker runs; the
     * surface chose the screen at leisure already, so the countdown follows.
     */
    function prepareScreen(name) {
        if (busy)
            return;
        targetReady(name && name.length > 0 ? name : "screen");
    }

    /**
     * Feed the Hyprland client rectangles to `slurp` so the user picks at
     * leisure with nothing recording yet: clicking a window snaps to that
     * window, dragging draws a freeform region (one combined Window / Region
     * pick, like a screenshot tool). Announces the chosen `WxH+X+Y` geometry, or
     * aborts on cancel / non-zero exit (the user pressed Escape).
     */
    function prepareWindow() {
        if (busy)
            return;
        windowProc.running = true;
    }

    /**
     * Zone ou fenêtre avec le MÊME sélecteur que la capture d'écran (écran figé, poignées, loupe, aimantation aux fenêtres),
     * en mode vidéo : HYPRQUICKSHOT_VIDEO=1, le dernier cadre est reposé (HYPRQUICKSHOT_LAST). Il rend sa cible par
     * `ipc call dynamique-island recordTarget <cible>` (→ targetReady) ou `recordAbort` (Échap).
     */
    function pickRegion() {
        if (busy)
            return;
        pickerOpen = true;
        pickerGuard.restart();
        Quickshell.execDetached(["env", "HYPRQUICKSHOT_VIDEO=1", "HYPRQUICKSHOT_LAST=" + Flags.recordLastRegion,
                                 home + "/.config/Scripts/system/ile/hyprquickshot-launch.sh"]);
    }

    /** Refait le dernier cadre mémorisé sans rien choisir. */
    function prepareLast() {
        if (busy || !isGeom(Flags.recordLastRegion))
            return;
        targetReady(Flags.recordLastRegion);
    }

    function buildArgs(captureToken, file) {
        var args = ["gpu-screen-recorder"];
        // Écran (nom) ou zone « LxH+X+Y » : gsr 6 les prend tous deux après -w (l'option -region est dépréciée).
        args = args.concat(["-w", captureToken]);
        args = args.concat(["-f", String(fps), "-q", qualityPreset[quality] || "high",
                            "-cursor", captureCursor ? "yes" : "no"]);
        var a = audioArg();
        if (a.length > 0)
            args = args.concat(["-a", a]);
        args = args.concat(["-o", file]);
        return args;
    }

    /**
     * Begin recording the already-resolved capture token (a monitor name,
     * `screen` or a WxH+X+Y geometry). Builds the output path, ensures the
     * directory exists, then launches gsr.
     */
    function start(captureToken) {
        if (recording || recProc.running)
            return;
        // Comme les captures : un dossier par mois (AAAA-MM), nom lisible.
        var now = new Date();
        var monthDir = outDir + "/" + Qt.formatDateTime(now, "yyyy-MM");
        var file = monthDir + "/Enregistrement " + Qt.formatDateTime(now, "yyyy-MM-dd HH-mm-ss") + ".mp4";
        activeToken = captureToken;
        mkdirProc.command = ["mkdir", "-p", monthDir];
        mkdirProc.pendingToken = captureToken;
        mkdirProc.pendingFile = file;
        mkdirProc.running = true;
    }

    function stop() {
        if (!recording)
            return;
        stopProc.command = ["pkill", "-SIGINT", "-f", "(^|/)gpu-screen-recorder"];
        stopProc.running = true;
    }

    /**
     * Re-read the recent list, regenerating any missing cover thumbnails first.
     * The thumb script extracts a frame per clip with ffmpeg into the cache dir
     * (skipping clips whose thumb already exists and is newer) and only then does
     * the list land, so filmstrip delegates never bind to a not-yet-written jpg;
     * a thumb run already in flight is left to finish rather than stacked.
     */
    function refreshRecent() {
        if (thumbProc.running)
            return;
        thumbProc.running = true;
    }

    /**
     * Hide every current clip from the recent list without touching the files:
     * the newest clip's mtime is parked as a persisted watermark and the list is
     * emptied, so refreshes filter out anything at or before it while later
     * recordings still surface. The clips stay on disk in the save folder.
     */
    function clearRecent() {
        var newest = 0;
        for (var i = 0; i < recent.length; i++)
            newest = Math.max(newest, recent[i].mtime);
        Flags.recordClearedBefore = newest;
        recent = [];
    }

    readonly property string actionScript: Config.hyprPath("scripts", "rec-action.sh")
    /** Actions de la carte « Enregistrement terminé » : lire, ouvrir le dossier, copier, GIF, corbeille. */
    function showInFolder(path) {
        openProc.command = ["xdg-open", path.substring(0, path.lastIndexOf("/"))];
        openProc.running = true;
    }
    function clipAction(kind, path) {
        if (!path || path.length === 0)
            return;
        Quickshell.execDetached(["sh", actionScript, kind, path]);
        if (kind === "trash") {
            if (renamePending === path)
                renamePending = "";
            Qt.callLater(root.refreshRecent);
        }
    }

    function openFile(path) {
        openProc.command = ["xdg-open", path];
        openProc.running = true;
    }

    function openDir() {
        openProc.command = ["xdg-open", outDir];
        openProc.running = true;
    }

    /**
     * Run a native folder picker (kdialog, else zenity) seeded at the current
     * directory and write the chosen path to Flags so the surface, Open action
     * and recent list all follow it. A cancelled pick prints nothing and leaves
     * the directory unchanged.
     */
    function pickDir() {
        pickProc.command = ["sh", "-c",
            "d=\"$1\"; if command -v kdialog >/dev/null 2>&1; then kdialog --getexistingdirectory \"$d\"; else zenity --file-selection --directory --filename=\"$d/\"; fi",
            "_", outDir];
        pickProc.running = true;
    }

    Process {
        id: openProc
    }

    Process {
        id: pickProc
        stdout: StdioCollector {
            onStreamFinished: {
                var dir = this.text.trim();
                if (dir.length > 0)
                    Flags.recordDir = dir;
            }
        }
    }

    /**
     * Combined Window / Region picker: feeds each Hyprland client's current
     * rectangle to `slurp`, so clicking a window snaps to its `WxH+X+Y` geometry
     * while dragging draws a freeform region. The rectangle is captured
     * statically, so a window moved or resized after the pick is not followed.
     * Empty pick or non-zero exit (Escape) aborts.
     */
    Process {
        id: windowProc
        command: ["sh", "-c", "hyprctl clients -j | jq -r '.[] | \"\\(.at[0]),\\(.at[1]) \\(.size[0])x\\(.size[1])\"' | slurp -f \"%wx%h+%x+%y\""]
        stdout: StdioCollector {
            onStreamFinished: {
                var geom = this.text.trim();
                if (geom.length > 0)
                    root.targetReady(geom);
                else
                    root.targetAborted();
            }
        }
        onExited: function(exitCode) {
            if (exitCode !== 0)
                root.targetAborted();
        }
    }

    Process {
        id: mkdirProc
        property string pendingToken: ""
        property string pendingFile: ""
        onExited: {
            root.currentFile = pendingFile;
            recProc.command = root.buildArgs(pendingToken, pendingFile);
            // Le disque est vérifié avant de lancer gsr (diskResult « start »).
            diskProc.phase = "start";
            diskProc.running = true;
        }
    }

    /**
     * The live recorder. Its own lifecycle drives `recording` so start/stop UI is
     * immediate instead of waiting up to a poll cycle: onStarted marks running,
     * onExited marks stopped. The poll stays an external reconciler. A clean stop
     * (SIGINT) finalises and exits zero and the saved file is announced; a
     * non-zero exit before it ever reached the recording state means gsr failed to
     * start, so its stderr is surfaced and no save is announced.
     */
    Process {
        id: recProc
        stderr: StdioCollector { id: recErr }
        onStarted: {
            root.recording = true;
        }
        onExited: function(exitCode) {
            root.recording = false;
            if (exitCode !== 0) {
                var msg = recErr.text.trim();
                failProc.command = ["notify-send", "-a", "Dynamic-Island", "-u", "critical",
                    "Échec de l'enregistrement", msg.length > 0 ? msg : "gpu-screen-recorder a quitté avec le code " + exitCode];
                failProc.running = true;
            } else {
                savedProc.running = true;
                Qt.callLater(root.refreshRecent);
                root.renameMon = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : "";
                root.renamePending = root.currentFile;
            }
        }
    }

    Process {
        id: failProc
    }

    Process {
        id: stopProc
    }

    Process {
        id: savedProc
        command: ["notify-send", "-a", "Dynamic-Island", "Enregistrement terminé",
            root.currentFile.substring(root.currentFile.lastIndexOf("/") + 1)]
    }

    Process {
        id: thumbProc
        command: ["sh", root.thumbScript, root.outDir]
        onExited: listProc.running = true
    }

    Process {
        id: listProc
        command: ["sh", "-c",
            "d=\"$1\"; [ -d \"$d\" ] || exit 0; find \"$d\" -maxdepth 2 -type f -name '*.mp4' -printf '%T@\\t%s\\t%p\\n' | sort -rn | head -n 40",
            "_", root.outDir]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.split("\n");
                var out = [];
                for (var i = 0; i < lines.length; i++) {
                    var cols = lines[i].split("\t");
                    if (cols.length < 3)
                        continue;
                    var mtime = parseFloat(cols[0]);
                    if (mtime <= Flags.recordClearedBefore)
                        continue;
                    var path = cols[2];
                    var name = path.substring(path.lastIndexOf("/") + 1);
                    out.push({
                        path: path,
                        name: name,
                        mtime: mtime,
                        sizeLabel: root.humanSize(parseFloat(cols[1])),
                        thumb: root.thumbDir + name.replace(/\.mp4$/, "") + ".jpg"
                    });
                }
                root.recent = out;
            }
        }
    }

    function humanSize(bytes) {
        if (bytes >= 1073741824)
            return (bytes / 1073741824).toFixed(1) + " GB";
        if (bytes >= 1048576)
            return Math.round(bytes / 1048576) + " MB";
        if (bytes >= 1024)
            return Math.round(bytes / 1024) + " KB";
        return bytes + " B";
    }

    /**
     * Poll the real recorder process so the flag tracks gsr started or stopped
     * from anywhere, not just this surface. On a save the recent list re-reads so
     * the new file appears.
     */
    Process {
        id: pollProc
        command: ["pgrep", "-f", "(^|/)gpu-screen-recorder"]
        stdout: StdioCollector {
            onStreamFinished: {
                var running = this.text.trim().length > 0;
                if (running !== root.recording) {
                    root.recording = running;
                    if (!running)
                        Qt.callLater(root.refreshRecent);
                }
            }
        }
    }

    Timer {
        interval: 1000
        running: root.recording || root.recorderOpen
        repeat: true
        onTriggered: if (!pollProc.running) pollProc.running = true
    }

    Component.onCompleted: refreshRecent()
}
