pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../Singletons"
import "../lib/fuzzy.js" as Fuzzy
import "../lib/calc.js" as Calc
import "../lib/convert.js" as Convert
import "../components"

/**
 * Launcher surface: search field over a ranked application list, drawn as one
 * of the pill's surfaces. Desktop entries are ranked by fuzzy match and prior
 * launch frequency (usage file shared with the standalone launcher), the
 * chosen entry executes directly.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 11
    mRight: 11
    mBottom: 14

    property string query: ""
    property int selectedIndex: 0
    property var usage: ({})

    /**
     * Hauteur de contenu : pleine hauteur "historique" (332*s au total, une
     * fois les marges de la surface rajoutées côté Pill.qml) tant que la
     * requête est vide — même rendu qu'avant. Dès qu'on tape quelque chose,
     * la liste se cale sur le nombre de résultats réels (2 lignes mini, pour
     * que "Aucun résultat" ait de la place) plutôt que de garder tout cet
     * espace vide sous 1-2 lignes qui matchent.
     */
    readonly property real legacyTotalH: 332 * root.s
    readonly property real marginsH: (root.mTop + root.mBottom) * root.s
    readonly property real listTopY: (root.calcActive ? calcRow.y + calcRow.height : divider.y + divider.height) + 6 * root.s
    readonly property real hintExtra: 0
    readonly property real maxListContentH: legacyTotalH - marginsH - listTopY - hintExtra
    /** Plancher de 2 lignes seulement quand la liste est vraiment vide (pour
     *  que "Aucun resultat" ait la place de respirer) ; des qu'il y a au
     *  moins un resultat reel, une seule ligne suffit — sinon un resultat
     *  unique laissait quand meme une bande vide sous lui jusqu'a la
     *  hauteur de 2 lignes. */
    readonly property real minListContentH: root.results.length === 0
        ? 2 * (38 * root.s) + 5 * root.s
        : 38 * root.s
    readonly property real listContentTarget: root.query.length === 0
        ? maxListContentH
        : Math.max(minListContentH, Math.min(maxListContentH, list.contentHeight))

    implicitHeight: listTopY + listContentTarget + hintExtra

    /**
     * Calc mode: when the whole query parses as a real calculation (an
     * expression with at least one operation, so lone numbers and app names like
     * i3 or python3 fall through to app search), a result row appears above the
     * list and Enter copies the value. The parser in lib/calc.js never evals, so
     * a query cannot run code.
     */
    readonly property var conv: Convert.evaluate(query, root.fx)
    /** Calcul, sinon conversion d'unités ou de devises (« 12 km en miles », « 100 eur en usd »). */
    readonly property var calc: {
        var c = Calc.evaluate(query);
        return !c.ok && conv.ok ? conv : c;
    }
    /** Mode Calculatrice : lancé depuis la liste des applis (entrée « Calculatrice »). La ligne de résultat reste affichée même
     *  sans calcul valide ; Retour arrière sur un champ vide ou clic sur « Applis » revient à la liste. */
    property bool calcMode: false
    readonly property bool calcActive: calc.ok || calcMode
    property bool calcCopied: false
    onQueryChanged: {
        calcCopied = false;
        expandedId = "";
        if (mode === "files") fileTimer.restart();
    }

    // ── Taux de change (BCE via frankfurter.dev), téléchargés seulement quand on tape une conversion de devises ──
    // Cache : ~/.cache/dynamique-island/fx.json. Rafraîchi au plus toutes les 6 h par session.
    property var fx: null
    property double lastFxFetch: 0
    readonly property string fxFile: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/fx.json"
    readonly property bool curQuery: !!conv.cur
    onCurQueryChanged: if (curQuery) ensureFx()
    function parseFx(raw) {
        try {
            var j = JSON.parse(raw);
            if (j && j.rates) root.fx = { rates: j.rates, date: j.date || "" };
        } catch (e) {}
    }
    function ensureFx() {
        if (fxProc.running) return;
        if (root.fx && Date.now() - root.lastFxFetch < 6 * 3600 * 1000) return;
        root.lastFxFetch = Date.now();
        fxProc.running = true;
    }
    Process {
        id: fxProc
        command: ["sh", "-c", "f=\"$1\"; mkdir -p \"$(dirname \"$f\")\"; curl -fsS --max-time 8 'https://api.frankfurter.dev/v1/latest?base=EUR' -o \"$f.tmp\" && mv \"$f.tmp\" \"$f\"; cat \"$f\" 2>/dev/null", "_", root.fxFile]
        stdout: StdioCollector { onStreamFinished: root.parseFx(this.text) }
    }
    FileView {
        id: fxStore
        path: root.fxFile
        blockLoading: true
        printErrors: false
    }

    function copyResult() {
        if (!root.calc.ok)
            return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "_", root.calc.display]);
        root.calcCopied = true;
    }

    /** Row index currently in AppImage edit mode (rename plus armed delete), -1 when none. */
    property int editIndex: -1

    readonly property string appimageScript: Config.hyprPath("scripts", "app-install.sh")

    function appimageSlug(entry) {
        return entry && entry.id && entry.id.indexOf("pill-") === 0 ? entry.id.substring(5) : "";
    }

    Process { id: appimageProc }

    /**
     * Window-coordinate position of the last hover event that was allowed to
     * move the selection. Rows sliding under a stationary cursor during
     * keyboard scrolling produce hover events at an unchanged window position,
     * which must not steal the keyboard selection.
     */
    property point lastPointer: Qt.point(-1, -1)

    readonly property point caretPoint: {
        void root.width;
        void root.height;
        void search.input.width;
        return search.input.mapToItem(root,
            search.input.cursorRectangle.x + search.input.cursorRectangle.width / 2,
            search.input.cursorRectangle.y + search.input.cursorRectangle.height / 2);
    }
    readonly property real caretX: caretPoint.x
    readonly property real caretY: caretPoint.y

    ameForm: "caret"
    amePoint: Qt.point(caretX, caretY)

    readonly property string usageFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/launcher-usage.json"

    readonly property var allEntries: {
        var src = DesktopEntries.applications.values;
        var out = [{ id: "island-calculator", name: "Calculatrice", genericName: "Calculette", comment: "Calculs et conversions",
            keywords: ["calc", "calcul", "calculette", "calculatrice", "calculator"], icon: "accessories-calculator", noDisplay: false }];
        for (var i = 0; i < src.length; i++)
            if (src[i] && !src[i].noDisplay) out.push(src[i]);
        return out;
    }
    /**
     * Fenêtres déjà ouvertes : id de l'entrée .desktop → adresse de la fenêtre
     * Hyprland. Appariement par classe de fenêtre (= id du .desktop,
     * StartupWMClass ou nom de l'exécutable). Les espaces spéciaux (scratchpads,
     * minimisées) sont ignorés : ils ont leurs propres raccourcis.
     */
    /** Classe de fenêtre → adresse (fenêtres normales) et → nom du
     *  scratchpad (espaces spéciaux, hors « minimized »). */
    readonly property var windowIndex: {
        var normal = {}, special = {};
        var tl = Hyprland.toplevels.values;
        for (var i = 0; i < tl.length; i++) {
            var o = tl[i] ? tl[i].lastIpcObject : null;
            if (!o || !o.address || !o.workspace)
                continue;
            var ws = String(o.workspace.name);
            var isSpecial = ws.indexOf("special:") === 0;
            if (isSpecial && ws === "special:minimized")
                continue;
            var addr = String(o.address).indexOf("0x") === 0 ? String(o.address) : "0x" + o.address;
            if (!isSpecial) {
                // Toutes les fenêtres de la classe (pas seulement la première) : { addr, title, ws, hist }
                // hist = focusHistoryID Hyprland (0 = la fenêtre active, 1 = la précédente…).
                var win = { addr: addr, title: String(o.title || ""), ws: ws, hist: (typeof o.focusHistoryID === "number") ? o.focusHistoryID : 9999 };
                [o["class"], o.initialClass].forEach(function (c) {
                    if (!c) return;
                    var k = String(c).toLowerCase();
                    var arr = normal[k] || (normal[k] = []);
                    if (!arr.some(function (w) { return w.addr === addr; })) arr.push(win);
                });
            } else {
                var val = ws.slice("special:".length);
                [o["class"], o.initialClass].forEach(function (c) {
                    if (c && !special[String(c).toLowerCase()]) special[String(c).toLowerCase()] = val;
                });
            }
        }
        return { normal: normal, special: special };
    }
    /** Fenêtre à montrer pour une appli ouverte : si l'appli a la fenêtre active, la suivante (ordre stable
     *  bureau puis adresse, en boucle) ; sinon la plus récemment utilisée. */
    function pickWindow(wins) {
        if (!wins || !wins.length) return "";
        if (wins.length === 1) return wins[0].addr;
        var stable = wins.slice().sort(function (a, b) {
            return String(a.ws).localeCompare(String(b.ws), "fr", { numeric: true }) || String(a.addr).localeCompare(String(b.addr));
        });
        var cur = -1;
        for (var i = 0; i < stable.length; i++) if (stable[i].hist === 0) cur = i;
        if (cur >= 0) return stable[(cur + 1) % stable.length].addr;
        return wins.slice().sort(function (a, b) { return a.hist - b.hist; })[0].addr;
    }
    function focusWindow(addr) {
        Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.focus({ window = \"address:" + addr + "\" })"]);
    }
    /** Entrée .desktop → valeur trouvée dans `byClass` (même appariement
     *  pour les fenêtres normales et les scratchpads). */
    function matchEntries(byClass) {
        var out = {};
        for (var k = 0; k < allEntries.length; k++) {
            var e = allEntries[k];
            if (!e || !e.id) continue;
            // Nom de l'exécutable seulement en dernier recours : une appli web
            // (brave --app=…, StartupWMClass propre) ne doit pas passer pour
            // « ouverte » dès que le navigateur l'est.
            var cmd = e.command || [];
            var webApp = !!e.startupClass || cmd.some(function (a) { return String(a).indexOf("--app") === 0; });
            var exe = !webApp && cmd.length ? String(cmd[0]).split("/").pop() : "";
            var keys = [e.id, e.startupClass, exe];
            for (var j = 0; j < keys.length; j++) {
                var a = keys[j] ? byClass[String(keys[j]).toLowerCase()] : undefined;
                if (a) { out[e.id] = a; break; }
            }
        }
        return out;
    }
    /**
     * Fenêtres déjà ouvertes : id de l'entrée .desktop → adresse de la fenêtre
     * Hyprland. Appariement par classe de fenêtre (= id du .desktop,
     * StartupWMClass ou nom de l'exécutable).
     */
    readonly property var running: matchEntries(windowIndex.normal)
    /** Applis ouvertes dans un scratchpad : id .desktop → nom du scratchpad
     *  (étiquette « ouverte (scratchpad) », Entrée l'affiche). */
    readonly property var scratch: matchEntries(windowIndex.special)
    function isRunning(e) { return !!(e && e.id && (root.running[e.id] || root.scratch[e.id])); }

    // ── Modes du lanceur (comme pocket-dots) : le premier caractère choisit ce qu'on cherche.
    //    (rien) applis · calculatrice · minuteur (« 10m ») ;  #  presse-papiers ;  @  fenêtres ouvertes ;  >  actions.
    //    /  fichiers (find dans le dossier personnel) ;  !  recherche web (« !y lofi », « !w chat ») ; sinon une ligne
    //    « Rechercher sur Brave » en bas de liste.
    property string mode: "apps"
    readonly property var modeLabels: ({ clip: "Presse-papiers", win: "Fenêtres ouvertes", act: "Actions", files: "Fichiers" })
    /** Sélecteur de fenêtres (Alt+Tab) : mode « win » trié par récence, validé au relâchement d'Alt. */
    property bool switcher: false
    /** Dossier des applis ouvertes dépliées avec Tab (id de l'entrée), "" = rien de déplié. */
    property string expandedId: ""
    function setMode(m) {
        root.mode = m;
        root.switcher = false;
        root.expandedId = "";
        root.calcMode = false;
        search.text = "";
        root.query = "";
        root.selectedIndex = 0;
        root.fileResults = [];
        if (m === "clip") Cliphist.refresh();
        if (m === "win") Hyprland.refreshToplevels();
        Qt.callLater(root.focusField);
    }

    // ── Sélecteur de fenêtres (Alt+Tab) ──
    property bool switcherInit: false
    property int switcherDir: 1
    function pickSwitcherStart() {
        var n = root.results.length;
        root.selectedIndex = n <= 1 ? 0 : (root.switcherDir > 0 ? 1 : n - 1);
        list.positionViewAtIndex(root.selectedIndex, ListView.Contain);
    }
    /** Ouvre (ou, déjà ouvert, fait avancer) le sélecteur : dir = +1 suivante dans l'historique, -1 précédente. */
    function enterSwitcher(dir) {
        root.mode = "win";
        root.switcher = true;
        root.expandedId = "";
        root.calcMode = false;
        search.text = "";
        root.query = "";
        root.fileResults = [];
        root.switcherDir = dir;
        root.switcherInit = true;
        Hyprland.refreshToplevels();
        root.pickSwitcherStart();
        switcherTimer.restart();
        Qt.callLater(root.focusField);
    }
    function switchStep(dir) {
        if (!root.switcher) { root.enterSwitcher(dir); return; }
        root.switcherInit = false;
        var n = root.results.length;
        if (n === 0) return;
        root.selectedIndex = (root.selectedIndex + dir + n) % n;
        list.positionViewAtIndex(root.selectedIndex, ListView.Contain);
    }
    /** Après 450 ms : fin du calage sur la fenêtre précédente ; si Alt est déjà relâché (appui bref), on bascule tout de suite. */
    Timer {
        id: switcherTimer
        interval: 450
        onTriggered: {
            root.switcherInit = false;
            if (root.switcher && !(Qt.application.keyboardModifiers & Qt.AltModifier))
                root.activate(false);
        }
    }
    Connections {
        target: LauncherCtl
        function onSwitchRequest(dir) { if (root.active) root.switchStep(dir); }
    }

    // ── Recherche de fichiers (préfixe « / ») ──
    property var fileResults: []
    property bool fileBusy: false
    property string fileQuery: ""
    Timer { id: fileTimer; interval: 220; onTriggered: root.runFiles() }
    function globEscape(s) { return s.replace(/[\\*?\[\]]/g, "\\$&"); }
    function runFiles() {
        var q = root.query.trim();
        fileProc.running = false;
        if (q.length < 2) { root.fileResults = []; root.fileBusy = false; return; }
        root.fileQuery = q;
        root.fileBusy = true;
        fileProc.command = ["sh", "-c",
            "timeout 5 find \"$HOME\" -maxdepth 7 \\( -name '.*' -o -name node_modules -o -name __pycache__ -o -name target -o -name snap \\) -prune -o -mindepth 1 -iname \"*$1*\" -printf '%y %p\\n' 2>/dev/null | head -400",
            "_", root.globEscape(q)];
        fileProc.running = true;
    }
    Process {
        id: fileProc
        stdout: StdioCollector { onStreamFinished: root.parseFiles(this.text) }
    }
    function fileIcon(path, isDir) {
        if (isDir) return "folder";
        var ext = (path.split(".").pop() || "").toLowerCase();
        if (/^(png|jpe?g|gif|webp|svg|bmp|avif)$/.test(ext)) return "image-x-generic";
        if (/^(mp4|mkv|webm|avi|mov)$/.test(ext)) return "video-x-generic";
        if (/^(mp3|flac|ogg|opus|wav|m4a)$/.test(ext)) return "audio-x-generic";
        if (ext === "pdf") return "application-pdf";
        if (/^(zip|7z|rar|tar|gz|xz|zst|bz2)$/.test(ext)) return "package-x-generic";
        return "text-x-generic";
    }
    function shortDir(dir) {
        var home = Quickshell.env("HOME");
        var d = dir.indexOf(home) === 0 ? "~" + dir.slice(home.length) : dir;
        return d.length > 30 ? "…" + d.slice(d.length - 29) : d;
    }
    function parseFiles(text) {
        if (root.mode !== "files" || root.fileQuery !== root.query.trim()) return;
        var q = Fuzzy.fold(root.fileQuery), rows = [];
        String(text).split("\n").forEach(function (line) {
            if (line.length < 3) return;
            var isDir = line.charAt(0) === "d", path = line.slice(2);
            var cut = path.lastIndexOf("/"), base = path.slice(cut + 1), dir = path.slice(0, cut) || "/";
            var bf = Fuzzy.fold(base), tier = bf.indexOf(q) === 0 ? 0 : Fuzzy.matchName(base, q).tier <= 1 ? 1 : 2;
            rows.push({ path: path, base: base, dir: dir, isDir: isDir, tier: tier, depth: path.split("/").length });
        });
        rows.sort(function (a, b) {
            return (a.tier - b.tier) || ((b.isDir ? 1 : 0) - (a.isDir ? 1 : 0)) || (a.depth - b.depth) || (a.base.length - b.base.length) || a.path.localeCompare(b.path);
        });
        root.fileResults = rows.slice(0, 60).map(function (r) {
            return { id: "file:" + r.path, name: r.base, icon: root.fileIcon(r.path, r.isDir), glyph: r.isDir ? "folder" : "paperclip",
                     tag: root.shortDir(r.dir), tagPlain: true,
                     run: function () { Quickshell.execDetached(["xdg-open", r.path]); },
                     runAlt: function () { Quickshell.execDetached(["thunar", r.isDir ? r.path : r.dir]); } };
        });
        root.fileBusy = false;
    }

    // ── Recherche web : Brave Search, ou un moteur choisi avec « !… » ──
    readonly property var bangs: [
        { k: ["y", "yt"], name: "YouTube", glyph: "youtube", url: "https://www.youtube.com/results?search_query=%s" },
        { k: ["w", "wp"], name: "Wikipédia", glyph: "book-open", url: "https://fr.wikipedia.org/w/index.php?search=%s" },
        { k: ["aw"], name: "ArchWiki", glyph: "book-open", url: "https://wiki.archlinux.org/index.php?search=%s" },
        { k: ["aur"], name: "AUR", glyph: "package", url: "https://aur.archlinux.org/packages?K=%s" },
        { k: ["pkg"], name: "Paquets Arch", glyph: "package", url: "https://archlinux.org/packages/?q=%s" },
        { k: ["m", "map"], name: "OpenStreetMap", glyph: "map-pin", url: "https://www.openstreetmap.org/search?query=%s" },
        { k: ["i", "img"], name: "Images Brave", glyph: "image", url: "https://search.brave.com/images?q=%s" },
        { k: ["b"], name: "Brave Search", glyph: "globe", url: "https://search.brave.com/search?q=%s" },
        { k: ["g"], name: "Google", glyph: "search", url: "https://www.google.com/search?q=%s" },
        { k: ["ddg"], name: "DuckDuckGo", glyph: "search", url: "https://duckduckgo.com/?q=%s" },
        { k: ["wr"], name: "WordReference (fr → en)", glyph: "language", url: "https://www.wordreference.com/fren/%s" },
        { k: ["tr"], name: "Traduire en français", glyph: "language", url: "https://translate.google.com/?sl=auto&tl=fr&text=%s" }
    ]
    readonly property string defaultSearch: "https://search.brave.com/search?q=%s"
    /** Ouvre l'adresse dans Brave (profil « Cours » quand le mode cours est actif). */
    function openUrl(url) {
        var cmd = ["brave-origin"];
        if (Cours.active) cmd.push("--profile-directory=Profile 1");
        cmd.push(url);
        Quickshell.execDetached(cmd);
    }
    function webRun(tpl, text) {
        return function () { root.openUrl(tpl.replace("%s", encodeURIComponent(text))); };
    }
    function webEntry(text) {
        return { id: "web:" + text, name: "Rechercher « " + text + " » sur Brave", glyph: "globe", tag: "", tagPlain: true,
                 run: root.webRun(root.defaultSearch, text) };
    }
    /** Requête commençant par « ! » : suggestions de moteurs, puis la recherche. null si ce n'est pas un « ! ». */
    function bangResults(raw) {
        var m = /^\s*!(\S*)(\s+)?(.*)$/.exec(raw);
        if (!m) return null;
        var key = m[1].toLowerCase(), spaced = m[2] !== undefined, rest = m[3].trim();
        var exact = null, i, j;
        for (i = 0; i < root.bangs.length && !exact; i++)
            for (j = 0; j < root.bangs[i].k.length; j++)
                if (root.bangs[i].k[j] === key) { exact = root.bangs[i]; break; }
        if (exact && spaced) {
            if (!rest) return [{ id: "bang:" + key, name: exact.name + " : tapez votre recherche", glyph: exact.glyph, tag: "", tagPlain: true, stay: true, run: function () {} }];
            return [{ id: "bang:" + key + ":" + rest, name: exact.name + " : « " + rest + " »", glyph: exact.glyph, tag: "", tagPlain: true, run: root.webRun(exact.url, rest) }];
        }
        if (spaced && !exact) return [root.webEntry(raw.trim())];
        var out = [];
        for (i = 0; i < root.bangs.length; i++) {
            var b = root.bangs[i], hit = false;
            for (j = 0; j < b.k.length; j++) if (b.k[j].indexOf(key) === 0) hit = true;
            if (hit) out.push({ id: "bang:" + b.k[0], name: "!" + b.k[0] + "   " + b.name, glyph: b.glyph, tag: b.k.length > 1 ? "!" + b.k.slice(1).join(" !") : "", tagPlain: true,
                                stay: true, fill: "!" + b.k[0] + " ", run: function () {} });
        }
        return out;
    }
    /** « github.com/x », « https://… » : une ligne pour l'ouvrir telle quelle. */
    function urlEntry(text) {
        var t = text.trim();
        if (!/^(https?:\/\/|www\.)\S+$/i.test(t)) return null;
        var url = /^https?:\/\//i.test(t) ? t : "https://" + t;
        return { id: "url:" + url, name: "Ouvrir " + t, glyph: "link", tag: "", tagPlain: true, run: function () { root.openUrl(url); } };
    }
    /** Applis ouvertes avec plusieurs fenêtres : Tab déplie une ligne par fenêtre sous l'appli. */
    function expandWindows(list) {
        if (!root.expandedId) return list;
        var out = [];
        for (var i = 0; i < list.length; i++) {
            var e = list[i];
            out.push(e);
            if (e && e.id === root.expandedId) {
                var wins = (root.running[e.id] || []).slice().sort(function (a, b) { return a.hist - b.hist; });
                if (wins.length > 1) wins.forEach(function (w) {
                    out.push({ id: "win:" + w.addr, name: w.title || e.name, icon: e.icon, glyph: "app-window", child: true,
                               tag: "bureau " + w.ws, ws: w.ws, special: false, addr: w.addr, run: null });
                });
            }
        }
        return out;
    }
    function toggleExpand() {
        var e = root.results[root.selectedIndex];
        if (!e) return;
        if (e.child) {
            // Sur une fenêtre dépliée : replier et revenir sur l'appli.
            for (var i = root.selectedIndex - 1; i >= 0; i--)
                if (!root.results[i].child) { root.expandedId = ""; root.selectedIndex = i; return; }
            root.expandedId = "";
            return;
        }
        var wins = e.id ? root.running[e.id] : null;
        root.expandedId = (wins && wins.length > 1 && root.expandedId !== e.id) ? e.id : "";
    }
    readonly property string islandDir: Quickshell.env("HOME") + "/.config/quickshell/dynamique-island"
    function ipcCall(fn, args) {
        Quickshell.execDetached(["qs", "-p", root.islandDir, "ipc", "call", "dynamique-island", fn].concat(args || []));
    }
    function textHas(hay, q) { return String(hay || "").toLowerCase().indexOf(q) >= 0; }

    readonly property var clipResults: {
        var q = query.trim().toLowerCase();
        return Cliphist.entries.filter(function (e) { return !q || textHas(e.preview, q) || (e.isImage && "image".indexOf(q) >= 0); }).slice(0, 60).map(function (e) {
            return { id: "clip:" + e.id, name: e.isImage ? "Image" : String(e.preview).replace(/\s+/g, " ").trim().slice(0, 160),
                     glyph: e.isImage ? "image" : "clipboard", thumb: e.isImage ? e.thumb : "", tag: "",
                     run: function () { Cliphist.copy(e); } };
        });
    }
    readonly property var winResults: {
        var q = Fuzzy.fold(query).trim(), out = [];
        var tl = Hyprland.toplevels.values;
        for (var i = 0; i < tl.length; i++) {
            var o = tl[i] ? tl[i].lastIpcObject : null;
            if (!o || !o.address || !o.workspace) continue;
            var ws = String(o.workspace.name), special = ws.indexOf("special:") === 0;
            if (q && Fuzzy.fold(o.title).indexOf(q) < 0 && Fuzzy.fold(o["class"]).indexOf(q) < 0) continue;
            var addr = String(o.address).indexOf("0x") === 0 ? String(o.address) : "0x" + o.address;
            out.push({ id: "win:" + addr, name: String(o.title || o["class"] || ""), icon: String(o["class"] || "").toLowerCase(), glyph: "app-window",
                       tag: special ? ws.slice(8) : "bureau " + ws, ws: ws, special: special, addr: addr, run: null,
                       hist: (typeof o.focusHistoryID === "number") ? o.focusHistoryID : 9999 });
        }
        // Les plus récemment utilisées d'abord (la fenêtre active en tête, la précédente juste dessous).
        out.sort(function (a, b) { return a.hist - b.hist; });
        return out;
    }
    // ── Machines virtuelles (« vm » dans le champ) : démarrer, rouvrir, éteindre ──
    readonly property bool vmQuery: root.mode === "apps" && /^vm(\s|$)/i.test(root.query)
    property var vmList: []
    onVmQueryChanged: if (vmQuery && !vmProc.running) vmProc.running = true
    Process {
        id: vmProc
        command: ["sh", "-c", "vmrun list 2>/dev/null | tail -n +2; echo ---; find \"$HOME/vmware\" -maxdepth 2 -name '*.vmx' | sort"]
        stdout: StdioCollector {
            onStreamFinished: {
                var parts = this.text.split("---\n");
                var on = (parts[0] || "").split("\n");
                root.vmList = (parts[1] || "").split("\n").filter(function (l) { return l.length > 0; }).map(function (path) {
                    return { path: path, name: path.slice(path.lastIndexOf("/") + 1, -4), running: on.indexOf(path) >= 0 };
                });
            }
        }
    }
    function vmResults() {
        var q = Fuzzy.fold(root.query.slice(2)).trim();
        var out = root.vmList.filter(function (v) { return !q || Fuzzy.fold(v.name).indexOf(q) >= 0; }).map(function (v) {
            return { id: "vm:" + v.path, name: v.name, glyph: "monitor", tagPlain: true,
                     tag: v.running ? "en marche · Maj : éteint" : "éteinte",
                     run: function () { Quickshell.execDetached(v.running ? ["vmware", v.path] : ["vmware", "-x", v.path]); },
                     runAlt: v.running ? function () { Quickshell.execDetached(["vmrun", "-T", "ws", "stop", v.path, "soft"]); } : undefined };
        });
        return out;
    }

    readonly property var actionList: [
        { name: "Réglages", glyph: "cog", go: function () { root.ipcCall("settings"); } },
        { name: "Vue d'ensemble des bureaux", glyph: "grid", go: function () { root.ipcCall("overview", [FocusMon.name]); } },
        { name: "Alimentation : verrouiller, veille, éteindre…", glyph: "power", go: function () { root.ipcCall("power", [FocusMon.name]); } },
        { name: "Ne pas déranger : " + (Flags.dnd ? "activé" : "désactivé"), glyph: "dnd", go: function () { Flags.dnd = !Flags.dnd; } },
        { name: "Garder éveillé : " + (Flags.keepAwake ? "activé" : "désactivé"), glyph: "awake", go: function () { Flags.keepAwake = !Flags.keepAwake; } },
        { name: "Filtre de nuit : basculer", glyph: "moon", night: true, go: function () { NightLight.toggleNow(); } },
        { name: "Mode cours : " + (Cours.active ? "actif (quitter)" : "inactif (activer)"), glyph: "school", go: function () { Cours.toggle(); } },
        { name: "Mode TP réseau : Packet Tracer, note et dossier", glyph: "school", go: function () { Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/cours/mode-tp.sh"]); } },
        { name: "Machines virtuelles", glyph: "monitor", stay: true, go: function () { root.setMode("apps"); search.text = "vm "; } },
        { name: "Vider les caches (Spotify, npm, miniatures)", glyph: "trash", go: function () { Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/outils/vider-caches.sh", "vider"]); } },
        { name: "Calendrier", glyph: "calendar", go: function () { root.ipcCall("calendar", [FocusMon.name]); } },
        { name: "Notifications", glyph: "bell", go: function () { root.ipcCall("notifCenter", [FocusMon.name]); } },
        { name: "Dernière capture", glyph: "camera", go: function () { root.ipcCall("lastShot", [FocusMon.name]); } },
        { name: "Pipette de couleur", glyph: "droplet", go: function () { Shot.pick(); } },
        { name: "Calculatrice", glyph: "gauge", stay: true, go: function () { root.enterCalc(); } },
        { name: "Presse-papiers", glyph: "clipboard", stay: true, go: function () { root.setMode("clip"); } },
        { name: "Fenêtres ouvertes", glyph: "app-window", stay: true, go: function () { root.setMode("win"); } }
    ]
    readonly property var actResults: {
        var q = query.trim().toLowerCase();
        return root.actionList.filter(function (a) { return (!a.night || !Cours.active) && (!q || textHas(a.name, q)); }).map(function (a) {
            return { id: "act:" + a.name, name: a.name, glyph: a.glyph, tag: "", stay: !!a.stay, run: a.go };
        });
    }

    /** Classement fuzzy, puis les applis ouvertes remontent (à pertinence égale
     *  quand on tape, en tête de liste quand la recherche est vide). */
    readonly property var results: {
        if (root.calcMode) return [];
        if (root.mode === "clip") return root.clipResults;
        if (root.mode === "win") return root.winResults;
        if (root.mode === "act") return root.actResults;
        if (root.mode === "files") return root.fileResults;
        if (root.vmQuery) return root.vmResults();
        var bang = root.bangResults(query);
        if (bang) return bang;
        // Paliers de pertinence, applis ouvertes d'abord à égalité, puis mémoire de la requête, usage récent, alphabétique.
        var out = root.expandWindows(Fuzzy.rank(allEntries, query, usage, root.isRunning));
        var q = query.trim();
        var url = root.urlEntry(q);
        if (url) out.unshift(url);
        // Dernière ligne : chercher la saisie sur le web (sauf calcul ou conversion en cours).
        if (q.length >= 2 && !root.calc.ok && !root.curQuery) out.push(root.webEntry(q));
        return out;
    }

    function focusField() { search.input.forceActiveFocus(); }

    function enterCalc() {
        root.calcMode = true;
        search.text = "";
        root.query = "";
        Qt.callLater(root.focusField);
    }
    function leaveCalc() {
        root.calcMode = false;
        search.text = "";
        root.query = "";
        root.selectedIndex = 0;
        Qt.callLater(root.focusField);
    }

    function move(delta) {
        if (results.length === 0)
            return;
        selectedIndex = Math.max(0, Math.min(results.length - 1, selectedIndex + delta));
        list.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    /** Entrée : bascule vers la fenêtre si l'appli est déjà ouverte.
     *  Maj+Entrée (ou clic molette) : nouvelle instance quand même. */
    function activate(forceNew) {
        if (root.calcActive) {
            root.copyResult();
            return;
        }
        if (results.length > 0 && selectedIndex >= 0 && selectedIndex < results.length && results[selectedIndex].id === "island-calculator") {
            root.enterCalc();
            return;
        }
        if (results.length === 0 || selectedIndex < 0 || selectedIndex >= results.length)
            return;
        var entry = results[selectedIndex];
        // Suggestion de moteur (« !y ») : on complète le champ au lieu d'agir.
        if (entry && entry.fill !== undefined) {
            search.text = entry.fill;
            search.input.cursorPosition = entry.fill.length;
            return;
        }
        // Entrées des modes # @ / > ! et minuteur : une action, pas une appli.
        if (entry && (entry.run || entry.addr)) {
            if (entry.addr) {
                if (entry.special) Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.workspace.toggle_special(\"" + entry.ws.slice(8) + "\")"]);
                else root.focusWindow(entry.addr);
            } else if (forceNew && entry.runAlt) entry.runAlt();
            else entry.run();
            if (!entry.stay) root.requestClose();
            return;
        }
        if (entry) {
            if (entry.id) {
                // Compteur global + requête tapée : « f » finit par mener à Firefox si on le choisit après « f ».
                root.usage = Fuzzy.recordLaunch(root.usage, entry.id, root.mode === "apps" ? root.query : "", Date.now());
                usageStore.setText(JSON.stringify(root.usage));
            }
            var addr = root.pickWindow(root.running[entry.id]);
            var sp = root.scratch[entry.id];
            if (addr && !forceNew)
                root.focusWindow(addr);
            else if (sp && !forceNew)
                Quickshell.execDetached(["hyprctl", "dispatch", "hl.dsp.workspace.toggle_special(\"" + sp + "\")"]);
            else
                entry.execute();
        }
        root.requestClose();
    }

    onActiveChanged: {
        if (active) {
            mode = "apps";
            switcher = false;
            expandedId = "";
            fileResults = [];
            calcMode = false;
            query = "";
            search.text = "";
            selectedIndex = 0;
            Hyprland.refreshToplevels();
            Qt.callLater(root.focusField);
            // Ouvert par Alt+Tab : directement le sélecteur de fenêtres.
            if (LauncherCtl.pending === "switch") {
                LauncherCtl.pending = "";
                root.enterSwitcher(LauncherCtl.dir);
            }
        } else {
            switcher = false;
            switcherTimer.stop();
        }
    }
    onResultsChanged: {
        if (switcherInit && switcher && results.length > 0) {
            root.pickSwitcherStart();
        } else if (selectedIndex >= results.length) {
            selectedIndex = 0;
        }
        editIndex = -1;
    }

    FileView {
        id: usageStore
        path: root.usageFile
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }

    Component.onCompleted: {
        var raw = usageStore.text();
        try {
            var parsed = raw && raw.length ? JSON.parse(raw) : ({});
            root.usage = Fuzzy.migrate(parsed, Date.now());
            // Ancien format (simples compteurs) : réécrit une fois au nouveau.
            for (var k in parsed) if (typeof parsed[k] === "number") { usageStore.setText(JSON.stringify(root.usage)); break; }
        } catch (e) {
            root.usage = ({});
        }
        root.parseFx(fxStore.text());
    }

    SearchField {
        id: search
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        s: root.s
        placeholder: root.calcMode ? "Calcul : 12 × 7, (3 + 4) × 2, 15 %" : root.mode !== "apps" ? root.modeLabels[root.mode] + " · Retour arrière pour revenir" : "Rechercher une appli · # presse-papiers · @ fenêtres · > actions · / fichiers · ! web · vm"
        onTextChanged: {
            // Préfixes : # presse-papiers, @ fenêtres, > actions (« > calcul » ouvre toujours la calculatrice). Le préfixe est consommé :
            // le champ se vide et le nom du mode prend sa place dans l'invite.
            if (!root.calcMode && root.mode === "apps" && text.length > 0 && "#@>/".indexOf(text.charAt(0)) >= 0) {
                var rest = text.slice(1).replace(/^\s+/, "");
                if (text.charAt(0) === ">" && (/^calc(ul(atrice|ette|ator)?)?$/i.test(rest) || Calc.evaluate(rest).ok)) {
                    if (/^calc/i.test(rest)) rest = "";
                    root.calcMode = true;
                    search.text = rest;
                    return;
                }
                root.setMode(text.charAt(0) === "#" ? "clip" : text.charAt(0) === "@" ? "win" : text.charAt(0) === "/" ? "files" : "act");
                search.text = rest;
                return;
            }
            root.query = text;
            root.selectedIndex = 0;
        }
        onMoved: (d) => root.move(d)
        onAccepted: root.activate(false)
        onKeyReleased: (e) => {
            // Sélecteur Alt+Tab : relâcher Alt valide la fenêtre choisie.
            if (root.switcher && e.key === Qt.Key_Alt) {
                root.activate(false);
                e.accepted = true;
            }
        }
        onKeyPressed: (e) => {
            if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {
                var back = e.key === Qt.Key_Backtab || (e.modifiers & Qt.ShiftModifier);
                if (root.switcher) root.switchStep(back ? -1 : 1);
                else if (root.mode === "apps" && !back) root.toggleExpand();
                e.accepted = true;
                return;
            }
            if (root.calcMode && e.key === Qt.Key_Backspace && search.text.length === 0) {
                root.leaveCalc();
                e.accepted = true;
                return;
            }
            if (root.mode !== "apps" && e.key === Qt.Key_Backspace && search.text.length === 0) {
                root.setMode("apps");
                e.accepted = true;
                return;
            }
            if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && (e.modifiers & Qt.ShiftModifier)) {
                root.activate(true);
                e.accepted = true;
            }
        }
        onDismissed: { if (root.switcher) root.requestClose(); else if (root.calcMode) root.leaveCalc(); else if (root.mode !== "apps") root.setMode("apps"); else root.requestClose(); }
    }

    Rectangle {
        id: divider
        anchors.top: search.bottom
        anchors.topMargin: 8 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Ui.flat ? "transparent" : Theme.hair
    }

    Item {
        id: calcRow
        visible: root.calcActive
        anchors.top: divider.bottom
        anchors.topMargin: 6 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? 44 * root.s : 0

        Rectangle {
            anchors.fill: parent
            radius: 8 * root.s
            color: Theme.frameBg
            border.width: 1
            border.color: Theme.frameBorder
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.copyResult()
        }

        Item {
            anchors.fill: parent
            anchors.leftMargin: 12 * root.s
            anchors.rightMargin: 12 * root.s

            Column {
                anchors.left: parent.left
                anchors.right: copyHint.left
                anchors.rightMargin: 8 * root.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1 * root.s

                Text {
                    width: parent.width
                    text: root.calc.ok ? "= " + root.calc.display : "Tapez un calcul"
                    color: Theme.bright
                    font.family: Theme.font
                    font.pixelSize: 15 * root.s
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: root.calc.ok ? (root.calc.note || root.query) : (root.calcMode ? "Retour arrière : revenir aux applis" : root.query)
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 10.5 * root.s
                    elide: Text.ElideRight
                }
            }

            Text {
                id: copyHint
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: root.calc.ok
                text: root.calcCopied ? "copié" : "↵ copier"
                color: root.calcCopied ? Theme.dim : Theme.vermLit
                font.family: Theme.font
                font.pixelSize: 11 * root.s
            }
        }
    }

    Text {
        anchors.centerIn: list
        visible: root.results.length === 0 && !root.calcActive
        text: root.mode === "files" ? (root.query.trim().length < 2 ? "Tapez au moins 2 lettres" : root.fileBusy ? "Recherche…" : "Aucun fichier trouvé") : root.query.length || root.mode !== "apps" ? "Aucun résultat" : "Aucune appli trouvée"
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 10.5 * root.s
    }

    ListView {
        id: list
        anchors.top: root.calcActive ? calcRow.bottom : divider.bottom
        anchors.topMargin: 6 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: 5 * root.s
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.results.length

        delegate: Item {
            id: appRow
            required property int index
            width: list.width
            height: 38 * root.s

            readonly property var entry: root.results[index]
            readonly property bool selected: index === root.selectedIndex
            readonly property bool isAppImage: entry && entry.id && entry.id.indexOf("pill-") === 0
            readonly property bool isRunning: root.isRunning(entry)
            readonly property bool editing: root.editIndex === index && isAppImage
            property bool armed: false
            onEditingChanged: if (!editing) armed = false

            Rectangle {
                anchors.fill: parent
                radius: Ui.material ? 12 * root.s : 9 * root.s
                visible: appRow.selected || rowArea.containsMouse
                // Ligne survolée / sélectionnée : couleur d'accent matugen / pywal, comme les tuiles actives
                // de la carte Wi-Fi et de la carte débit VPN.
                color: appRow.selected ? Ui.tileOn : Qt.alpha(Theme.wash, 0.03)
                border.width: appRow.selected && !Ui.flat ? 1 : 0
                border.color: Ui.tileOnEdge
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }

            MouseArea {
                id: rowArea
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: (m) => {
                    var g = rowArea.mapToItem(null, m.x, m.y);
                    if (g.x !== root.lastPointer.x || g.y !== root.lastPointer.y) {
                        root.lastPointer = Qt.point(g.x, g.y);
                        root.selectedIndex = appRow.index;
                    }
                }
                onClicked: (m) => {
                    if (m.button === Qt.RightButton) {
                        if (appRow.isAppImage)
                            root.editIndex = appRow.editing ? -1 : appRow.index;
                        return;
                    }
                    if (appRow.editing)
                        return;
                    root.selectedIndex = appRow.index;
                    root.activate(m.button === Qt.MiddleButton);
                }
            }

            Item {
                anchors.fill: parent
                // Fenêtres dépliées (Tab) : décalées sous leur appli.
                anchors.leftMargin: (11 + (appRow.entry && appRow.entry.child ? 22 : 0)) * root.s
                anchors.rightMargin: 11 * root.s

                Rectangle {
                    id: iconBg
                    anchors.verticalCenter: parent.verticalCenter
                    width: 22 * root.s
                    height: 22 * root.s
                    radius: 4 * root.s
                    color: Qt.rgba(1, 1, 1, 0.05)
                    visible: !(icon.status === Image.Ready && icon.source != "")
                    GlyphIcon {
                        anchors.centerIn: parent
                        width: 15 * root.s
                        height: 15 * root.s
                        visible: !!(appRow.entry && appRow.entry.glyph) && !(icon.status === Image.Ready && icon.source != "")
                        forceMaterial: true
                        name: appRow.entry && appRow.entry.glyph ? appRow.entry.glyph : ""
                        color: Theme.cream
                    }
                }
                Image {
                    id: icon
                    anchors.fill: iconBg
                    sourceSize.width: Math.round(40 * root.s)
                    sourceSize.height: Math.round(40 * root.s)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    smooth: true
                    visible: status === Image.Ready && source != ""
                    source: {
                        if (appRow.entry && appRow.entry.thumb)
                            return "file://" + appRow.entry.thumb;
                        if (!appRow.entry || !appRow.entry.icon)
                            return "";
                        var ic = appRow.entry.icon;
                        if (appRow.isAppImage && ic.indexOf("/") === 0)
                            return "file://" + ic;
                        return Quickshell.iconPath(ic, true);
                    }
                }

                GlyphIcon {
                    id: trashGlyph
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    width: appRow.editing ? 16 * root.s : 0
                    height: 16 * root.s
                    visible: appRow.editing
                    stroke: 2
                    name: "trash"
                    color: appRow.armed ? "#e0533f" : Theme.dim

                    MouseArea {
                        anchors.fill: parent
                        anchors.margins: -6 * root.s
                        enabled: appRow.editing
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (!appRow.armed) {
                                appRow.armed = true;
                                return;
                            }
                            var slug = root.appimageSlug(appRow.entry);
                            if (slug) {
                                appimageProc.command = ["bash", root.appimageScript, "remove", slug];
                                appimageProc.running = true;
                            }
                            root.editIndex = -1;
                        }
                    }
                }

                Row {
                    id: runTag
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: trashGlyph.left
                    anchors.rightMargin: appRow.editing ? 8 * root.s : 0
                    spacing: 5 * root.s
                    visible: (appRow.isRunning || !!(appRow.entry && appRow.entry.tag)) && !appRow.editing
                    width: visible ? implicitWidth : 0
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !(appRow.entry && appRow.entry.tagPlain)
                        width: visible ? 6 * root.s : 0
                        height: 6 * root.s
                        radius: height / 2
                        color: Theme.stateGood
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        // Appli ouverte : juste le voyant vert ; « ×N » seulement quand elle a plusieurs fenêtres (Tab les déplie).
                        text: appRow.entry && appRow.entry.tag ? appRow.entry.tag : (appRow.entry && appRow.entry.id && root.running[appRow.entry.id] && root.running[appRow.entry.id].length > 1
                            ? "×" + root.running[appRow.entry.id].length : "")
                        visible: text.length > 0
                        color: appRow.selected ? (Ui.material ? Qt.alpha(Ui.activeText, 0.75) : Theme.subtle) : Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                    }
                }

                /**
                 * Liste réduite au strict nom : flèche ↵ et sous-titre
                 * catégorie retirés, le nom reste seul (plus de description
                 * sous lui). nameText et nameEdit se partagent le même
                 * emplacement, comme avant.
                 */
                Text {
                    id: nameText
                    anchors.left: iconBg.right
                    anchors.leftMargin: 10 * root.s
                    anchors.right: runTag.left
                    anchors.rightMargin: 8 * root.s
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !appRow.editing
                    // Lettres trouvées en gras et en couleur d'accent (apps, fichiers, fenêtres, actions).
                    textFormat: Text.StyledText
                    text: appRow.entry ? Fuzzy.styled(appRow.entry.name, (root.mode === "clip" || appRow.entry.child || root.switcher || (appRow.entry.id && String(appRow.entry.id).indexOf("web:") === 0)) ? "" : root.query,
                        String(appRow.selected && Ui.material ? Ui.tileOnText : Theme.vermLit)) : ""
                    color: appRow.selected && Ui.material ? Ui.tileOnText : Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 13 * root.s
                    font.weight: appRow.selected ? Font.DemiBold : Font.Normal
                    elide: Text.ElideRight
                }
                TextInput {
                    id: nameEdit
                    anchors.left: iconBg.right
                    anchors.leftMargin: 10 * root.s
                    anchors.right: trashGlyph.left
                    anchors.rightMargin: 8 * root.s
                    anchors.verticalCenter: parent.verticalCenter
                    visible: appRow.editing
                    text: appRow.entry ? appRow.entry.name : ""
                    color: Theme.bright
                    font.family: Theme.font
                    font.pixelSize: 13 * root.s
                    selectByMouse: true
                    clip: true
                    onVisibleChanged: if (visible) {
                        selectAll();
                        forceActiveFocus();
                    }
                    onEditingFinished: {
                        var slug = root.appimageSlug(appRow.entry);
                        var nm = nameEdit.text.trim();
                        if (slug && nm.length > 0 && nm !== appRow.entry.name) {
                            appimageProc.command = ["bash", root.appimageScript, "rename", slug, nm];
                            appimageProc.running = true;
                        }
                        root.editIndex = -1;
                    }
                }
            }
        }
    }

    WheelScroller {
        anchors.fill: list
        s: root.s
        flick: list
    }
}
