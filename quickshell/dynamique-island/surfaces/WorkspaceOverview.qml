pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "../Singletons"
import "../components"
import "../lib/bureaux.js" as Bureaux

/**
 * Vue d'ensemble des bureaux (Super+Alt+Espace, surface de l'île : OverviewSurface.qml). Un mini-écran par bureau, dans l'ordre
 * des numéros, où chaque fenêtre a sa vraie place et sa vraie taille (miniature en direct, ScreencopyView : rien sur disque),
 * plus une case « + » pour le premier bureau libre. Les scratchpads affichés à l'écran sont en bas, repliés.
 *   clic : aller à la fenêtre ou au bureau · glisser : changer de bureau · Maj+clic sur deux fenêtres : les réunir
 *   icône d'un bureau : changer sa disposition sans y aller
 *   clavier (relayé par IslandOverlay.qml) : 1 à 9 et 0 = aller au bureau, Maj+chiffre = y envoyer la fenêtre choisie,
 *   flèches, Entrée, Suppr (fermer)
 * Les calculs (places, voisines, bureau libre) sont dans lib/bureaux.js.
 */
Item {
    id: root

    property real s: 1
    signal requestClose

    /** Largeur de contenu disponible au plus (posée par OverviewSurface) : la grille en dépend, pas de la largeur courante, sinon
     *  tout se replacerait à chaque image pendant que l'île grandit. */
    property real maxW: 880 * s

    // ───────────────────────── Grille de mini-écrans ──────────────────────
    readonly property real gap: 10 * s
    readonly property int cellCount: root.wsList.length + (root.freeWs > 0 ? 1 : 0)
    readonly property int cols: Bureaux.colonnes(root.cellCount)
    readonly property real cellW: Math.floor(Math.min((root.cols <= 2 ? 320 : root.cols === 3 ? 250 : 205) * root.s,
        (root.maxW - (root.cols - 1) * root.gap) / root.cols))
    readonly property real gridW: root.cols * root.cellW + (root.cols - 1) * root.gap
    /** Taille voulue du contenu (sans les marges de la carte), lue par OverviewSurface. */
    readonly property real naturalWidth: Math.max(360 * root.s, root.gridW,
        root.scratchpadsOpen ? Math.min(root.maxW, root.scratchpadList.length * 154 * root.s - 10 * root.s) : 0)
    readonly property real naturalHeight: col.implicitHeight + 36 * root.s

    anchors.fill: parent

    /** À chaque ouverture (la surface reste chargée un moment après sa fermeture) : Hyprland.workspaces / toplevels et leurs
     *  positions ne se mettent pas à jour seuls, et le bureau actif a pu changer. */
    function refresh() {
        root.chosen = "";
        root.raised = "";
        root.layoutMenu = 0;
        root.previewTl = null;
        root.previewSourceItem = null;
        root.tileLinkA = null;
        root.tileLinkAWsId = -1;
        activeWsProc.running = true;
        hiddenProc.running = true;
        root.sync();
    }
    function sync() {
        Hyprland.refreshWorkspaces();
        Hyprland.refreshToplevels();
    }
    Component.onCompleted: root.refresh()

    // Une fenêtre ouverte, fermée ou déplacée : positions relues une fois Hyprland posé (rien si la vue est fermée).
    readonly property var layoutEvents: ({
        openwindow: true, closewindow: true, movewindowv2: true, changefloatingmode: true, fullscreen: true,
        workspacev2: true, createworkspacev2: true, destroyworkspacev2: true, moveworkspacev2: true, togglegroup: true
    })
    Connections {
        target: Hyprland
        enabled: root.visible
        function onRawEvent(event) {
            if (!root.layoutEvents[event.name]) return;
            if (event.name === "workspacev2") activeWsProc.running = true;
            root.settle();
        }
    }
    function settle() { settleTimer.left = 2; settleTimer.restart(); }
    Timer {
        id: settleTimer
        property int left: 0
        interval: 120
        onTriggered: {
            root.sync();
            if (--left > 0) restart();
        }
    }

    /** Fenêtres masquées : le bureau que Super+D (ou le verrou) a masqué sur un écran (état de toggle_show_desktop.sh) et les
     *  scratchpads qui ne sont pas affichés à l'écran n'apparaissent pas dans l'aperçu. Relu à chaque ouverture. */
    property var hiddenWs: []
    property var visibleSpecials: []
    property bool hiddenReady: false
    Process {
        id: hiddenProc
        command: ["sh", "-c", "d=\"${XDG_RUNTIME_DIR:-/tmp}/hypr_showdesktop\"; hyprctl -j monitors | jq -r '.[] | \"\\(.name) \\(.activeWorkspace.id) \\(.specialWorkspace.name)\"' | while read -r n a sp; do [ \"$a\" -gt 900 ] 2>/dev/null && echo \"H $(cat \"$d/$n\" 2>/dev/null)\"; [ -n \"$sp\" ] && echo \"S ${sp#special:}\"; done; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                var h = [], v = [];
                var lines = this.text.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    var l = lines[i].trim();
                    if (l.indexOf("H ") === 0 && /^[0-9]+$/.test(l.slice(2))) h.push(parseInt(l.slice(2)));
                    else if (l.indexOf("S ") === 0) v.push(l.slice(2));
                }
                root.hiddenWs = h;
                root.visibleSpecials = v;
                root.hiddenReady = true;
            }
        }
    }

    /** Bureau actif : PAS HyprlandWorkspace.active/focused (Quickshell), qui restent faux après un changement de bureau tant qu'un
     *  évènement de plus n'a pas forcé un resync — même repli que Workspaces.qml. */
    property int activeWsId: -1
    Process {
        id: activeWsProc
        command: ["hyprctl", "-j", "activeworkspace"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.activeWsId = JSON.parse(this.text).id;
                } catch (e) { }
            }
        }
    }

    readonly property var allWs: Hyprland.workspaces ? Hyprland.workspaces.values : []
    function countOf(ws) { return ws.toplevels ? ws.toplevels.values.length : 0; }

    /** Bureaux affichés : ceux qui ont une fenêtre, et celui où l'on est même vide. Plus de 900 = bureau de Super+D. */
    readonly property var wsList: root.allWs.filter(function (w) {
        return w && w.id > 0 && w.id < 900 && root.hiddenWs.indexOf(w.id) < 0 && (root.countOf(w) > 0 || w.id === root.activeWsId);
    }).sort(function (a, b) { return a.id - b.id; })

    /** Bureau de la case « + » : le premier libre (ceux que Super+D a masqués comptent comme pris) ; 0 = aucun. */
    readonly property int freeWs: Bureaux.libre(root.allWs.filter(function (w) { return w && root.countOf(w) > 0; })
        .map(function (w) { return w.id; }).concat(root.hiddenWs), root.activeWsId, Quickshell.screens.length > 1)

    /** Écran d'un bureau, en coordonnées de Hyprland. */
    function screenOf(ws) {
        var name = ws.lastIpcObject ? ws.lastIpcObject.monitor : "";
        var all = Quickshell.screens, sc = all[0];
        for (var i = 0; i < all.length; i++) if (all[i].name === name) sc = all[i];
        return sc ? { x: sc.x, y: sc.y, w: sc.width, h: sc.height } : { x: 0, y: 0, w: 1920, h: 1080 };
    }
    function layoutOf(ws) { return (ws.lastIpcObject && ws.lastIpcObject.tiledLayout) || ""; }

    /** Fenêtres d'un bureau sous la forme attendue par Bureaux.placer ; pas encore décrite par Hyprland = plein écran un instant. */
    function windowsOf(ws, screen) {
        return (ws.toplevels ? ws.toplevels.values : []).map(function (t) {
            var o = t.lastIpcObject || {};
            var at = o.at || [screen.x, screen.y], size = o.size || [screen.w, screen.h];
            return { id: t.address, x: at[0], y: at[1], w: size[0], h: size[1], floating: o.floating === true,
                     fullscreen: o.fullscreen > 0, focus: o.focusHistoryID === undefined ? -1 : o.focusHistoryID, group: o.grouped || [] };
        });
    }

    /** Scratchpads (special workspaces dédiés, voir scratchpad-comms.sh) qui
     *  ont actuellement une fenêtre — même liste d'apps que ce script, pour
     *  ne jamais en afficher un qui n'existe pas côté clavier. */
    readonly property var scratchpadNames: ["telegram", "signal", "zapfast", "spotify", "terminal", "protonpass", "localsend", "qbittorrent", "jellyfin"]
    readonly property var scratchpadLabels: ({
        telegram: "Telegram", signal: "Signal", zapfast: "ZapFast", spotify: "Spotify",
        terminal: "Terminal", protonpass: "Proton Pass", localsend: "LocalSend",
        qbittorrent: "qBittorrent", jellyfin: "Jellyfin"
    })
    readonly property var scratchpadList: {
        var all = (typeof Hyprland !== "undefined" && Hyprland && Hyprland.workspaces) ? Hyprland.workspaces.values : [];
        var byName = {};
        for (var i = 0; i < all.length; i++) {
            var w = all[i];
            if (w && w.name && w.name.indexOf("special:") === 0)
                byName[w.name.slice(8)] = w;
        }
        var out = [];
        for (var j = 0; j < root.scratchpadNames.length; j++) {
            var nm = root.scratchpadNames[j];
            if (!root.hiddenReady || root.visibleSpecials.indexOf(nm) < 0)
                continue;
            var w2 = byName[nm];
            var tls = (w2 && w2.toplevels) ? w2.toplevels.values : [];
            if (tls.length > 0)
                out.push({ key: nm, label: root.scratchpadLabels[nm] || nm, tl: tls[0] });
        }
        return out;
    }
    /** Repliée par défaut (voir section SCRATCHPADS plus bas) : garde la vue
     *  compacte à l'ouverture, pas besoin de l'info en permanence. */
    property bool scratchpadsOpen: false

    function fullAddr(addr) { return addr.indexOf("0x") === 0 ? addr : "0x" + addr; }   // HyprlandToplevel.address n'a pas le 0x

    function focusToplevel(addr) {
        Hyprland.dispatch("hl.dsp.focus({ window = 'address:" + root.fullAddr(addr) + "' })");
        root.requestClose();
    }
    function focusWorkspace(id) {
        Hyprland.dispatch("hl.dsp.focus({ workspace = " + id + " })");
        root.requestClose();
    }

    /** Même bascule que le clavier (Mod+Alt+<touche>) / scratchpad-comms.sh, rejouée en Lua direct. */
    function toggleScratchpad(name) {
        Hyprland.dispatch("local d = hl.dsp.workspace.toggle_special('" + name + "'); hl.dispatch(d)");
        root.requestClose();
    }

    function closeToplevel(tl) {
        if (tl && tl.wayland)
            tl.wayland.close();
    }

    /** Envoie une fenêtre sur un autre bureau sans y aller : la vue reste ouverte. */
    function send(tl, from, to) {
        if (!tl || to <= 0 || from === to) return;
        Hyprland.dispatch("hl.dsp.window.move({ workspace = " + to + ", follow = false, window = 'address:" + root.fullAddr(tl.address) + "' })");
        root.chosen = tl.address;
        root.settle();
    }

    // ───────────────────────── Disposition d'un bureau ────────────────────
    /** Bureau dont le choix de disposition est ouvert (icône de son en-tête) ; 0 = aucun. */
    property int layoutMenu: 0
    function setLayout(ws, key) {
        Dispositions.applyTo(key, ws);
        root.layoutMenu = 0;
        root.settle();
    }
    /** Échap : referme d'abord le choix de disposition. Vrai s'il y avait quelque chose à refermer. */
    function cancel() {
        if (root.layoutMenu === 0) return false;
        root.layoutMenu = 0;
        return true;
    }

    // ───────────────────────── Tuilage à deux (Maj+clic) ──────────────────
    // Maj+clic sur une première vignette la retient ; sur une deuxième : celle-ci rejoint le bureau de la première, et on y va.
    // Resélectionner la même vignette annule.
    property var tileLinkA: null
    property int tileLinkAWsId: -1

    function pickForTiling(tl, wsId) {
        if (root.tileLinkA === null) {
            root.tileLinkA = tl;
            root.tileLinkAWsId = wsId;
            return;
        }
        var a = root.tileLinkA, wsIdA = root.tileLinkAWsId;
        root.tileLinkA = null;
        root.tileLinkAWsId = -1;
        if (a === tl || wsIdA <= 0) return;
        root.send(tl, wsId, wsIdA);
        root.focusWorkspace(wsIdA);
    }

    // ───────────────────────── Navigation clavier ─────────────────────────
    /** Fenêtres accessibles au clavier : les bureaux, puis les scratchpads s'ils sont dépliés. */
    readonly property var allTiles: {
        var out = [];
        root.wsList.forEach(function (w) {
            (w.toplevels ? w.toplevels.values : []).forEach(function (t) { out.push({ tl: t, wsId: w.id, scratchKey: "" }); });
        });
        if (root.scratchpadsOpen)
            root.scratchpadList.forEach(function (p) { out.push({ tl: p.tl, wsId: -1, scratchKey: p.key }); });
        return out;
    }
    /** Fenêtre choisie (flèches ou souris) ; sans choix, ou si elle a disparu, la plus récemment utilisée. */
    property string chosen: ""
    readonly property var selected: {
        var best = null, rank = Infinity;
        for (var i = 0; i < root.allTiles.length; i++) {
            var t = root.allTiles[i], o = t.tl.lastIpcObject;
            if (t.tl.address === root.chosen) return t;
            var r = t.wsId > 0 && o && o.focusHistoryID >= 0 ? o.focusHistoryID : 1000;
            if (r < rank) { rank = r; best = t; }
        }
        return best;
    }
    /** Fenêtre d'une pile ramenée devant par le clavier (jamais par la souris : la pile bougerait sous le pointeur). */
    property string raised: ""
    property var tileItems: ({})

    /** Garde la vignette sélectionnée visible pendant qu'on navigue — sans
     *  ça, Haut/Bas pouvait déplacer la sélection hors de la zone visible du
     *  Flickable sans aucun repère pour l'utilisateur. */
    function ensureTileVisible(item) {
        var p = item.mapToItem(flick.contentItem, 0, 0);
        var top = p.y, bottom = p.y + item.height;
        if (top < flick.contentY)
            flick.contentY = Math.max(0, top - 10 * root.s);
        else if (bottom > flick.contentY + flick.height)
            flick.contentY = Math.min(Math.max(0, flick.contentHeight - flick.height), bottom - flick.height + 10 * root.s);
    }

    function activateSelected() {
        if (!root.selected) return;
        if (root.selected.wsId < 0) root.toggleScratchpad(root.selected.scratchKey);
        else root.focusToplevel(root.selected.tl.address);
    }
    function closeSelectedTile() {
        if (root.selected) root.closeToplevel(root.selected.tl);
    }
    /** Maj+chiffre : envoie la fenêtre choisie (pas les scratchpads, qui ont leur propre bureau). */
    function sendSelected(n) {
        if (root.selected && root.selected.wsId > 0) root.send(root.selected.tl, root.selected.wsId, n);
    }
    /** dx = ±1 pour Gauche / Droite, dy = ±1 pour Haut / Bas : la fenêtre la plus proche de ce côté, d'un mini-écran à l'autre. */
    function moveSelection(dx, dy) {
        if (!root.selected) return;
        var pts = [];
        root.allTiles.forEach(function (t) {
            var it = root.tileItems[t.tl.address];
            if (!it) return;
            var p = it.mapToItem(col, it.width / 2, it.height / 2);
            pts.push({ id: t.tl.address, x: p.x, y: p.y });
        });
        root.chosen = Bureaux.voisine(pts, root.selected.tl.address, dx, dy);
        root.raised = root.chosen;
    }

    // ───────────────────────── Glisser-déposer entre bureaux ─────────────
    // drag.target de MouseArea sur un fantôme hors de la grille (dragGhost) : Qt suit le pointeur et distingue clic et glisser.
    // La vignette d'origine ne bouge pas, seul le bureau visé s'allume.
    property bool dragActive: false
    property string dragLabel: ""
    property int dropTargetWsId: -1
    property var cellItems: ({})

    function wsIdAtPoint(x, y) {
        function inside(item) {
            var p = item.mapToItem(root, 0, 0);
            return x >= p.x && x <= p.x + item.width && y >= p.y && y <= p.y + item.height;
        }
        for (var k in root.cellItems)
            if (root.cellItems[k] && inside(root.cellItems[k])) return parseInt(k);
        return newCell.visible && inside(newCell) ? root.freeWs : -1;
    }

    // ───────────────────────── Aperçu agrandi au survol ───────────────────
    property var previewTl: null
    property var previewSourceItem: null

    Item {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 18 * root.s
        height: 20 * root.s

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * root.s

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "VUE D'ENSEMBLE"
                color: Ui.liquid ? Ui.label2 : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                font.letterSpacing: 1.4 * root.s
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                readonly property int n: root.wsList.reduce(function (t, w) { return t + root.countOf(w); }, 0)
                text: "· " + root.wsList.length + (root.wsList.length > 1 ? " bureaux" : " bureau") + " · " + n + (n > 1 ? " fenêtres" : " fenêtre")
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * root.s
            }
        }
        /** Les deux gestes au clavier que rien d'autre ne montre. */
        Text {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: root.naturalWidth >= 480 * root.s
            text: "Chiffre : y aller  ·  Maj + chiffre : envoyer la fenêtre"
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 10 * root.s
        }
    }

    Flickable {
        id: flick
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.topMargin: 50 * root.s
        anchors.leftMargin: 18 * root.s
        anchors.rightMargin: 18 * root.s
        anchors.bottomMargin: 16 * root.s
        contentWidth: width
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: col
            x: (flick.width - width) / 2
            width: root.naturalWidth
            spacing: 14 * root.s

            Grid {
                anchors.horizontalCenter: parent.horizontalCenter
                columns: root.cols
                spacing: root.gap

                Repeater {
                    model: ScriptModel { values: root.wsList }

                    WsCell {}
                }

                /** Case « + » : premier bureau libre, cible de dépôt et clic pour y aller. */
                CellFrame {
                    id: newCell
                    visible: root.freeWs > 0
                    height: root.cellHeight(root.wsList.length > 0 ? root.screenOf(root.wsList[root.wsList.length - 1]) : { w: 16, h: 9 })
                    dropping: root.dropTargetWsId === root.freeWs
                    hovered: newArea.containsMouse

                    Column {
                        anchors.centerIn: parent
                        spacing: 6 * root.s
                        GlyphIcon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 20 * root.s
                            height: 20 * root.s
                            name: "plus"
                            color: newCell.dropping || newArea.containsMouse ? Theme.cream : Theme.faint
                            stroke: 1.8
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "Bureau " + root.freeWs
                            color: newCell.dropping || newArea.containsMouse ? Theme.cream : Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 10.5 * root.s
                            font.weight: Font.Medium
                        }
                    }
                    MouseArea {
                        id: newArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.focusWorkspace(root.freeWs)
                    }
                }
            }

            /** Scratchpads : section séparée, même gabarit de vignette que les
             *  bureaux normaux mais pas de regroupement par bureau (chacun vit
             *  dans son propre special workspace) — clic = toggle (montrer/
             *  cacher), pas un focus de bureau classique. */
            Column {
                width: col.width
                spacing: 8 * root.s
                visible: root.scratchpadList.length > 0

                Rectangle { width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }

                /** Repliée par défaut (même convention que l'historique
                 *  Jellyfin) : le compte reste visible dans l'en-tête même
                 *  replié, pas besoin de déplier pour savoir s'il y a
                 *  quelque chose dedans. */
                Item {
                    width: parent.width
                    height: scratchHeaderRow.implicitHeight + 4 * root.s

                    Row {
                        id: scratchHeaderRow
                        spacing: 8 * root.s
                        topPadding: 4 * root.s

                        GlyphIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 10 * root.s
                            height: 10 * root.s
                            name: root.scratchpadsOpen ? "chevron-down" : "chevron-right"
                            color: Theme.faint
                            stroke: 1.9
                        }
                        GlyphIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 13 * root.s
                            height: 13 * root.s
                            name: "layers"
                            color: Ui.faintText
                            stroke: 1.8
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "SCRATCHPADS · " + root.scratchpadList.length
                            color: Ui.faintText
                            font.family: Theme.font
                            font.pixelSize: 10 * root.s
                            font.weight: Font.Medium
                            font.capitalization: Font.AllUppercase
                            font.letterSpacing: 0.8 * root.s
                        }
                    }

                    MouseArea {
                        anchors.fill: scratchHeaderRow
                        anchors.margins: -4 * root.s
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.scratchpadsOpen = !root.scratchpadsOpen
                    }
                }

                Flow {
                    width: parent.width
                    spacing: 10 * root.s
                    // Pas de `visible: false` : ça couperait net l'animation
                    // de hauteur avant qu'elle ait pu jouer. clip + hauteur
                    // à 0 suffit à cacher le contenu une fois repliée.
                    height: root.scratchpadsOpen ? implicitHeight : 0
                    clip: true
                    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

                    Repeater {
                        model: root.scratchpadList

                        WindowTile {
                            s: root.s
                            isScratchpad: true
                        }
                    }
                }
            }
        }
    }

    /** Repère "il y a plus en dessous" : hors du Flickable (sinon il défile
     *  avec le contenu au lieu de rester collé en bas de la carte) —
     *  s'efface tout seul une fois arrivé en bas, plutôt qu'un fondu
     *  permanent qui laisserait croire qu'il reste toujours du contenu
     *  caché. */
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 36 * root.s
        visible: flick.contentHeight > flick.height + 2
            && flick.contentY < flick.contentHeight - flick.height - 2
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: Ui.fillBot }
        }
    }

    readonly property real cellPad: 8 * s
    readonly property real cellHead: 24 * s
    function cellHeight(screen) { return Math.round((root.cellW - 2 * root.cellPad) * screen.h / screen.w + root.cellHead + 2 * root.cellPad); }

    /** Fond d'une case : bureau actif, survol et cible de dépôt. */
    component CellFrame: Item {
        id: frame
        property bool current: false
        property bool dropping: false
        property bool hovered: false
        width: root.cellW
        Rectangle {
            anchors.fill: parent
            radius: Ui.shape(14) * root.s
            color: frame.dropping ? Qt.alpha(Theme.vermLit, 0.12) : Qt.alpha(Theme.cream, frame.current ? 0.055 : (frame.hovered ? 0.05 : 0.028))
            border.width: 1
            border.color: frame.dropping ? Qt.alpha(Theme.vermLit, 0.6) : (frame.current ? Qt.alpha(Theme.vermLit, 0.38) : Qt.alpha(Theme.cream, 0.07))
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }
        }
    }

    /** Un bureau : en-tête (numéro, disposition) et mini-écran. */
    component WsCell: CellFrame {
        id: cell
        required property var modelData
        readonly property var ws: cell.modelData
        readonly property int wsId: cell.ws.id
        readonly property var screen: root.screenOf(cell.ws)
        readonly property string layout: root.layoutOf(cell.ws)
        readonly property var layoutItem: Dispositions.itemOf(cell.layout)
        readonly property bool menuOpen: root.layoutMenu === cell.wsId
        readonly property var plan: Bureaux.placer(root.windowsOf(cell.ws, cell.screen), cell.screen, mini.width, mini.height,
            cell.layout === "scrolling", 9 * root.s)

        height: root.cellHeight(cell.screen)
        current: cell.wsId === root.activeWsId
        dropping: root.dropTargetWsId === cell.wsId
        hovered: goArea.containsMouse || headArea.containsMouse

        Component.onCompleted: root.cellItems[cell.wsId] = cell
        Component.onDestruction: if (root.cellItems[cell.wsId] === cell) delete root.cellItems[cell.wsId]

        MouseArea {
            id: headArea
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: root.cellPad + root.cellHead
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.focusWorkspace(cell.wsId)
        }
        Row {
            x: root.cellPad + 2 * root.s
            y: root.cellPad
            height: root.cellHead - 6 * root.s
            spacing: 7 * root.s
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 7 * root.s
                height: 7 * root.s
                radius: width / 2
                color: cell.current ? Theme.vermLit : Theme.faint
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Bureau " + cell.wsId + (cell.ws.name && cell.ws.name !== String(cell.wsId) ? " · " + cell.ws.name : "")
                color: (headArea.containsMouse || cell.current) ? Theme.cream : Theme.subtle
                font.family: Theme.font
                font.weight: Font.DemiBold
                font.pixelSize: 11.5 * root.s
            }
        }

        /** Disposition du bureau : l'icône ouvre les cinq choix par-dessus le mini-écran, le nom s'écrit à côté. */
        Text {
            anchors.right: layoutBtn.left
            anchors.rightMargin: 5 * root.s
            anchors.verticalCenter: layoutBtn.verticalCenter
            readonly property var shown: cell.menuOpen && menu.hoveredItem ? menu.hoveredItem : cell.layoutItem
            visible: (cell.menuOpen || layoutArea.containsMouse) && shown !== null
            text: shown ? shown.label : ""
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10 * root.s
        }
        Rectangle {
            id: layoutBtn
            visible: cell.layout.length > 0
            anchors.right: parent.right
            anchors.rightMargin: root.cellPad
            y: root.cellPad - 2 * root.s
            width: 24 * root.s
            height: 22 * root.s
            radius: 7 * root.s
            color: cell.menuOpen || layoutArea.containsMouse ? Ui.tonalHover : "transparent"
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            GlyphIcon {
                anchors.centerIn: parent
                width: 14 * root.s
                height: 14 * root.s
                name: cell.layoutItem ? cell.layoutItem.glyph : "layers"
                color: cell.menuOpen || layoutArea.containsMouse ? Theme.cream : Theme.subtle
                stroke: 1.8
            }
            MouseArea {
                id: layoutArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.layoutMenu = cell.menuOpen ? 0 : cell.wsId
            }
        }

        Rectangle {
            id: mini
            x: root.cellPad
            y: root.cellPad + root.cellHead
            width: cell.width - 2 * root.cellPad
            height: cell.height - y - root.cellPad
            radius: Ui.shape(8) * root.s
            color: Ui.field
            clip: true

            MouseArea {
                id: goArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.focusWorkspace(cell.wsId)
            }
            Text {
                anchors.centerIn: parent
                visible: root.countOf(cell.ws) === 0
                text: "Vide"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10.5 * root.s
            }

            Repeater {
                model: ScriptModel { values: cell.ws.toplevels ? cell.ws.toplevels.values : [] }

                WindowTile {
                    id: win
                    readonly property var r: cell.plan.rects[win.addr] || { x: 0, y: 0, w: mini.width, h: mini.height, z: 0, fond: 0 }
                    s: root.s
                    wsId: cell.wsId
                    x: r.x
                    y: r.y
                    z: root.raised === win.addr ? 2900 : r.z
                    width: r.w
                    height: r.h
                    behind: r.fond > 0 && root.raised !== win.addr
                }
            }

            /** Défilant : partie du ruban visible à l'écran. */
            Rectangle {
                visible: cell.plan.cadre !== null
                x: cell.plan.cadre ? cell.plan.cadre.x : 0
                y: cell.plan.cadre ? cell.plan.cadre.y : 0
                width: cell.plan.cadre ? cell.plan.cadre.w : 0
                height: cell.plan.cadre ? cell.plan.cadre.h : 0
                z: 3000
                radius: 5 * root.s
                color: "transparent"
                border.width: 1.5
                border.color: Qt.alpha(Theme.cream, 0.55)
            }

            Rectangle {
                id: menu
                property var hoveredItem: null
                visible: cell.menuOpen
                onVisibleChanged: if (!visible) hoveredItem = null
                z: 4000
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 5 * root.s
                width: choices.width + 8 * root.s
                height: choices.height + 8 * root.s
                radius: 11 * root.s
                color: Ui.popup
                border.width: 1
                border.color: Qt.alpha(Theme.cream, 0.14)
                MouseArea { anchors.fill: parent }
                Row {
                    id: choices
                    anchors.centerIn: parent
                    spacing: 2 * root.s
                    Repeater {
                        model: Dispositions.list
                        delegate: Rectangle {
                            id: choice
                            required property var modelData
                            readonly property bool on: choice.modelData.key === cell.layout
                            width: 29 * root.s
                            height: 26 * root.s
                            radius: 8 * root.s
                            color: choiceArea.containsMouse ? Ui.tonalHover : "transparent"
                            GlyphIcon {
                                anchors.centerIn: parent
                                width: 16 * root.s
                                height: 16 * root.s
                                name: choice.modelData.glyph
                                color: choice.on ? Theme.vermLit : Theme.cream
                                stroke: 1.8
                            }
                            MouseArea {
                                id: choiceArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: menu.hoveredItem = choice.modelData
                                onExited: if (menu.hoveredItem === choice.modelData) menu.hoveredItem = null
                                onClicked: root.setLayout(cell.wsId, choice.modelData.key)
                            }
                        }
                    }
                }
            }
        }
    }

    /** Vignette d'une fenêtre, dans un mini-écran (taille réelle réduite) ou parmi les scratchpads (taille fixe). modelData est un
     *  HyprlandToplevel, ou { key, label, tl } pour un scratchpad. */
    component WindowTile: Rectangle {
        id: tile
        required property var modelData
        property real s: 1
        property bool isScratchpad: false
        property int wsId: -1
        /** Cachée derrière une autre (pile) : seul son bord dépasse, sans icône ni croix. */
        property bool behind: false
        readonly property var tl: tile.isScratchpad ? tile.modelData.tl : tile.modelData
        readonly property string scratchKey: tile.isScratchpad ? tile.modelData.key : ""
        /** Adresse gardée : une fenêtre qui se ferme disparaît (tl nul) un instant avant sa vignette. */
        property string addr: ""
        readonly property string appClass: tile.tl && tile.tl.lastIpcObject ? (tile.tl.lastIpcObject.class || "") : ""
        readonly property string label: tile.isScratchpad ? tile.modelData.label : (tile.tl && tile.tl.title.length > 0 ? tile.tl.title : tile.appClass)
        readonly property bool isSelected: tile.tl !== null && root.selected !== null && root.selected.tl === tile.tl
        onIsSelectedChanged: if (tile.isSelected) root.ensureTileVisible(tile)
        // Maj+clic en attente d'une deuxième vignette (voir root.pickForTiling).
        readonly property bool isPendingLink: !tile.isScratchpad && tile.tl !== null && root.tileLinkA === tile.tl
        /** Trop petite pour un titre : l'icône seule, au centre. */
        readonly property bool tiny: tile.width < 74 * tile.s || tile.height < 48 * tile.s

        width: 144 * tile.s
        height: 94 * tile.s
        radius: Math.min(tile.isScratchpad ? 12 : 7, tile.height / tile.s / 4) * tile.s
        color: Theme.tileBg

        Component.onCompleted: { tile.addr = tile.tl.address; root.tileItems[tile.addr] = tile; }
        Component.onDestruction: if (root.tileItems[tile.addr] === tile) delete root.tileItems[tile.addr]

        // Une fenêtre qui change de place glisse ; à l'ouverture de la vue, elle est posée directement.
        property bool settled: false
        Timer { running: true; interval: 350; onTriggered: tile.settled = true }
        Behavior on x { enabled: tile.settled && !tile.isScratchpad; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
        Behavior on y { enabled: tile.settled && !tile.isScratchpad; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
        Behavior on width { enabled: tile.settled && !tile.isScratchpad; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
        Behavior on height { enabled: tile.settled && !tile.isScratchpad; NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }

        ClippingRectangle {
            anchors.fill: parent
            radius: tile.radius
            color: "transparent"

            /** Jamais de première capture vue fermée : une fenêtre qui s'ouvre n'a pas encore d'image, la capture échoue et
             *  ScreencopyView en reste là (miniature vide pour toujours). Vue ouverte, un échec est relancé (shotRetry). */
            ScreencopyView {
                id: shot
                anchors.fill: parent
                captureSource: tile.tl && !shotRetry.reset && (root.visible || shot.hasContent) ? tile.tl.wayland : null
                live: root.visible
            }
            Timer {
                id: shotRetry
                property bool reset: false
                property int tries: 0
                interval: Math.min(3000, 300 * (tries + 1))
                running: root.visible && tile.tl !== null && !shot.hasContent
                onRunningChanged: if (!root.visible || shot.hasContent) tries = 0
                onTriggered: { reset = true; reset = false; tries++; }
            }

            /** Pas (encore) d'image : un repère lisible plutôt qu'un pavé noir qui a l'air cassé. */
            Text {
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 10 * tile.s
                visible: !shot.hasContent && !tile.tiny
                width: parent.width - 12 * tile.s
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: tile.appClass
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * tile.s
            }

            Rectangle {
                visible: !tile.tiny
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 21 * tile.s
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Ui.fillBot }
                }
                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 7 * tile.s
                    anchors.rightMargin: 7 * tile.s
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    text: tile.label
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10 * tile.s
                    font.weight: Font.Medium
                }
            }
        }

        /** Icône d'appli en médaillon. */
        Rectangle {
            visible: appIcon.status === Image.Ready && !tile.behind
            readonly property real d: Math.min(22 * tile.s, tile.width * 0.6, tile.height * 0.6)
            x: tile.tiny ? (tile.width - d) / 2 : 4 * tile.s
            y: tile.tiny ? (tile.height - d) / 2 : 4 * tile.s
            width: d
            height: d
            radius: d / 2
            color: Qt.alpha(Ui.fillBot, 0.92)
            border.width: 1
            border.color: Qt.alpha(Theme.cream, 0.12)

            Image {
                id: appIcon
                anchors.centerIn: parent
                width: parent.d * 0.68
                height: width
                sourceSize: Qt.size(48, 48)
                fillMode: Image.PreserveAspectFit
                smooth: true
                // Icône de l'entrée .desktop de la classe (ex. jellyfin-desktop), sinon le nom de la classe ; vide si le thème ne la connaît pas.
                source: Quickshell.iconPath((DesktopEntries.heuristicLookup(tile.appClass) || { icon: tile.appClass.toLowerCase() }).icon || "", true)
            }
        }

        /** Repère discret sur les fenêtres oubliées depuis 30 min ou plus (WindowActivity) ; laisse sa place à la croix au survol. */
        Text {
            readonly property int mins: tile.isScratchpad ? -1 : WindowActivity.minutesSince(tile.addr)
            visible: !tile.tiny && !tile.behind && !tileArea.containsMouse && !closeTileArea.containsMouse && mins >= 30
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 6 * tile.s
            text: mins >= 60 ? Math.floor(mins / 60) + "h" : mins + "min"
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 10 * tile.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }

        /** Contour par-dessus l'image : Maj+clic en attente, puis choix (ce que visent Entrée, Suppr et Maj+chiffre), puis fenêtre active. */
        Rectangle {
            anchors.fill: parent
            radius: tile.radius
            color: "transparent"
            border.width: tile.isPendingLink || tile.isSelected ? 2 : 1
            border.color: tile.isPendingLink ? Theme.onGlow
                : tile.isSelected ? Theme.cream
                : (tile.tl && tile.tl.activated ? Qt.alpha(Theme.vermLit, 0.55) : (tileArea.containsMouse ? Qt.alpha(Theme.cream, 0.3) : Theme.border))
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }
        }

        Timer {
            id: previewTimer
            interval: 450
            onTriggered: {
                root.previewTl = tile.tl;
                root.previewSourceItem = tile;
            }
        }

        MouseArea {
            id: tileArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            // Sans ça, la liste qui défile peut prendre le geste avant que le glisser commence.
            preventStealing: true
            drag.target: tile.isScratchpad ? null : dragGhost
            drag.axis: Drag.XAndYAxis
            drag.threshold: 12 * tile.s

            onEntered: {
                previewTimer.restart();
                root.chosen = tile.addr;   // le clavier reprend là où est la souris
                if (root.raised !== tile.addr) root.raised = "";
            }
            onExited: {
                previewTimer.stop();
                if (root.previewTl === tile.tl) {
                    root.previewTl = null;
                    root.previewSourceItem = null;
                }
            }

            onPressed: (mouse) => {
                var gp = tileArea.mapToItem(root, mouse.x, mouse.y);
                dragGhost.x = gp.x - dragGhost.width / 2;
                dragGhost.y = gp.y - dragGhost.height / 2;
            }
            onPositionChanged: () => {
                if (!tileArea.drag.active)
                    return;
                if (!root.dragActive) {
                    root.dragActive = true;
                    root.dragLabel = tile.label;
                    root.layoutMenu = 0;
                    previewTimer.stop();
                    root.previewTl = null;
                    root.previewSourceItem = null;
                }
                root.dropTargetWsId = root.wsIdAtPoint(dragGhost.x + dragGhost.width / 2, dragGhost.y + dragGhost.height / 2);
            }
            onCanceled: { root.dragActive = false; root.dropTargetWsId = -1; }
            onReleased: (mouse) => {
                if (root.dragActive) {
                    var target = root.dropTargetWsId;
                    root.dragActive = false;
                    root.dropTargetWsId = -1;
                    root.send(tile.tl, tile.wsId, target);
                } else if (!tile.isScratchpad && (mouse.modifiers & Qt.ShiftModifier)) {
                    root.pickForTiling(tile.tl, tile.wsId);
                } else if (tile.isScratchpad) {
                    root.toggleScratchpad(tile.scratchKey);
                } else {
                    root.focusToplevel(tile.addr);
                }
            }
        }

        /** Fermeture directe au survol ; déclarée après tileArea, elle reçoit le clic en premier. */
        Rectangle {
            visible: !tile.tiny && !tile.behind && !root.dragActive && (tileArea.containsMouse || closeTileArea.containsMouse)
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 4 * tile.s
            width: 15 * tile.s
            height: 15 * tile.s
            radius: width / 2
            color: closeTileArea.containsMouse ? Qt.tint(Ui.fillBot, Qt.alpha(Theme.vermLit, 0.22)) : Ui.fillBot

            GlyphIcon {
                anchors.fill: parent
                anchors.margins: 3 * tile.s
                name: "close"
                color: closeTileArea.containsMouse ? Theme.vermLit : Theme.faint
                stroke: 2
            }
            MouseArea {
                id: closeTileArea
                anchors.fill: parent
                anchors.margins: -3 * tile.s
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.closeToplevel(tile.tl)
            }
        }
    }

    /** Ghost de glisser : calque libre, jamais géré par un Flow/Column, donc
     *  aucun conflit de positionnement avec le layout pendant le drag —
     *  position prise en charge par drag.target (tileArea ci-dessus), pas
     *  par un binding ici (qui se ferait justement écraser). */
    Rectangle {
        id: dragGhost
        visible: root.dragActive
        width: 160 * root.s
        height: 44 * root.s
        radius: 12 * root.s
        color: Qt.alpha(Theme.vermLit, 0.9)
        border.width: 1
        border.color: Theme.bright
        opacity: 0.95
        z: 999

        Text {
            anchors.centerIn: parent
            width: parent.width - 16 * root.s
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: root.dragLabel
            color: Theme.bright
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: Font.DemiBold
        }
    }

    /** Aperçu agrandi : apparaît après un survol soutenu (450ms), centré sur
     *  la vignette source et bordé à l'écran. */
    Rectangle {
        id: previewCard
        visible: root.previewTl !== null
        width: Math.min(400 * root.s, root.width - 20 * root.s)
        height: Math.min(260 * root.s, root.height - 20 * root.s)
        radius: Ui.shape(16) * root.s
        color: Theme.cardTop
        border.width: 1.5
        border.color: Ui.edge
        GlassHighlight {}
        clip: true
        z: 998

        readonly property point anchorCenter: root.previewSourceItem
            ? root.previewSourceItem.mapToItem(root, root.previewSourceItem.width / 2, root.previewSourceItem.height / 2)
            : Qt.point(root.width / 2, root.height / 2)
        x: Math.max(10 * root.s, Math.min(root.width - width - 10 * root.s, anchorCenter.x - width / 2))
        y: Math.max(10 * root.s, Math.min(root.height - height - 10 * root.s, anchorCenter.y - height / 2))

        ScreencopyView {
            anchors.fill: parent
            anchors.margins: 2
            captureSource: root.previewTl ? root.previewTl.wayland : null
            live: root.previewTl !== null
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            height: 32 * root.s
            color: Ui.fillBot

            Text {
                anchors.fill: parent
                anchors.leftMargin: 10 * root.s
                anchors.rightMargin: 10 * root.s
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: root.previewTl ? (root.previewTl.title.length > 0 ? root.previewTl.title : (root.previewTl.lastIpcObject ? (root.previewTl.lastIpcObject.class || "") : "")) : ""
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11 * root.s
            }
        }
    }
}
