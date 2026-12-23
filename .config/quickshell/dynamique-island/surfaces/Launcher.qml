pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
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
    // Coins concentriques (22/12/2026) : carte de l'île 22, marge 12, lignes 10, tuile d'icône 6.
    mLeft: 12
    mRight: 12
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
    readonly property real legacyTotalH: 332 * root.s + root.homeH
    readonly property real marginsH: (root.mTop + root.mBottom) * root.s
    readonly property real listTopY: (root.calcActive ? calcRow.y + calcRow.height : suggestRow.y + suggestRow.height) + 6 * root.s
    /** Accueil du lanceur (champ vide, mode applis) : barre de portée des préfixes + rangée de suggestions, qui s'ajoutent à la hauteur d'origine. */
    readonly property bool homeView: root.mode === "apps" && !root.calcMode && root.query.length === 0
    readonly property real homeH: scopeBar.height + scopeBar.anchors.topMargin + suggestRow.height + suggestRow.anchors.topMargin
    readonly property real hintExtra: 0
    readonly property real maxListContentH: legacyTotalH - marginsH - listTopY - hintExtra
    /** Plancher de 2 lignes seulement quand la liste est vraiment vide (pour
     *  que "Aucun resultat" ait la place de respirer) ; des qu'il y a au
     *  moins un resultat reel, une seule ligne suffit — sinon un resultat
     *  unique laissait quand meme une bande vide sous lui jusqu'a la
     *  hauteur de 2 lignes. */
    readonly property real minListContentH: root.results.length === 0
        ? 100 * root.s
        : 38 * root.s
    readonly property real listContentTarget: root.calcActive && root.results.length === 0
        ? 0
        : root.query.length === 0
        ? maxListContentH
        : Math.max(minListContentH, Math.min(maxListContentH, list.contentHeight))

    /** Hauteur du fondu du bas : la ligne suivante dépasse sous lui quand la liste continue. */
    readonly property real fadeH: 26 * root.s
    readonly property bool overflowing: list.contentHeight > maxListContentH + 1
    implicitHeight: listTopY + listContentTarget + hintExtra + (overflowing ? fadeH : 0)

    function keepVisible(i) {
        var top = list.originY + i * 43 * root.s, bottom = top + 38 * root.s;
        // Hauteur une fois l'île ouverte : pendant qu'elle grandit, la liste est encore trop petite.
        var h = Math.max(list.height, listContentTarget + (overflowing ? fadeH : 0));
        var max = list.originY + Math.max(0, list.contentHeight - h);
        if (top < list.contentY) list.contentY = Math.max(list.originY, top);
        else if (bottom > list.contentY + h - fadeH) list.contentY = Math.min(max, bottom - h + fadeH);
    }

    /** Arrivée en cascade des lignes (à l'ouverture et au changement de mode). */
    property real cascade: 1
    function lineIn(i) { return Math.max(0, Math.min(1, cascade * 2.4 - Math.min(i, 8) * 0.17)); }
    SequentialAnimation {
        id: cascadeAnim
        PropertyAction { target: root; property: "cascade"; value: 0 }
        PauseAnimation { duration: Motion.ms(90) }
        NumberAnimation { target: root; property: "cascade"; from: 0; to: 1; duration: Motion.ms(380) }
    }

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
    /** Mode calcul rapide : lancé par l'action « Calcul rapide dans le lanceur » (mode >) ; l'entrée « Calculatrice » des applis ouvre la fenêtre. La ligne de résultat reste affichée même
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

    /** Applis les plus utilisées (poids décroissant des lancements récents), pour la rangée « Suggestions » de l'accueil ; vide s'il y en a moins de 3. */
    readonly property var suggestions: {
        if (!root.homeView) return [];
        var now = Date.now(), arr = [];
        for (var i = 0; i < root.allEntries.length; i++) {
            var e = root.allEntries[i];
            if (!e || !e.id) continue;
            var w = Fuzzy.uses(root.usage, e, now);
            if (w >= 0.8) arr.push({ e: e, w: w });
        }
        arr.sort(function (a, b) { return b.w - a.w; });
        return arr.length < 3 ? [] : arr.slice(0, 5).map(function (x) { return x.e; });
    }
    /** Chemin de l'icône d'une entrée (vignette, AppImage, icône du thème) ; "" si elle n'en a pas. */
    function iconSrc(e) {
        if (!e) return "";
        if (e.thumb) return "file://" + e.thumb;
        if (!e.icon) return "";
        if (e.id && String(e.id).indexOf("pill-") === 0 && e.icon.indexOf("/") === 0) return "file://" + e.icon;
        return Quickshell.iconPath(e.icon, true);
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
        // Entrées de l'île (pas des .desktop) : même glyphe que dans leur fenêtre ; `rec` = compte dans l'usage comme une appli.
        var out = [
            { id: "island-calculator", name: "Calculatrice", genericName: "Calculette", comment: "Calculatrice à touches",
              keywords: ["calc", "calcul", "calculette", "calculatrice", "calculator"], glyph: "calculator", rec: true, noDisplay: false,
              run: function () { root.ipcCall("showWindow", ["calculatrice"]); } },
            { id: "island-ambiance", name: "Ambiance", genericName: "Bruits de fond", comment: "Pluie, forêt, orage, feu de cheminée, café, bruits de fond",
              keywords: ["ambiance", "pluie", "orage", "foret", "ruisseau", "riviere", "vent", "mer", "feu", "cheminee", "cafe", "bruit", "focus", "concentration", "relax", "dormir", "sons", "zen"],
              glyph: "waves", rec: true, noDisplay: false,
              run: function () { root.ipcCall("showWindow", ["ambiance"]); } },
            { id: "island-merge", name: "Fusion vidéo", genericName: "Fusionner des vidéos", comment: "Assembler plusieurs vidéos en une seule",
              keywords: ["fusion", "fusionner", "merge", "concat", "assembler", "joindre", "video", "ffmpeg"], glyph: "merge", rec: true, noDisplay: false,
              run: function () { root.ipcCall("showWindow", ["fusion"]); } },
            { id: "island-archive", name: "Archiver / Extraire", genericName: "Archives", comment: "Créer ou extraire une archive",
              keywords: ["archive", "archiver", "extraire", "extract", "zip", "7z", "tar", "rar", "compresser", "decompresser", "dezipper", "unzip"],
              glyph: "archive", rec: true, noDisplay: false,
              run: function () { root.ipcCall("showWindow", ["archiver"]); } }
        ];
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
        cascadeAnim.restart();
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
        root.keepVisible(root.selectedIndex);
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
        root.keepVisible(root.selectedIndex);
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
    /** Glyphe et teinte (Ui.kindTint) d'un fichier selon son type : dossier, image, vidéo, audio, document, archive, code. */
    function fileKind(path, isDir) {
        if (isDir) return { g: "folder", k: "folder" };
        var ext = (path.split(".").pop() || "").toLowerCase();
        if (/^(png|jpe?g|gif|webp|svg|bmp|avif)$/.test(ext)) return { g: "image", k: "image" };
        if (/^(mp4|mkv|webm|avi|mov)$/.test(ext)) return { g: "video", k: "video" };
        if (/^(mp3|flac|ogg|opus|wav|m4a)$/.test(ext)) return { g: "music", k: "audio" };
        if (/^(pdf|docx?|odt|txt|md|epub)$/.test(ext)) return { g: "note", k: "doc" };
        if (/^(zip|7z|rar|tar|gz|xz|zst|bz2)$/.test(ext)) return { g: "archive", k: "archive" };
        if (/^(qml|js|ts|py|sh|lua|c|cpp|h|rs|go|json|ya?ml|toml|html|css)$/.test(ext)) return { g: "code", k: "code" };
        return { g: "note", k: "doc" };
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
            var fk = root.fileKind(r.path, r.isDir);
            return { id: "file:" + r.path, name: r.base, glyph: fk.g, tintKey: fk.k,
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
        { name: "Calcul rapide dans le lanceur", glyph: "gauge", stay: true, go: function () { root.enterCalc(); } },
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
        root.keepVisible(selectedIndex);
    }

    /** Entrée : bascule vers la fenêtre si l'appli est déjà ouverte.
     *  Maj+Entrée (ou clic molette) : nouvelle instance quand même. */
    function activate(forceNew) {
        if (root.calcActive) {
            root.copyResult();
            return;
        }
        if (results.length === 0 || selectedIndex < 0 || selectedIndex >= results.length)
            return;
        root.launchEntry(results[selectedIndex], forceNew);
    }

    /** Lance une entrée (ligne choisie ou suggestion de l'accueil) : fenêtre déjà ouverte, nouvelle instance, action des modes # @ / > !. */
    function launchEntry(entry, forceNew) {
        // Suggestion de moteur (« !y ») : on complète le champ au lieu d'agir.
        if (entry && entry.fill !== undefined) {
            search.text = entry.fill;
            search.input.cursorPosition = entry.fill.length;
            return;
        }
        // Entrées des modes # @ / > ! et minuteur : une action, pas une appli.
        if (entry && (entry.run || entry.addr)) {
            if (entry.rec) {
                root.usage = Fuzzy.recordLaunch(root.usage, entry.id, root.mode === "apps" ? root.query : "", Date.now());
                usageStore.setText(JSON.stringify(root.usage));
            }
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
            cascadeAnim.restart();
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
        filled: true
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

        // Puce du mode en cours (Presse-papiers, Fenêtres, Calcul…) : un clic ou Retour arrière ramène aux applis. Les préfixes eux-mêmes sont dans la barre de portée sous le champ.
        Row {
            id: chips
            readonly property bool inMode: root.mode !== "apps" || root.calcMode
            visible: inMode
            width: visible ? implicitWidth : 0
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                id: chip
                readonly property string modeGlyph: root.calcMode ? "calculator" : root.mode === "clip" ? "clipboard" : root.mode === "win" ? "app-window" : root.mode === "files" ? "folder" : "bolt"
                height: 22 * root.s
                width: crow.implicitWidth + 18 * root.s
                radius: height / 2
                color: Ui.material ? Ui.deepOn : Ui.tileOn
                border.width: Ui.material ? 0 : 1
                border.color: Ui.tileOnEdge
                Row {
                    id: crow
                    anchors.centerIn: parent
                    spacing: 5 * root.s
                    GlyphIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 11 * root.s
                        height: 11 * root.s
                        name: chip.modeGlyph
                        color: Theme.cream
                        stroke: 2
                        forceMaterial: true
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.calcMode ? "Calcul" : (root.modeLabels[root.mode] || "")
                        color: Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 11 * root.s
                        font.weight: Font.Bold
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "✕"
                        color: Qt.alpha(Theme.cream, 0.6)
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { if (root.calcMode) root.leaveCalc(); else root.setMode("apps"); }
                }
            }
        }
        onAccepted: root.activate(false)
        onKeyReleased: (e) => {
            // Sélecteur Alt+Tab : relâcher Alt valide la fenêtre choisie.
            if (root.switcher && e.key === Qt.Key_Alt) {
                root.activate(false);
                e.accepted = true;
            }
        }
        onKeyPressed: (e) => {
            // Ctrl+1 … Ctrl+5 : lance la suggestion correspondante de l'accueil.
            if ((e.modifiers & Qt.ControlModifier) && e.key >= Qt.Key_1 && e.key <= Qt.Key_5 && root.homeView && root.suggestions.length > 0) {
                var sg = root.suggestions[e.key - Qt.Key_1];
                if (sg) root.launchEntry(sg, false);
                e.accepted = true;
                return;
            }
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

    // Barre de portée : les préfixes # @ > / ! en puces avec icône et nom (champ vide seulement).
    ScopeBar {
        id: scopeBar
        s: root.s
        anchors.top: divider.bottom
        anchors.topMargin: root.homeView ? 8 * root.s : 0
        anchors.left: parent.left
        anchors.right: parent.right
        height: root.homeView ? implicitHeight : 0
        opacity: root.homeView ? 1 : 0
        visible: height > 0.5
        clip: true
        model: [{ k: "#", t: "Presse-papiers", g: "clipboard" }, { k: "@", t: "Fenêtres", g: "app-window" }, { k: ">", t: "Actions", g: "bolt" },
                { k: "/", t: "Fichiers", g: "folder" }, { k: "!", t: "Web", g: "globe" }]
        Behavior on height { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        onPicked: (k) => {
            if (k === "!") { search.text = "!"; root.focusField(); }
            else root.setMode(k === "#" ? "clip" : k === "@" ? "win" : k === "/" ? "files" : "act");
        }
    }

    // Suggestions : les applis les plus utilisées (Ctrl+1 … Ctrl+5).
    SuggestRow {
        id: suggestRow
        readonly property bool shown: root.homeView && root.suggestions.length > 0
        s: root.s
        anchors.top: scopeBar.bottom
        anchors.topMargin: shown ? 6 * root.s : 0
        anchors.left: parent.left
        anchors.right: parent.right
        height: shown ? implicitHeight : 0
        opacity: shown ? 1 : 0
        visible: height > 0.5
        clip: true
        model: root.suggestions.map(function (e) { return { name: e.name, src: root.iconSrc(e), glyph: e.glyph || "" }; })
        Behavior on height { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        onPicked: (i) => { var e = root.suggestions[i]; if (e) root.launchEntry(e, false); }
    }

    // Résultat de calcul ou de conversion : carte avec grand résultat et puce « Copier ».
    CalcCard {
        id: calcRow
        visible: root.calcActive
        s: root.s
        anchors.top: divider.bottom
        anchors.topMargin: 6 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? implicitHeight : 0
        ok: root.calc.ok
        display: root.calc.ok ? String(root.calc.display) : ""
        note: root.calc.ok ? (root.calc.note || root.query) : (root.calcMode ? "Retour arrière : revenir aux applis" : root.query)
        copied: root.calcCopied
        onCopyClicked: root.copyResult()
    }

    EmptyState {
        visible: root.results.length === 0 && !root.calcActive
        anchors.centerIn: list
        width: Math.min(list.width - 16 * root.s, 280 * root.s)
        s: root.s
        compact: true
        glyph: root.mode === "files" ? "folder" : root.mode === "clip" ? "clipboard" : root.mode === "win" ? "app-window" : "search"
        title: root.mode === "files" ? (root.query.trim().length < 2 ? "Tapez au moins 2 lettres" : root.fileBusy ? "Recherche…" : "Aucun fichier trouvé")
            : root.query.length || root.mode !== "apps" ? "Aucun résultat" : "Aucune appli trouvée"
        hint: root.mode === "files" ? (root.query.trim().length < 2 ? "Recherche dans votre dossier personnel." : "")
            : root.mode === "apps" && root.query.length ? "Essayez un autre mot, ou « ! » pour chercher sur le web." : ""
    }

    ListView {
        id: list
        anchors.top: root.calcActive ? calcRow.bottom : suggestRow.bottom
        anchors.topMargin: 6 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        spacing: 5 * root.s
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.results.length
        // Verre liquide : ce sont les lignes qui s'effacent en bas ; une bande de couleur ferait une tache sombre sur le verre.
        layer.enabled: Ui.liquid && root.overflowing && !atYEnd
        layer.effect: MultiEffect {
            autoPaddingEnabled: false
            maskEnabled: true
            maskSource: listFade
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1.0
        }

        SelRow {

            exactRadius: 10
            parent: list.contentItem
            visible: root.results.length > 0
            width: list.width
            height: 38 * root.s
            y: list.originY + root.selectedIndex * 43 * root.s
            s: root.s
            selected: true
            opacity: root.lineIn(root.selectedIndex)
            Behavior on y { NumberAnimation { duration: Motion.ms(170); easing.type: Easing.OutCubic } }
        }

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
            opacity: root.lineIn(index)
            transform: Translate { y: (1 - root.lineIn(appRow.index)) * 10 * root.s }

            SelRow {

                exactRadius: 10
                anchors.fill: parent
                s: root.s
                visible: !appRow.selected && rowArea.containsMouse
                hovered: true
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

                // Tuile d'icône : icône du thème, glyphe, ou monogramme teinté quand l'appli n'en a pas ; teinte par type pour les fichiers.
                IconTile {
                    id: tile
                    anchors.verticalCenter: parent.verticalCenter
                    s: root.s
                    size: 30
                    corner: 6
                    lifted: appRow.selected
                    forceMaterial: true
                    source: root.iconSrc(appRow.entry)
                    glyph: appRow.entry && appRow.entry.glyph ? appRow.entry.glyph : ""
                    seed: appRow.entry ? appRow.entry.name : ""
                    tint: appRow.entry && appRow.entry.tintKey ? Ui.kindTint(appRow.entry.tintKey) : "transparent"
                }

                GlyphIcon {
                    id: trashGlyph
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: capTag.left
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

                // Touche ↵ : montre ce qu'Entrée fait sur la ligne sélectionnée.
                KeyCap {
                    id: capTag
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: parent.right
                    s: root.s
                    visible: appRow.selected && !appRow.editing
                    width: visible ? implicitWidth : 0
                    text: "↵"
                }
                Row {
                    id: runTag
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: trashGlyph.left
                    anchors.rightMargin: appRow.editing || capTag.visible ? 8 * root.s : 0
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
                        color: appRow.selected ? Qt.alpha(Theme.cream, 0.75) : Theme.faint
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
                    anchors.left: tile.right
                    anchors.leftMargin: 10 * root.s
                    anchors.right: runTag.left
                    anchors.rightMargin: 8 * root.s
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !appRow.editing
                    // Lettres trouvées en gras et en couleur d'accent (apps, fichiers, fenêtres, actions).
                    textFormat: Text.StyledText
                    text: appRow.entry ? Fuzzy.styled(appRow.entry.name, (root.mode === "clip" || appRow.entry.child || root.switcher || (appRow.entry.id && String(appRow.entry.id).indexOf("web:") === 0)) ? "" : root.query,
                        String(Theme.vermLit)) : ""
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 13 * root.s
                    font.weight: appRow.selected ? Font.DemiBold : Font.Normal
                    elide: Text.ElideRight
                }
                TextInput {
                    id: nameEdit
                    anchors.left: tile.right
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

    // Masque du fondu : plein jusqu'à la dernière bande, puis transparent.
    Item {
        id: listFade
        anchors.fill: list
        visible: false
        layer.enabled: true
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0.0; color: "white" }
                GradientStop { position: Math.max(0, 1 - root.fadeH / Math.max(1, listFade.height)); color: "white" }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
    }

    Rectangle {
        visible: !Ui.liquid && root.overflowing && !list.atYEnd
        anchors.left: list.left
        anchors.right: list.right
        anchors.bottom: list.bottom
        height: root.fadeH
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(Theme.cardTop, 0) }
            GradientStop { position: 1.0; color: Theme.cardTop }
        }
    }

    WheelScroller {
        anchors.fill: list
        s: root.s
        flick: list
    }
}
