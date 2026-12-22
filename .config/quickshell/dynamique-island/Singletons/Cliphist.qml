pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * cliphist bridge: keeps a warm in-memory snapshot of the clipboard history so
 * the clipboard surface opens instantly without shelling out on demand. A
 * wl-paste watcher fires on every clipboard change. While the clipboard surface
 * is open, after a short debounce the thumbnail script regenerates missing
 * image previews (and prunes stale ones), then `cliphist list` is re-read into
 * `entries` — live streaming while the user is looking at the list. While the
 * surface is closed the change only marks the snapshot `dirty` and nothing is
 * spawned; the next open re-pulls through refresh(). Thumbnails are written
 * before the list lands so image delegates never bind to a not-yet-existing
 * file. A change arriving while the pipeline runs sets `pending` (or `dirty`
 * when closed) and replays once the list lands, so no clipboard event is ever
 * silently dropped; the watcher respawns through a cooldown timer if wl-paste
 * dies.
 *
 * Entries are plain objects: { id, preview, isImage, thumb, app, isShot, pinned }
 * where thumb is the absolute path of the cached preview png (empty for text).
 */
Singleton {
    id: root

    property var entries: []
    readonly property int count: entries.length
    property bool pending: false

    /**
     * The clipboard surface passes this to its `active` state so a change
     * landing while the surface is closed is deferred instead of spawning the
     * thumbnail script + cliphist list in the background all day.
     */
    property bool surfaceOpen: false

    /**
     * A clipboard change arrived while the surface was closed. refresh()
     * clears it, so the snapshot is authoritative again once it finishes a
     * pull (whether from a live change or from opening the surface).
     */
    property bool dirty: true

    readonly property string thumbDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/cliphist-thumbs/"
    readonly property string thumbScript: Config.hyprPath("scripts", "cliphist-thumbs.sh")

    function refresh() {
        dirty = false;
        if (thumbProc.running || listProc.running || delProc.running || delQueue.length || wipeProc.running) {
            pending = true;
            return;
        }
        thumbProc.running = true;
    }

    /** Remet l'entrée dans le presse-papier. Un lien est nettoyé d'office (traqueurs retirés) ;
     *  `copyRaw` garde le texte tel quel. */
    function copy(entry) {
        if (!/^\d+$/.test(String(entry.id)))
            return;
        if (!entry.isImage && /^https?:\/\/\S+$/i.test(entry.preview.trim())) {
            copyUrlProc.command = ["sh", "-c", "printf '%s' \"$0\" | cliphist decode", String(entry.id)];
            copyUrlProc.running = true;
            return;
        }
        copyRaw(entry);
    }
    function copyRaw(entry) {
        if (!/^\d+$/.test(String(entry.id)))
            return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | cliphist decode | wl-copy", "_", String(entry.id)]);
    }
    Process {
        id: copyUrlProc
        stdout: StdioCollector {
            onStreamFinished: {
                var u = this.text.trim();
                if (u.length) {
                    var c = ClipSmart.cleanUrl(u);
                    ClipSmart.quietCopy(c, c !== u ? "Lien copié · traqueurs retirés" : "Lien copié");
                }
            }
        }
    }

    /** Vrai pendant un « tout vider » demandé par WipeConfirm : la notification finale est alors la sienne. */
    property bool wipeQuiet: false

    function wipe() {
        entries = entries.filter(function (e) { return e.pinned === true; });
        // Avec des épinglés : on supprime tout le reste, entrée par entrée (cliphist delete lit des lignes de « cliphist list »).
        var ids = pins.map(function (p) { return p.id; }).join(",");
        wipeProc.command = ids.length
            ? ["sh", "-c", "cliphist list | awk -F'\\t' -v ids=\",$1,\" 'index(ids, \",\" $1 \",\") == 0' | cliphist delete", "_", ids]
            : ["cliphist", "wipe"];
        wipeProc.running = true;
    }

    // ── Épinglés : restent en tête de liste et survivent à « Tout effacer ». Le texte d'un épinglé est gardé dans
    //    clip-pins.json : si cliphist l'oublie (limite d'historique), il est remis dans l'historique au prochain relevé.
    property var pins: []
    readonly property string pinsPath: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/clip-pins.json"
    FileView {
        id: pinsFile
        path: root.pinsPath
        printErrors: false
        onLoaded: {
            try {
                var a = JSON.parse(text());
                if (Array.isArray(a))
                    root.pins = a.filter(function (p) { return p && /^\d+$/.test(String(p.id)); });
            } catch (e) {}
            root.entries = root.decorate(root.entries);
        }
    }
    function savePins() { pinsFile.setText(JSON.stringify(root.pins)); }
    /** Marque les épinglés (`pinned`) et les place en tête, l'ordre d'origine étant conservé de part et d'autre. */
    /** id affiché → ids des doublons masqués sous lui. */
    property var dupIds: ({})
    function decorate(list) {
        var ids = {};
        for (var i = 0; i < root.pins.length; i++) ids[root.pins[i].id] = true;
        var top = [], rest = [];
        // Doublons : un texte identique (aperçu complet, non tronqué par « … ») n'apparaît qu'une fois, la copie la plus récente
        // (ou l'épinglée) gagne ; les autres ids sont gardés dans dupIds pour être supprimés avec elle.
        var seen = {}, dups = {};
        for (var j = 0; j < list.length; j++) {
            var e = Object.assign({}, list[j]);
            e.pinned = ids[e.id] === true;
            var key = (e.isImage || /…$/.test(e.preview)) ? "" : e.preview.replace(/\s+/g, " ").trim();
            if (key.length && seen[key] !== undefined) {
                var k = seen[key];
                if (e.pinned && !k.e.pinned) {   // l'épinglée remplace la copie plus récente non épinglée
                    dups[e.id] = (dups[e.id] || []).concat([k.e.id], dups[k.e.id] || []);
                    delete dups[k.e.id];
                    k.arr.splice(k.arr.indexOf(k.e), 1);
                    top.push(e);
                    k.arr = top; k.e = e;
                } else {
                    (dups[k.e.id] = dups[k.e.id] || []).push(e.id);
                }
                continue;
            }
            var arr = e.pinned ? top : rest;
            arr.push(e);
            if (key.length) seen[key] = { e: e, arr: arr };
        }
        root.dupIds = dups;
        return top.concat(rest);
    }
    function togglePin(entry) {
        if (!entry) return;
        var id = String(entry.id);
        if (!/^\d+$/.test(id)) return;
        if (entry.pinned === true) {
            root.pins = root.pins.filter(function (p) { return p.id !== id; });
            root.savePins();
            root.entries = root.decorate(root.entries);
        } else if (entry.isImage) {
            root.addPin(id, "");
        } else {
            pinTextProc.target = id;
            pinTextProc.command = ["sh", "-c", "printf '%s\\t\\n' \"$0\" | cliphist decode | head -c 20000", id];
            pinTextProc.running = true;
        }
    }
    function addPin(id, text) {
        root.pins = root.pins.concat([{ id: id, text: text }]);
        root.savePins();
        root.entries = root.decorate(root.entries);
    }
    Process {
        id: pinTextProc
        property string target: ""
        stdout: StdioCollector { onStreamFinished: root.addPin(pinTextProc.target, this.text) }
    }
    /** Un épinglé texte absent de l'historique (limite de cliphist) y est remis ; un épinglé image absent est oublié. */
    property var pinTried: ({})
    function checkPins(list) {
        if (reinjectProc.running || root.pins.length === 0) return;
        var have = {};
        for (var i = 0; i < list.length; i++) have[list[i].id] = true;
        var keep = root.pins.filter(function (p) { return have[p.id] === true || p.text.length > 0; });
        if (keep.length !== root.pins.length) { root.pins = keep; root.savePins(); }
        for (var k = 0; k < root.pins.length; k++) {
            var p = root.pins[k];
            if (have[p.id] !== true && !root.pinTried[p.id]) {
                var t = Object.assign({}, root.pinTried); t[p.id] = true; root.pinTried = t;
                reinjectProc.target = p.id;
                reinjectProc.command = ["sh", "-c", "printf '%s' \"$1\" | cliphist store && cliphist list | head -n 1 | cut -f1", "_", p.text];
                reinjectProc.running = true;
                return;
            }
        }
    }
    Process {
        id: reinjectProc
        property string target: ""
        stdout: StdioCollector {
            onStreamFinished: {
                var nid = this.text.trim();
                if (/^\d+$/.test(nid)) {
                    root.pins = root.pins.map(function (p) { return p.id === reinjectProc.target ? { id: nid, text: p.text } : p; });
                    root.savePins();
                    if (root.surfaceOpen) root.refresh(); else root.dirty = true;
                }
            }
        }
    }

    /**
     * Deletes are queued through a tracked process and any refresh is held
     * until the queue drains: a fire-and-forget delete racing an in-flight
     * `cliphist list` used to resurrect the removed entry from the stale
     * snapshot. The local prune stays optimistic so the row vanishes
     * immediately.
     */
    property var delQueue: []

    function remove(entry) {
        var id = String(entry.id);
        if (!/^\d+$/.test(id))
            return;
        var kept = [];
        for (var i = 0; i < entries.length; i++)
            if (entries[i].id !== id)
                kept.push(entries[i]);
        entries = kept;
        delQueue.push(id);
        var hid = root.dupIds[id] || [];
        for (var h = 0; h < hid.length; h++) delQueue.push(hid[h]);
        pumpDeletes();
    }

    function pumpDeletes() {
        if (delProc.running || !delQueue.length)
            return;
        var id = delQueue.shift();
        delProc.command = ["sh", "-c", "printf '%s' \"$1\" | cliphist delete", "_", id];
        delProc.running = true;
    }

    Process {
        id: delProc
        onExited: {
            if (root.delQueue.length)
                root.pumpDeletes();
            else if (root.surfaceOpen)
                root.refresh();
            else
                root.dirty = true;
        }
    }

    Process {
        id: watchProc
        command: ["wl-paste", "--watch", "echo", "x"]
        running: true
        stdout: SplitParser {
            onRead: {
                if (root.surfaceOpen)
                    debounce.restart();
                else
                    root.dirty = true;
            }
        }
        onExited: respawn.restart()
    }

    Timer {
        id: respawn
        interval: 2000
        onTriggered: watchProc.running = true
    }

    Timer {
        id: debounce
        interval: 300
        onTriggered: if (root.surfaceOpen) root.refresh()
    }

    Process {
        id: wipeProc
        command: ["cliphist", "wipe"]
        onExited: (code) => {
            if (code === 0) {
                // Vide aussi le contenu actuellement copié, puis prévient (touche Super+Alt+Suppr ou bouton « Tout effacer »).
                Quickshell.execDetached(["wl-copy", "--clear"]);
                if (!root.wipeQuiet) Quickshell.execDetached(["notify-send", "-a", "Presse-papiers", "-i", "edit-clear-all-symbolic",
                    "Presse-papiers vidé", root.pins.length ? "L'historique est supprimé, les épinglés sont conservés." : "Tout l'historique a été supprimé."]);
            }
            if (root.surfaceOpen)
                root.refresh();
            else
                root.dirty = true;
        }
    }

    Process {
        id: thumbProc
        command: ["sh", root.thumbScript]
        onExited: srcProc.running = true
    }

    // ── Application source de chaque copie (écrite par scripts/clip-store.sh : « id<TAB>classe »)
    /** id cliphist → classe de la fenêtre qui avait le focus à la copie. */
    property var sources: ({})
    /** id cliphist → true pour les CAPTURES D'ÉCRAN (scripts/clip-store.sh, après scripts/shot-copy.sh) : seules elles proposent l'OCR. */
    property var shots: ({})
    /** id cliphist → heure de la copie (secondes Unix), notée par scripts/clip-store.sh depuis le 19/12/2026 ; absent pour les copies plus anciennes. */
    property var times: ({})
    readonly property string sourcesFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/clip-sources.tsv"
    Process {
        id: srcProc
        command: ["sh", "-c", "tail -n 500 \"$0\" 2>/dev/null; echo '@@shots'; tail -n 500 \"$(dirname \"$0\")/clip-screenshots.tsv\" 2>/dev/null; echo '@@times'; tail -n 500 \"$(dirname \"$0\")/clip-times.tsv\" 2>/dev/null", root.sourcesFile]
        stdout: StdioCollector {
            onStreamFinished: {
                var m = {}, sh = {}, tm = {}, sect = "";
                var ls = this.text.split("\n");
                for (var i = 0; i < ls.length; i++) {
                    if (ls[i] === "@@shots") { sect = "shots"; continue; }
                    if (ls[i] === "@@times") { sect = "times"; continue; }
                    if (sect === "shots") { if (/^\d+$/.test(ls[i])) sh[ls[i]] = true; continue; }
                    var t = ls[i].indexOf("\t");
                    if (sect === "times") { if (t > 0) tm[ls[i].substring(0, t)] = Number(ls[i].substring(t + 1)); continue; }
                    if (t > 0) m[ls[i].substring(0, t)] = ls[i].substring(t + 1);
                }
                root.sources = m;
                root.shots = sh;
                root.times = tm;
                listProc.running = true;
            }
        }
    }

    /** Entrée .desktop d'une classe de fenêtre (nom lisible, icône), "" si inconnue. */
    function appEntry(cls) {
        if (!cls) return null;
        return DesktopEntries.byId(cls) || DesktopEntries.heuristicLookup(cls) || null;
    }
    function appName(cls) {
        var e = root.appEntry(cls);
        return e ? e.name : cls.replace(/^.*\./, "");
    }
    function appIcon(cls) {
        if (!cls) return "";
        var e = root.appEntry(cls);
        return Quickshell.iconPath(e && e.icon ? e.icon : cls.toLowerCase(), true) || "";
    }

    Process {
        id: listProc
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.split("\n");
                var out = [];
                var metaRe = /^\[\[ binary data (.*) \]\]$/;
                var imgRe = /\b(png|jpg|jpeg|gif|bmp|webp)\b/;
                for (var i = 0; i < lines.length; i++) {
                    var line = lines[i];
                    var tab = line.indexOf("\t");
                    if (tab < 1)
                        continue;
                    var id = line.substring(0, tab);
                    if (!/^\d+$/.test(id))
                        continue;
                    var preview = line.substring(tab + 1);
                    var m = metaRe.exec(preview);
                    var isImage = m !== null && imgRe.test(m[1]);
                    out.push({
                        id: id,
                        preview: preview,
                        isImage: isImage,
                        thumb: isImage ? root.thumbDir + id + ".png" : "",
                        app: root.sources[id] || "",
                        isShot: isImage && root.shots[id] === true
                    });
                }
                root.entries = root.decorate(out);
                root.checkPins(out);
                if (root.pending) {
                    root.pending = false;
                    if (root.surfaceOpen)
                        Qt.callLater(root.refresh);
                    else
                        root.dirty = true;
                }
            }
        }
    }

    // ── Aperçu agrandi (survol d'une ligne du presse-papier)
    /** Élément prévisualisé (null = pas d'aperçu, fenêtre étroite). */
    property var previewEntry: null
    property string previewText: ""
    property string previewImage: ""
    readonly property string previewDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/clip-preview"
    function preview(entry) {
        if (!entry) { previewEntry = null; return; }
        if (previewEntry && previewEntry.id === entry.id) return;
        previewEntry = entry;
        previewText = "";
        previewImage = "";
        if (entry.isImage) {
            previewProc.command = ["sh", "-c", "mkdir -p \"$1\"; f=\"$1/$0.png\"; [ -s \"$f\" ] || printf '%s\\t\\n' \"$0\" | cliphist decode > \"$f\"; printf '%s' \"$f\"",
                entry.id, root.previewDir];
        } else {
            previewProc.command = ["sh", "-c", "printf '%s\\t\\n' \"$0\" | cliphist decode | head -c 6000", entry.id];
        }
        previewProc.running = true;
    }
    Process {
        id: previewProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.previewEntry) return;
                if (root.previewEntry.isImage) root.previewImage = "file://" + this.text.trim();
                else root.previewText = this.text;
            }
        }
    }
    onSurfaceOpenChanged: if (!surfaceOpen) previewEntry = null

    Component.onCompleted: refresh()
}
