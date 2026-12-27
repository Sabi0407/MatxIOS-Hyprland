pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../Singletons"
import "../components"

/**
 * Wallpaper surface: a filmstrip over the wallpaper directory, rendered as one
 * of the pill's surfaces. Thumbs come from the Walls singleton snapshot, newest
 * first. The focused thumb is large and fully lit; neighbours shrink, dim and
 * desaturate as they slide under it, so the strip reads as depth. Arrow keys
 * and wheel move focus, clicking a neighbour glides to it, Enter or a tap on
 * the focused thumb applies it via wallpaper.sh (strip stays open so you can
 * keep trying picks). Hold the focused thumb for the heat duration to trash the
 * file (press-and-hold confirm, same as the clipboard wipe); progress sweeps
 * along the thumb's lower edge and drains on early release.
 *
 * Typing any printable character while the strip is open reveals a filter
 * field and narrows the list to wallpapers whose name contains what you
 * type — nothing leaves the machine. Escape or an emptied query fall back
 * to the full strip.
 *
 * The title row carries the folder (click = edit), the fit menu (Remplir, Ajuster, Étirer, Centrer, applied in place) and the
 * refresh arrow. The menu is keyboard-driven: arrows move, Return picks, Escape closes just the menu.
 */
PillSurface {
    id: root

    titled: true
    /** Légende des écrans : seulement quand il y en a plusieurs. */
    readonly property bool hasCaption: monMap.tiles.length > 0
    readonly property real headH: 39 * s
    implicitHeight: headH + 110 * s + (hasCaption ? 36 * s : 15 * s)

    property int focusIndex: 0

    /** Incrémenté à chaque rafraîchissement : une vignette en erreur (fichier
     *  absent pendant sa régénération) est rechargée au lieu de rester un bloc
     *  noir, puisque cache:false n'y change rien tant que l'URL est la même. */
    property int thumbGen: 0

    /**
     * Search mode. While off the strip browses local files and bare keys are
     * watched for the first printable character; while on the filter field is
     * shown, holds focus and the strip narrows the local list to names matching
     * the query.
     */
    property bool searching: false
    property string query: ""

    /** Inline folder edit in the header: true while the path field holds focus. */
    property bool editingDir: false

    /**
     * Fit candidates for the fit dropdown. `value` is the fit token wallpaper.sh expects,
     * `label` what the strip shows, `desc` the chip tooltip gloss.
     */
    readonly property var fitOptions: [
        { label: "Remplir", value: "crop", desc: "Remplit l'écran, recadre si besoin" },
        { label: "Ajuster", value: "fit", desc: "Montre l'image entière" },
        { label: "Étirer", value: "stretch", desc: "Déforme l'image pour remplir" },
        { label: "Centrer", value: "no", desc: "Taille d'origine, au centre" }
    ]

    readonly property string fitDesc: {
        for (var i = 0; i < fitOptions.length; i++)
            if (String(fitOptions[i].value) === String(Flags.wallpaperFit))
                return fitOptions[i].desc;
        return "";
    }

    /**
     * Dropdown coordination: the fit menu is opened by its chip click;
     * keyboard input is routed through `menuMove`/`menuPick`/`menuClose`.
     */
    readonly property bool menuOpen: dFit.open

    function toggleMenu(m) {
        var was = m.open;
        dFit.open = false;
        m.open = !was;
    }

    function menuMove(dir) {
        if (dFit.open)
            dFit.moveSel(dir);
    }

    function menuPick() {
        if (dFit.open)
            dFit.pickSel();
    }

    function menuClose() {
        dFit.open = false;
    }

    /**
     * Miniature of the physical monitor arrangement, shown on the focused tile
     * when more than one screen is connected. Logical rects are fitted into a
     * small box, keeping their real positions; clicking one sends the pick to
     * that output only, while a tap on the tile itself keeps meaning all.
     */
    readonly property var monMap: {
        var scr = Quickshell.screens;
        if (scr.length < 2)
            return { w: 0, h: 0, tiles: [] };
        var minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity;
        for (var i = 0; i < scr.length; i++) {
            minX = Math.min(minX, scr[i].x);
            minY = Math.min(minY, scr[i].y);
            maxX = Math.max(maxX, scr[i].x + scr[i].width);
            maxY = Math.max(maxY, scr[i].y + scr[i].height);
        }
        var k = Math.min(Math.min(54 * scr.length, 200) * s / (maxX - minX), (36 * s) / (maxY - minY));
        var tiles = [];
        for (i = 0; i < scr.length; i++)
            tiles.push({
                name: scr[i].name,
                x: (scr[i].x - minX) * k,
                y: (scr[i].y - minY) * k,
                w: scr[i].width * k,
                h: scr[i].height * k
            });
        return { w: (maxX - minX) * k, h: (maxY - minY) * k, tiles: tiles };
    }

    readonly property var localItems: Walls.entries

    /**
     * Type-to-filter view: the local snapshot narrowed to entries whose name
     * contains the query (case-insensitive). Pure binding over in-memory data —
     * typing never goes online in local mode.
     */
    readonly property var localFilter: {
        var q = root.query.trim().toLowerCase();
        var out = [];
        if (q.length === 0)
            return out;
        for (var i = 0; i < root.localItems.length; i++) {
            if (root.localItems[i].name.toLowerCase().indexOf(q) >= 0)
                out.push(root.localItems[i]);
        }
        return out;
    }

    /**
     * Active model and its select handler. The strip, navigation and empty
     * states all read these so the local and search views share one code path:
     * a non-empty query shows the name-filtered snapshot, anything else the
     * local list.
     */
    readonly property var items: (searching && query.length > 0) ? root.localFilter : localItems
    readonly property int itemCount: items.length

    /** Output name under the pointer in the focused tile's screen picker, "" when none. */
    property string monHover: ""

    /**
     * Preview arming: playback and the dimension probe only start once the
     * focus has rested for a beat, so wheeling through the strip never churns
     * decoders or process spawns per step.
     */
    property bool previewArmed: true

    onFocusIndexChanged: {
        previewArmed = false;
        previewArm.restart();
    }

    Timer {
        id: previewArm
        interval: 300
        onTriggered: {
            root.previewArmed = true;
        }
    }

    onItemsChanged: if (focusIndex >= itemCount) focusIndex = Math.max(0, itemCount - 1);


    /**
     * Continuous view position chasing focusIndex. The strip renders from this
     * single value, so any input rate (40Hz key autorepeat, wheel bursts) stays
     * coherent: lag is bounded by the chase time constant, not piled up across
     * per-tile retargeting animations.
     */
    property real pos: 0

    clip: true

    readonly property var slotW:      [196, 126, 104, 88, 74]
    readonly property var slotH:      [110, 71, 59, 50, 42]
    readonly property var slotCX:     [0, 143, 244, 326, 393]
    readonly property var slotBright: [1, 0.56, 0.42, 0.30, 0.22]
    readonly property var slotSat:    [1, 0.65, 0.55, 0.45, 0.40]

    function slotLerp(arr, ao) {
        if (ao >= 4)
            return arr[4];
        var i = Math.floor(ao);
        var f = ao - i;
        return arr[i] + (arr[i + 1] - arr[i]) * f;
    }

    function offsetX(off) {
        var ao = Math.abs(off);
        var cx = ao <= 4 ? slotLerp(slotCX, ao) : slotCX[4] + (ao - 4) * 60;
        return (off < 0 ? -cx : cx) * s;
    }

    function move(delta) {
        if (itemCount === 0)
            return;
        focusIndex = Math.max(0, Math.min(itemCount - 1, focusIndex + delta));
    }

    FrameAnimation {
        running: root.active && root.pos !== root.focusIndex
        onTriggered: {
            var k = 1 - Math.exp(-frameTime / 0.07);
            var next = root.pos + (root.focusIndex - root.pos) * k;
            root.pos = Math.abs(next - root.focusIndex) < 0.001 ? root.focusIndex : next;
        }
    }

    /**
     * Virtualization window for the strip, so the Repeater renders a fixed pool
     * of live tiles around the focused index instead of one delegate per entry.
     * A folder with hundreds of wallpapers previously instantiated a delegate
     * tree (ClippingRectangle + layer texture + MultiEffect wiring) for every
     * one of them at once, even though only ~11 are ever on screen; the pool
     * caps that at `tileSlots` regardless of folder size, and since delegates
     * are reused (only the bound index shifts as the focus moves) opening is
     * cheap and rebinding on a filter/page swap touches 17 tiles instead of the
     * whole list. The window is centred on the focused index with a margin past
     * the ao <= 6 decode edge, so a tile entering or leaving the pool always
     * swaps in off-screen.
     */
    readonly property int tileSlots: 17
    readonly property int tileBase: {
        if (itemCount <= tileSlots)
            return 0;
        var b = root.focusIndex - Math.floor(tileSlots / 2);
        return Math.max(0, Math.min(itemCount - tileSlots, b));
    }
    readonly property int tileCount: Math.min(tileSlots, Math.max(0, itemCount))

    function activate() {
        if (focusIndex < 0 || focusIndex >= itemCount)
            return;
        Walls.apply(items[focusIndex].path);
    }

    /** Position de départ à l'ouverture : le plus récent (index 0, liste triée du plus récent au plus ancien) ou le fond affiché, selon Flags.wallpaperOpenNewest. */
    function centerOnStart() {
        if (Flags.wallpaperOpenNewest) {
            focusIndex = 0;
            pos = 0;
        } else {
            centerOnCurrent();
        }
    }

    function centerOnCurrent() {
        var idx = 0;
        for (var i = 0; i < localItems.length; i++)
            if (localItems[i].path === Walls.current) {
                idx = i;
                break;
            }
        focusIndex = idx;
        pos = idx;
    }

    /**
     * Leave search mode and fall back to the local strip, re-centring on the
     * wallpaper currently on screen. Used by Escape and an emptied query.
     */
    function exitSearch() {
        searching = false;
        query = "";
        searchField.text = "";
        centerOnCurrent();
    }

    /**
     * Begin a name filter seeded with the first typed character and move
     * keyboard focus to the field so the rest of the query lands there.
     * shell.qml routes the opening keystroke here and hands focus back when the
     * filter ends.
     */
    function startSearch(ch) {
        searching = true;
        focusIndex = 0;
        pos = 0;
        searchField.text = ch;
        Qt.callLater(searchField.input.forceActiveFocus);
    }

    onActiveChanged: if (active) {
        Walls.warm();
        searching = false;
        editingDir = false;
        query = "";
        searchField.text = "";
        centerOnStart();
    } else if (!root.active) {
        previewArm.stop();
        dFit.open = false;
        searching = false;
        query = "";
        searchField.text = "";
        // Release the decode/format caches a browsing session piled up so
        // they don't linger between close and the unload sweep. All of these
        // are cheaply rebuilt when the surface reopens (Walls.warm() refreshes
        // the thumb snapshot, previews re-fetch on demand), so dropping them
        // on every close only costs a short re-warm if the user comes back.
        dimsCache = {};
    }

    Connections {
        target: Walls
        function onEntriesChanged() {
            if (!root.searching && root.focusIndex >= Walls.count)
                root.focusIndex = Math.max(0, Walls.count - 1);
        }

        /**
         * The launch refresh and any later one re-centre the strip once their
         * data actually lands, so a wallpaper changed (or thumbs regenerated)
         * while the switcher was closed shows up instead of leaving the stale
         * previous pick focused. Skipped while a name filter is up, since the
         * strip is showing only matches then.
         */
        function onRefreshDone() {
            root.thumbGen++;
            if (root.active && !(root.searching && root.query.length > 0))
                root.centerOnStart();
        }
    }

    /**
     * Local resolution badge. Dimensions are probed lazily for the focused
     * tile only (ffprobe) and cached per path,
     * so browsing stays cheap and revisits are instant.
     */
    property var dimsCache: ({})

    /** Clé du cache : chemin + mtime, pour qu'un fichier remplacé (réduit,
     *  recadré…) soit relu au lieu de garder l'ancienne résolution. */
    function dimsKey(e) {
        return (e && e.path !== undefined)
            ? e.path + "|" + (e.mtime !== undefined ? Math.round(e.mtime) : 0) : "";
    }

    readonly property string focusedDimsKey: (focusIndex < 0 || focusIndex >= itemCount)
        ? "" : dimsKey(items[focusIndex])

    readonly property string focusedLocalPath: {
        if (focusIndex < 0 || focusIndex >= itemCount)
            return "";
        var e = items[focusIndex];
        return (e && e.path !== undefined) ? e.path : "";
    }

    onFocusedDimsKeyChanged: dimsDebounce.restart()

    Timer {
        id: dimsDebounce
        interval: 320
        onTriggered: {
            if (!root.active)
                return;
            var p = root.focusedLocalPath;
            var k = root.focusedDimsKey;
            if (p === "" || root.dimsCache[k] !== undefined)
                return;
            dimsProc.running = false;
            dimsProc.path = p;
            dimsProc.key = k;
            dimsProc.command = ["sh", "-c",
                "ffprobe -v quiet -select_streams v:0 -show_entries stream=width,height -of csv=s=x:p=0 \"$1\" | head -1",
                "_", p];
            dimsProc.running = true;
        }
    }

    Process {
        id: dimsProc
        property string path: ""
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                var t = this.text.trim();
                if (t.length && dimsProc.key.length) {
                    /** Bounded probe cache: drop the whole map once it outgrows a
                     *  session's worth of entries so a huge folder never grows it
                     *  without limit. */
                    var c = Object.keys(root.dimsCache).length > 400
                        ? {} : Object.assign({}, root.dimsCache);
                    c[dimsProc.key] = t;
                    root.dimsCache = c;
                }
            }
        }
    }

    // ── Titre ; à droite : dossier (clic = le changer), ajustement, actualiser
    PageHead {
        id: head
        x: 17 * root.s
        y: 15 * root.s
        width: parent.width - 34 * root.s
        z: 60
        s: root.s
        title: root.searching || root.editingDir ? "" : "FONDS D'ÉCRAN"

        Row {
            spacing: 14 * root.s

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.editingDir && !root.searching
                width: Math.min(implicitWidth, 320 * root.s)
                elide: Text.ElideMiddle
                text: Walls.wpDir.replace(Quickshell.env("HOME") + "/", "~/")
                color: folderArea.containsMouse ? Theme.cream : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * root.s
                font.weight: Font.Medium
                Behavior on color { ColorAnimation { duration: Motion.fast } }

                MouseArea {
                    id: folderArea
                    anchors.fill: parent
                    anchors.margins: -6 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.menuClose();
                        root.editingDir = true;
                        dirField.text = Flags.wallpaperDir;
                        Qt.callLater(dirField.input.forceActiveFocus);
                    }
                }
                Tooltip {
                    s: root.s
                    placement: "below"
                    align: "right"
                    title: "Changer de dossier"
                    show: folderArea.containsMouse
                }
            }

            /** Ajustement du fond : gardé dans les réglages et appliqué sur place. */
            Dropdown {
                id: dFit
                anchors.verticalCenter: parent.verticalCenter
                s: root.s
                options: root.fitOptions
                value: Flags.wallpaperFit
                title: "Ajustement"
                desc: root.fitDesc
                onChipClicked: root.toggleMenu(dFit)
                onPicked: (v) => {
                    Flags.wallpaperFit = v;
                    Walls.applyFit(v);
                }
            }

            /** Régénère les aperçus manquants ou périmés, puis recentre la bande sur le fond affiché. */
            PageRefresh {
                id: refreshBtn
                anchors.verticalCenter: parent.verticalCenter
                s: root.s
                busy: Walls.refreshing
                onClicked: Walls.refresh()

                Tooltip {
                    s: root.s
                    placement: "below"
                    align: "right"
                    title: "Régénérer les aperçus"
                    show: refreshBtn.hot
                }
            }
        }
    }

    /** Recherche par nom : la première lettre tapée l'ouvre. */
    SearchField {
        id: searchField
        x: 17 * root.s
        y: 8 * root.s
        width: 320 * root.s
        height: 28 * root.s
        z: 30
        s: root.s
        visible: root.searching
        enabled: root.searching
        horizontalNav: true
        counterText: root.query.length > 0 ? String(root.itemCount) : ""
        onTextChanged: root.query = text
        onMoved: (d) => root.move(d)
        onAccepted: root.activate()
        onDismissed: root.exitSearch()
        onKeyPressed: (e) => {
            if (e.key === Qt.Key_Backspace && root.query.length <= 1
                && searchField.input.selectedText.length === 0) {
                root.exitSearch();
                e.accepted = true;
            }
        }
    }

    /** Dossier des fonds : Entrée l'enregistre (vide = dossier trouvé tout seul), Échap annule. */
    SearchField {
        id: dirField
        x: 17 * root.s
        y: 8 * root.s
        width: 420 * root.s
        height: 28 * root.s
        z: 30
        s: root.s
        visible: root.editingDir
        enabled: root.editingDir
        placeholder: Walls.wpDir
        showPlaceholder: true
        onAccepted: {
            Flags.wallpaperDir = text.trim();
            Walls.refresh();
            root.editingDir = false;
        }
        onDismissed: root.editingDir = false
    }

    /** Menu ouvert : le premier clic à côté le ferme, sans rien toucher d'autre. */
    MouseArea {
        anchors.fill: parent
        z: 50
        enabled: root.menuOpen && root.active
        visible: enabled
        onClicked: root.menuClose()
    }

    Repeater {
        model: root.tileCount

        delegate: Item {
            id: tile

            required property int index

            /**
             * Global list index for this slot: the pool window offset plus the
             * slot's position in it. Slots past the end of the list read as
             * `dead` and shy away, keeping the strip bounded when the list is
             * shorter than the pool.
             */
            readonly property int gridIndex: root.tileBase + index
            readonly property var modelData: gridIndex >= 0 && gridIndex < root.itemCount ? root.items[gridIndex] : undefined
            readonly property bool dead: modelData === undefined

            readonly property string thumb: !dead && modelData.thumb !== undefined ? modelData.thumb : ""

            /**
             * Local thumbs append the source mtime as a cache-buster. Image's
             * QPixmapCache is keyed by URL alone, so a regenerated thumb (new
             * file with the same name, or a source replaced in place) would
             * otherwise keep showing the stale cached frame.
             */
            readonly property string thumbSource: dead ? "" : ("file://" + thumb + "?v=" + (modelData.mtime !== undefined ? Math.round(modelData.mtime) : 0) + "&g=" + root.thumbGen)

            readonly property string resLabel: dead
                ? ""
                : (root.dimsCache[root.dimsKey(modelData)] !== undefined ? root.dimsCache[root.dimsKey(modelData)] : "")

            /** Badge "Nouveau" : fichier local déposé dans le dossier depuis
             *  moins de 48h. La liste est déjà triée
             *  newest-first (voir Walls.qml), donc un nouveau fond remonte
             *  déjà en tête tout seul ; ce badge le rend juste repérable d'un
             *  coup d'œil en faisant défiler la bande. */
            readonly property bool isNew: !dead && modelData.mtime !== undefined
                && (Date.now() / 1000 - modelData.mtime) < 172800

            readonly property real off: gridIndex - root.pos
            readonly property real ao: Math.abs(off)
            readonly property bool focused: !dead && gridIndex === root.focusIndex
            /** Fond affiché en ce moment. */
            readonly property bool shownNow: !dead && modelData.path === Walls.current
            readonly property real bright: root.slotLerp(root.slotBright, ao)
            readonly property real sat: root.slotLerp(root.slotSat, ao)
            readonly property real corner: (10 + 4 * Math.max(0, 1 - ao)) * root.s

            readonly property real hold: trashHeat.hold
            readonly property bool committing: trashHeat.hold >= trashHeat.tapThreshold
            readonly property real commitProgress: Math.max(0, (trashHeat.hold - trashHeat.tapThreshold) / (1 - trashHeat.tapThreshold))

            /**
             * Fade a tile out as its outer edge nears the clipped strip
             * boundary, so the strip ends soften instead of getting hard-cut by
             * the pill's clip.
             */
            readonly property real edgeFade: {
                var soft = 70 * root.s;
                var gap = Math.min(x, root.width - (x + width));
                return Math.max(0, Math.min(1, gap / soft));
            }

            width: root.slotLerp(root.slotW, ao) * root.s
            height: root.slotLerp(root.slotH, ao) * root.s
            x: root.width / 2 + root.offsetX(off) - width / 2
            y: root.headH + (110 * root.s - height) / 2
            z: 10 - ao
            visible: !dead && ao <= 5
            opacity: edgeFade * (ao <= 4 ? 1 : Math.max(0, 5 - ao))

            onFocusedChanged: if (!focused) trashHeat.cancel()

            ClippingRectangle {
                id: card
                anchors.fill: parent
                radius: tile.corner
                color: Theme.tileBg

                layer.enabled: !tile.dead && tile.ao <= 5
                layer.effect: MultiEffect {
                    saturation: tile.sat - 1
                    shadowEnabled: tile.focused
                    shadowColor: Qt.rgba(0, 0, 0, Theme.shadowOpacity)
                    shadowBlur: 0.7
                    shadowVerticalOffset: 4 * root.s
                }

                Image {
                    id: thumbImage
                    anchors.fill: parent
                    source: tile.ao <= 6 ? tile.thumbSource : ""
                    sourceSize.width: 512
                    sourceSize.height: 220
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    smooth: true
                    // Every thumb is decoded straight from disk and never cached in the
                    // process-global image cache: tiles re-decode from the on-disk
                    // dynamique-island/wp-thumbs cache
                    // when a tile scrolls back in. Caching them would pin up to
                    // a wall's worth of decoded 512px frames in RAM for the whole
                    // session — even after this surface unloads — which is exactly
                    // the hog unloading exists to reclaim. Asynchronous decode
                    // keeps re-scroll snappy.
                    cache: false
                }

                Rectangle {
                    anchors.fill: parent
                    color: Theme.tileBg
                    visible: thumbImage.status === Image.Error
                }

                Rectangle {
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 1)
                    opacity: 1 - tile.bright
                }

                Rectangle {
                    id: consume
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: card.height * tile.commitProgress
                    visible: tile.committing
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.alpha(Theme.vermBurn, 0.66) }
                        GradientStop { position: 0.74; color: Qt.alpha(Theme.vermLit, 0.30) }
                        GradientStop { position: 1.0; color: Qt.alpha(Theme.flameGlow, 0.0) }
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.top: parent.top
                        height: 2 * root.s
                        opacity: Math.min(1, tile.commitProgress * 3)
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: Qt.alpha(Theme.flameGlow, 0.0) }
                            GradientStop { position: 0.5; color: Theme.flameGlow }
                            GradientStop { position: 1.0; color: Qt.alpha(Theme.flameGlow, 0.0) }
                        }
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottomMargin: 7 * root.s
                    visible: tile.focused && tile.resLabel.length > 0
                    width: resText.implicitWidth + 12 * root.s
                    height: resText.implicitHeight + 5 * root.s
                    radius: height / 2
                    color: Qt.rgba(0, 0, 0, 0.55)
                    Text {
                        id: resText
                        anchors.centerIn: parent
                        text: tile.resLabel.replace("x", " × ")
                        color: Theme.bright
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                    }
                }

                /** Fond arrivé depuis moins de 48 h : un point d'accent ; « Nouveau » sur la vignette du centre. */
                Rectangle {
                    anchors.top: parent.top
                    anchors.left: parent.left
                    anchors.margins: 7 * root.s
                    visible: tile.isNew
                    width: tile.focused ? newLabel.implicitWidth + 14 * root.s : 7 * root.s
                    height: tile.focused ? 18 * root.s : 7 * root.s
                    radius: height / 2
                    color: tile.focused ? Qt.rgba(0, 0, 0, 0.55) : Theme.vermLit

                    Text {
                        id: newLabel
                        anchors.centerIn: parent
                        visible: tile.focused
                        text: "Nouveau"
                        color: Theme.bright
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.DemiBold
                    }
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: tile.corner
                color: "transparent"
                // Accent : le fond affiché ; sinon contour en verre seulement.
                border.width: tile.shownNow || tile.committing ? 2 * root.s : (Ui.flat ? 0 : 1)
                border.color: tile.shownNow || tile.committing ? Theme.vermLit : Ui.tileEdge
                Behavior on border.color { ColorAnimation { duration: Motion.fast } }
            }

            HeatHold {
                id: trashHeat
                tapThreshold: 0.25
                enabled: !tile.dead
                onConfirmed: if (!tile.dead) Walls.trash(tile.modelData.path)
                onTapped: root.activate()
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPressed: {
                    if (tile.focused)
                        trashHeat.press();
                }
                onReleased: if (tile.focused) trashHeat.release()
                onExited: trashHeat.cancel()
                onClicked: if (!tile.focused) root.focusIndex = tile.gridIndex
            }

            /**
             * Per-screen picker riding the focused tile's upper right corner.
             * Hovering a screen rect names it in the backing pill and lights
             * it, so the miniature reads as "send this pick to that monitor"
             * without a legend. Sits above the tile's press area, so a click
             * here never reaches the trash HeatHold underneath.
             */
            Rectangle {
                id: monPick

                property string hoverOut: ""

                onHoverOutChanged: if (tile.focused) root.monHover = hoverOut

                visible: tile.focused && root.monMap.tiles.length > 0
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 7 * root.s
                width: screenRects.width + 10 * root.s
                height: screenRects.height + 10 * root.s
                radius: Math.min(height / 2, 12 * root.s)
                // Capsule sombre : tient entièrement dans la vignette.
                color: Qt.rgba(0, 0, 0, 0.55)

                Item {
                    id: screenRects
                    anchors.centerIn: parent
                    width: root.monMap.w
                    height: root.monMap.h

                    Repeater {
                        model: root.monMap.tiles

                        delegate: Rectangle {
                            id: mrect
                            required property var modelData

                            x: mrect.modelData.x + 1 * root.s
                            y: mrect.modelData.y + 1 * root.s
                            width: Math.max(2, mrect.modelData.w - 2 * root.s)
                            height: Math.max(2, mrect.modelData.h - 2 * root.s)
                            radius: Math.min(height / 2, 8 * root.s)
                            color: monHover.hovered ? Ui.tileOnHover : Qt.rgba(1, 1, 1, 0.14)
                            border.width: Ui.flat ? 0 : 1
                            border.color: monHover.hovered ? Ui.tileOnEdge : Qt.rgba(1, 1, 1, 0.14)

                            Text {
                                anchors.centerIn: parent
                                width: parent.width - 6 * root.s
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: mrect.modelData.name.replace(/-.*/, "")
                                color: Theme.bright
                                font.family: Theme.font
                                font.pixelSize: 10 * root.s
                                font.weight: Font.DemiBold
                                font.letterSpacing: 0.3 * root.s
                            }

                            Behavior on color { ColorAnimation { duration: Motion.fast } }
                            Behavior on border.color { ColorAnimation { duration: Motion.fast } }

                            HoverHandler {
                                id: monHover
                                onHoveredChanged: monPick.hoverOut = hovered ? mrect.modelData.name : (monPick.hoverOut === mrect.modelData.name ? "" : monPick.hoverOut)
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Walls.apply(tile.modelData.path, mrect.modelData.name)
                            }
                        }
                    }
                }
            }
        }
    }

    EmptyState {
        visible: root.itemCount === 0
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.headH + (110 * root.s - height) / 2
        s: root.s
        compact: true
        glyph: root.searching ? "search" : "wallpaper"
        title: root.searching ? "Aucun résultat" : "Aucun fond d'écran"
        hint: root.searching ? "Essayez un autre mot." : "Ce dossier ne contient pas d'image."
    }

    /** Légende (plusieurs écrans) : où ira le fond. */
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 13 * root.s
        visible: root.hasCaption && root.itemCount > 0
        text: root.monHover.length > 0 ? "Appliquer sur " + root.monHover + " seulement" : "Sur tous les écrans, ou un seul en haut à droite de l'image"
        color: root.monHover.length > 0 ? Theme.cream : Theme.subtle
        font.family: Theme.font
        font.pixelSize: 10.5 * root.s
        font.weight: Font.Medium
    }

    MouseArea {
        id: wheelArea
        anchors.fill: parent
        z: 20
        acceptedButtons: Qt.NoButton
        property real acc: 0
        onWheel: (event) => {
            acc += event.angleDelta.y / 120;
            const notches = Math.trunc(acc);
            if (notches !== 0) {
                root.move(-notches);
                acc -= notches;
            }
            event.accepted = true;
        }
    }
}
