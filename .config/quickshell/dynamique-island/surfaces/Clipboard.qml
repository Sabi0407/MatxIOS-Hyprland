pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import "../Singletons"
import "../components"

/**
 * Clipboard surface: search field over the cliphist history, drawn as one of
 * the pill's surfaces. Entries come from the Cliphist singleton snapshot so the
 * list is populated as soon as the pill finishes morphing. Typing filters by
 * substring, Return copies the selected entry and closes, hovering a row
 * cross-fades a dismiss glyph that deletes it (Ctrl+X does the same for the
 * keyboard selection). Image entries render their cached thumbnail beside the
 * size label. The 掃 / corbeille glyph wipes the whole history with a
 * double click (first click arms it in red, second within 3 s wipes).
 */
PillSurface {
    id: root

    mTop: 15
    // Coins concentriques (22/12/2026) : carte de l'île 22, marge 12, lignes 10, vignettes 5.
    mLeft: 12
    mRight: 12
    mBottom: 14

    property string query: ""
    property int selectedIndex: 0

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

    /** Filtre par type : "all" | "text" | "image" | "url" | "code". */
    property string kindFilter: "all"
    function kindOf(e) {
        if (e.isImage) return "image";
        var t = e.preview.trim();
        if (/^(https?|ftp):\/\/\S+$/i.test(t) || /^www\.\S+\.\S+$/i.test(t)) return "url";
        if (/[{};]\s*$|=>|\$\(|^\s*(sudo|git|cd|ls|cat|grep|sed|awk|pacman|yay|systemctl|hyprctl|ssh|curl|python3?|bash|sh|import|from|def|function|const|let|var|class|#include|<\/?[a-z]+[ >])\b|^\s*\/?[\w.-]+\/[\w./-]+$/.test(t))
            return "code";
        return "text";
    }
    /** Historique vide et pas de recherche : la carte se réduit à la barre de recherche seule. */
    readonly property bool historyEmpty: counts.all === 0 && query.length === 0
    readonly property real emptyH: search.height + 124 * root.s
    /** Nombre d'entrées par type (pastilles de filtre). */
    readonly property var counts: {
        var c = { all: 0, text: 0, image: 0, url: 0, code: 0 };
        var all = Cliphist.entries;
        for (var i = 0; i < all.length; i++) { c.all++; c[kindOf(all[i])]++; }
        return c;
    }
    /** Valeur hexadécimale seule (#rgb, #rrggbb, #rrggbbaa) : pastille de couleur sur la ligne. */
    function hexColor(e) {
        if (e.isImage) return "";
        var t = e.preview.trim();
        return /^#([0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})$/i.test(t) ? t : "";
    }
    function hostOf(t) { return t.replace(/^[a-z]+:\/\//i, "").split(/[\/?#]/)[0]; }
    readonly property var results: {
        var all = Cliphist.entries;
        var q = query.trim().toLowerCase();
        var f = kindFilter;
        if (!q.length && f === "all")
            return all;
        var out = [];
        for (var i = 0; i < all.length; i++) {
            if (f !== "all" && kindOf(all[i]) !== f)
                continue;
            var hay = (all[i].isImage ? "image" : all[i].preview).toLowerCase();
            if (!q.length || hay.indexOf(q) !== -1)
                out.push(all[i]);
        }
        return out;
    }

    // ── Regroupement par date (liste sans recherche) : Épinglés, Aujourd'hui, Hier, Cette semaine, Plus ancien.
    //    L'heure de chaque copie vient de scripts/clip-store.sh (Cliphist.times) ; les copies d'avant n'en ont pas : « Plus ancien ».
    readonly property var groupNames: ["Épinglés", "Aujourd'hui", "Hier", "Cette semaine", "Plus ancien"]
    function groupOf(e) {
        if (e.pinned) return 0;
        var t = Cliphist.times[e.id];
        if (!t) return 4;
        var d0 = new Date();
        d0.setHours(0, 0, 0, 0);
        var day = d0.getTime() / 1000;
        if (t >= day) return 1;
        if (t >= day - 86400) return 2;
        if (t >= day - 6 * 86400) return 3;
        return 4;
    }
    /** Lignes de la liste : { head, n, pin } (en-tête de groupe, seulement s'il y a au moins deux groupes et pas de recherche) ou { ri } (rang dans `results`). `idx[ri]` = rang de la ligne dans la liste. */
    readonly property var layout: {
        var rs = results, rows = [], idx = [], counts = [0, 0, 0, 0, 0], g = [], i;
        for (i = 0; i < rs.length; i++) { g.push(groupOf(rs[i])); counts[g[i]]++; }
        var kinds = 0;
        for (i = 0; i < 5; i++) if (counts[i] > 0) kinds++;
        var heads = query.trim().length === 0 && kinds > 1, last = -1;
        for (i = 0; i < rs.length; i++) {
            if (heads && g[i] !== last) { rows.push({ head: groupNames[g[i]], n: counts[g[i]], pin: g[i] === 0 }); last = g[i]; }
            idx.push(rows.length);
            rows.push({ ri: i });
        }
        return { rows: rows, idx: idx };
    }
    /** « à l'instant », « il y a 3 min », « il y a 2 h », « hier », « il y a 4 j » ; "" si l'heure est inconnue. */
    function agoText(ts) {
        if (!ts) return "";
        var d = Math.floor(Date.now() / 1000 - ts);
        if (d < 45) return "à l'instant";
        if (d < 3600) return "il y a " + Math.max(1, Math.round(d / 60)) + " min";
        if (d < 86400) return "il y a " + Math.floor(d / 3600) + " h";
        var j = Math.floor(d / 86400);
        return j === 1 ? "hier" : "il y a " + j + " j";
    }

    function focusField() { search.input.forceActiveFocus(); }

    /** Actions d'une capture de l'historique (ligne et panneau d'aperçu partagent le même code). */
    function previewShot(id) {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/ile/island-shot.sh", "previewclip", id]);
        root.requestClose();
    }
    function ocrShot(id) {
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/ile/clip-ocr.sh", id]);
        root.requestClose();
    }

    function move(delta) {
        if (results.length === 0)
            return;
        selectedIndex = Math.max(0, Math.min(results.length - 1, selectedIndex + delta));
        var r = layout.idx[selectedIndex];
        // En remontant sur la première copie d'un groupe, on laisse voir son en-tête.
        if (delta < 0 && r > 0 && layout.rows[r - 1].head !== undefined) r--;
        list.positionViewAtIndex(r, ListView.Contain);
    }

    /** Id de la copie qui vient d'être remise dans le presse-papiers : sa ligne montre la coche un instant avant la fermeture. */
    property string copiedId: ""
    function activate() {
        if (copiedId !== "" || results.length === 0 || selectedIndex < 0 || selectedIndex >= results.length)
            return;
        var e = results[selectedIndex];
        Cliphist.copy(e);
        copiedId = e.id;
        closeTimer.restart();
    }
    Timer { id: closeTimer; interval: Motion.ms(260); onTriggered: root.requestClose() }

    function removeAt(index) {
        if (index < 0 || index >= results.length)
            return;
        removeEntry(results[index]);
    }
    /** Id de la ligne en train de se replier (la suppression réelle suit 170 ms plus tard). */
    property string removingId: ""
    property var removingEntry: null
    function removeEntry(entry) {
        if (!entry || removingId !== "")
            return;
        removingEntry = entry;
        removingId = entry.id;
        removeTimer.restart();
    }
    Timer {
        id: removeTimer
        interval: 170
        onTriggered: {
            if (root.removingEntry) Cliphist.remove(root.removingEntry);
            if (Cliphist.previewEntry && root.removingEntry && Cliphist.previewEntry.id === root.removingEntry.id)
                Cliphist.preview(null);
            root.removingEntry = null;
            root.removingId = "";
        }
    }

    /** Copie arrivée pendant que la liste est ouverte : la ligne du haut glisse et s'éclaire. */
    property string topId: ""
    property string freshId: ""
    property bool flashArmed: false
    Timer { id: flashArm; interval: 900; onTriggered: root.flashArmed = true }
    Timer { id: freshClear; interval: 1400; onTriggered: root.freshId = "" }
    Connections {
        target: Cliphist
        function onEntriesChanged() {
            var top = Cliphist.entries.length ? Cliphist.entries[0].id : "";
            if (root.active && root.flashArmed && root.topId !== "" && top !== "" && top !== root.topId
                && Number(top) > Number(root.topId)) {
                root.freshId = top;
                freshClear.restart();
            }
            root.topId = top;
        }
    }

    onActiveChanged: {
        Cliphist.surfaceOpen = active;
        flashArmed = false;
        freshId = "";
        copiedId = "";
        closeTimer.stop();
        if (active) {
            flashArm.restart();
            topId = Cliphist.entries.length ? Cliphist.entries[0].id : "";
            query = "";
            kindFilter = "all";
            search.text = "";
            selectedIndex = 0;
            Cliphist.refresh();
            Qt.callLater(root.focusField);
        }
    }
    onResultsChanged: if (selectedIndex >= results.length) selectedIndex = Math.max(0, results.length - 1)

    SearchField {
        id: search
        z: 5
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        s: root.s
        placeholder: "Presse-papiers"
        showPlaceholder: true
        onTextChanged: {
            root.query = text;
            root.selectedIndex = 0;
        }
        onMoved: (d) => root.move(d)
        onAccepted: root.activate()
        onDismissed: root.requestClose()
        onKeyPressed: (e) => {
            if (e.key === Qt.Key_X && (e.modifiers & Qt.ControlModifier)
                && search.input.selectedText.length === 0) {
                root.removeAt(root.selectedIndex);
                e.accepted = true;
            }
            // Ctrl+P : épingle / désépingle l'entrée sélectionnée (reste en tête, survit à « Tout effacer »).
            if (e.key === Qt.Key_P && (e.modifiers & Qt.ControlModifier) && root.selectedIndex >= 0 && root.selectedIndex < root.results.length) {
                Cliphist.togglePin(root.results[root.selectedIndex]);
                e.accepted = true;
            }
            // Suppr : efface l'entrée sélectionnée, une par une. Dans une recherche en cours de frappe, Suppr garde son
            // rôle de texte tant qu'il reste des caractères après le curseur.
            if (e.key === Qt.Key_Delete && search.input.selectedText.length === 0
                && search.input.cursorPosition >= search.input.text.length) {
                root.removeAt(root.selectedIndex);
                e.accepted = true;
            }
        }

        Item {
            id: wipeBtn
            anchors.verticalCenter: parent.verticalCenter
            width: 16 * root.s
            height: 16 * root.s

            // Double clic : le premier arme (rouge), le second dans les 3 s
            // vide tout l'historique. (L'ancien appui maintenu ne réagissait
            // pas à un simple clic.)
            property bool armed: false
            readonly property real hold: armed ? 1 : 0
            readonly property bool holding: armed
            readonly property color tone: armed ? Theme.stateBad : (wipeArea.containsMouse ? Theme.cream : Theme.faint)
            Timer { id: disarm; interval: 3000; onTriggered: wipeBtn.armed = false }

            Tooltip {
                s: root.s
                placement: "below"
                title: wipeBtn.armed ? "Cliquer encore pour tout vider" : "Vider l'historique"
                show: wipeArea.containsMouse || wipeBtn.holding
            }


            GlyphIcon {
                anchors.centerIn: parent
                width: 12 * root.s
                height: 12 * root.s
                name: "trash"
                color: wipeBtn.tone
                Behavior on color { ColorAnimation { duration: Motion.fast } }
            }

            MouseArea {
                id: wipeArea
                anchors.fill: parent
                anchors.margins: -5 * root.s
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (wipeBtn.armed) {
                        wipeBtn.armed = false;
                        disarm.stop();
                        Cliphist.wipe();
                    } else {
                        wipeBtn.armed = true;
                        disarm.restart();
                    }
                }
            }
        }
    }

    Rectangle {
        id: divider
        visible: !root.historyEmpty
        anchors.top: search.bottom
        anchors.topMargin: 8 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Ui.flat ? "transparent" : Theme.hair

        Rectangle {
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            anchors.right: parent.right
            width: parent.width * wipeBtn.hold
            visible: wipeBtn.holding
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.alpha(Theme.vermLit, 0.15) }
                GradientStop { position: 1.0; color: Theme.vermLit }
            }
        }
    }

    // Historique vide : une vraie carte d'accueil au lieu d'une barre de recherche seule.
    EmptyState {
        visible: root.historyEmpty
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: search.bottom
        anchors.topMargin: 20 * root.s
        s: root.s
        glyph: "clipboard"
        title: "Rien copié pour l'instant"
        hint: "Copiez du texte, un lien ou une image : il apparaîtra ici."
    }
    EmptyState {
        visible: root.results.length === 0 && !root.historyEmpty
        anchors.centerIn: list
        s: root.s
        compact: true
        glyph: "search"
        title: "Aucun résultat"
        hint: root.query.length > 0 ? "Essayez un autre mot." : "Rien de ce type dans l'historique."
    }

    /** Filtres par type : Tout · Texte · Images · Liens · Code (puces M3 / poignée de verre / pastilles, selon le style). */
    ChipBar {
        id: filters
        visible: !root.historyEmpty
        anchors.top: divider.bottom
        anchors.topMargin: 7 * root.s
        anchors.left: parent.left
        width: root.previewing ? root.listW : parent.width
        activeCountOnly: root.previewing
        s: root.s
        model: [["all", "Tout", root.counts.all], ["text", "Texte", root.counts.text], ["image", "Images", root.counts.image],
                ["url", "Liens", root.counts.url], ["code", "Code", root.counts.code]]
        value: root.kindFilter
        onPicked: (v) => { root.kindFilter = v; root.selectedIndex = 0; }
    }

    /** Survol d'une ligne pendant 0,35 s → aperçu agrandi à droite. */
    property var hoverEntry: null
    onHoverEntryChanged: { if (hoverEntry) previewDelay.restart(); }
    Timer { id: previewDelay; interval: 350; onTriggered: Cliphist.preview(root.hoverEntry) }
    HoverHandler { onHoveredChanged: if (!hovered) { root.hoverEntry = null; Cliphist.preview(null); } }
    readonly property bool previewing: Cliphist.previewEntry !== null
    // Liste étroite : l'aperçu garde au moins 42 % de la largeur au lieu d'être écrasé.
    readonly property real listW: Math.min(336 * root.s, root.width * 0.58)

    ListView {
        id: list
        anchors.top: filters.bottom
        anchors.topMargin: 6 * root.s
        anchors.left: parent.left
        width: root.previewing ? root.listW : parent.width
        anchors.bottom: footer.top
        anchors.bottomMargin: 4 * root.s
        spacing: 2 * root.s
        clip: true
        visible: !root.historyEmpty
        boundsBehavior: Flickable.StopAtBounds
        model: root.layout.rows.length

        delegate: Item {
            id: row
            required property int index

            /** Une ligne de la liste : soit un en-tête de groupe (Épinglés, Aujourd'hui…), soit une copie (`ri` = rang dans `results`). */
            readonly property var slot: root.layout.rows[index]
            readonly property bool isHead: slot !== undefined && slot.head !== undefined
            readonly property int ri: slot !== undefined && slot.ri !== undefined ? slot.ri : -1
            readonly property var entry: ri >= 0 ? root.results[ri] : undefined

            width: list.width
            height: isHead ? 26 * root.s : leaving ? 0 : (entry && entry.isImage ? 48 : (mainText.lineCount > 1 ? 42 : 30)) * root.s
            clip: true
            Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Easing.InCubic } }

            readonly property bool leaving: entry !== undefined && root.removingId !== "" && entry.id === root.removingId
            readonly property bool fresh: entry !== undefined && root.freshId !== "" && entry.id === root.freshId
            readonly property bool copied: entry !== undefined && root.copiedId !== "" && entry.id === root.copiedId
            /** 0 → 1 : progression de l'entrée d'une nouvelle copie. */
            property real enterT: 1
            onFreshChanged: if (fresh) enterAnim.restart()
            NumberAnimation { id: enterAnim; target: row; property: "enterT"; from: 0; to: 1; duration: Motion.standard; easing.type: Easing.OutCubic }
            opacity: leaving ? 0 : 0.15 + 0.85 * enterT
            Behavior on opacity { enabled: row.leaving; NumberAnimation { duration: Motion.fast } }
            transform: Translate {
                x: row.leaving ? 28 * root.s : 0
                y: (1 - row.enterT) * -14 * root.s
                Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Easing.InCubic } }
            }

            readonly property bool selected: ri >= 0 && ri === root.selectedIndex
            readonly property string kind: entry === undefined ? "text" : root.kindOf(entry)
            readonly property string swatch: entry === undefined ? "" : root.hexColor(entry)

            HoverHandler {
                id: rowHover
                enabled: !row.isHead
                onHoveredChanged: if (hovered && row.entry !== undefined) root.hoverEntry = row.entry
                onPointChanged: {
                    if (!hovered || row.ri < 0)
                        return;
                    var sp = point.scenePosition;
                    if (sp.x !== root.lastPointer.x || sp.y !== root.lastPointer.y) {
                        root.lastPointer = Qt.point(sp.x, sp.y);
                        root.selectedIndex = row.ri;
                    }
                }
            }

            // ── En-tête de groupe
            Item {
                visible: row.isHead
                anchors.fill: parent
                GlyphIcon {
                    id: headPin
                    visible: row.isHead && row.slot.pin === true
                    anchors.left: parent.left
                    anchors.leftMargin: 9 * root.s
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 4 * root.s
                    width: 10 * root.s
                    height: 10 * root.s
                    name: "pin"
                    color: Theme.vermLit
                    stroke: 2
                }
                Text {
                    anchors.left: headPin.visible ? headPin.right : parent.left
                    anchors.leftMargin: headPin.visible ? 5 * root.s : 9 * root.s
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 3 * root.s
                    text: row.isHead ? (Ui.material ? row.slot.head.toUpperCase() : row.slot.head) : ""
                    color: Ui.label3
                    font.family: Theme.font
                    font.pixelSize: (Ui.material ? 10 : 11) * root.s
                    font.weight: Font.DemiBold
                    font.letterSpacing: (Ui.material ? 0.6 : 0.1) * root.s
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 9 * root.s
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 3 * root.s
                    text: row.isHead ? row.slot.n : ""
                    color: Ui.label3
                    opacity: 0.8
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.features: { "tnum": 1 }
                }
            }

            // ── Une copie
            Item {
                id: entryItem
                visible: !row.isHead
                anchors.fill: parent

                // Éclat de la nouvelle copie, qui s'estompe.
                Rectangle {
                    anchors.fill: parent
                    radius: 10 * root.s
                    color: Qt.alpha(Theme.vermLit, 0.28)
                    opacity: row.fresh ? 1 - row.enterT * 0.6 : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: Motion.ms(900); easing.type: Easing.OutQuad } }
                }
                SelRow {
                    exactRadius: 10
                    anchors.fill: parent
                    s: root.s
                    selected: row.selected
                    hovered: rowHover.hovered
                }

                // Ondulation Material à la copie (depuis le point cliqué), en verre le dessin de la tuile fait le travail.
                Rectangle {
                    id: ripple
                    property real prog: 0
                    property real rx: 0
                    property real ry: 0
                    readonly property real d: prog * Math.max(row.width, 80 * root.s) * 1.7
                    visible: Ui.material && prog > 0 && prog < 1
                    x: rx - d / 2
                    y: ry - d / 2
                    width: d
                    height: d
                    radius: d / 2
                    color: Qt.alpha(Theme.cream, 0.20)
                    opacity: 1 - prog
                }
                NumberAnimation { id: ripAnim; target: ripple; property: "prog"; from: 0; to: 1; duration: Motion.ms(420); easing.type: Easing.OutCubic }
                property bool pressedHere: false
                Connections {
                    target: row
                    function onCopiedChanged() {
                        if (row.copied) {
                            if (!entryItem.pressedHere) { ripple.rx = 20 * root.s; ripple.ry = row.height / 2; }
                            ripAnim.restart();
                        } else {
                            entryItem.pressedHere = false;
                        }
                    }
                }

                MouseArea {
                    id: rowArea
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onPressed: (m) => { ripple.rx = m.x; ripple.ry = m.y; entryItem.pressedHere = true; }
                    onClicked: {
                        root.selectedIndex = row.ri;
                        root.activate();
                    }
                }

                Item {
                    anchors.fill: parent
                    anchors.leftMargin: 8 * root.s
                    anchors.rightMargin: 8 * root.s

                    Rectangle {
                        id: thumbTile
                        anchors.verticalCenter: parent.verticalCenter
                        visible: row.entry !== undefined && row.entry.isImage
                        width: visible ? 64 * root.s : 0
                        height: 38 * root.s
                        radius: 5 * root.s
                        color: Ui.material ? Ui.tonal : Qt.rgba(1, 1, 1, 0.10)
                        border.width: Ui.material ? 0 : 1
                        border.color: Qt.rgba(1, 1, 1, 0.16)
                        clip: true

                        Image {
                            id: thumbImg
                            anchors.fill: parent
                            anchors.margins: 1
                            source: thumbTile.visible ? "file://" + row.entry.thumb : ""
                            sourceSize.width: 128
                            sourceSize.height: 128
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            smooth: true
                            onStatusChanged: if (thumbImg.status === Image.Error) thumbImg.source = ""
                        }
                        // Copie réussie : coche verte sur la vignette.
                        Rectangle {
                            anchors.fill: parent
                            visible: row.copied
                            color: Qt.alpha(Theme.stateGood, 0.45)
                            GlyphIcon { anchors.centerIn: parent; width: 16 * root.s; height: 16 * root.s; name: "check"; color: "white"; stroke: 2.4 }
                        }
                    }

                    // Type de l'entrée d'un coup d'œil : tuile teintée (lien, code, texte), aplat de la couleur copiée, coche à la copie.
                    IconTile {
                        id: kindTile
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !thumbTile.visible
                        s: root.s
                        size: 24
                        lifted: row.selected || row.copied
                        check: row.copied
                        glyph: row.kind === "url" ? "link" : row.kind === "code" ? "terminal" : "note"
                        tint: row.kind === "url" ? Ui.kindTint("url") : row.kind === "code" ? Ui.kindTint("code") : "transparent"
                        swatch: row.swatch.length > 0 ? row.swatch : "transparent"
                    }

                    Item {
                        id: textBox
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: thumbTile.visible ? thumbTile.right : kindTile.right
                        anchors.leftMargin: thumbTile.visible ? 9 * root.s : 9 * root.s
                        anchors.right: appIco.left
                        anchors.rightMargin: 8 * root.s
                        height: mainText.implicitHeight
                        readonly property bool isUrl: row.kind === "url" && row.entry !== undefined && !row.entry.isImage
                        readonly property bool isCode: row.kind === "code" && row.entry !== undefined && !row.entry.isImage

                        // Code : police à chasse fixe sur un fond légèrement teinté.
                        Rectangle {
                            visible: textBox.isCode
                            x: 0
                            y: -2 * root.s
                            width: Math.min(textBox.width, mainText.x + mainText.contentWidth + 5 * root.s)
                            height: mainText.contentHeight + 4 * root.s
                            radius: 6 * root.s
                            color: Qt.alpha(Ui.kindTint("code").a > 0 ? Ui.kindTint("code") : Theme.vermLit, 0.13)
                        }
                        Text {
                            id: mainText
                            x: textBox.isCode ? 5 * root.s : 0
                            width: textBox.isUrl ? Math.min(implicitWidth, textBox.width * 0.62) : textBox.width - x
                            text: row.entry === undefined || row.entry.isImage ? ""
                                : (textBox.isUrl ? root.hostOf(row.entry.preview.trim()) : row.entry.preview)
                            color: row.entry !== undefined && row.entry.isImage
                                ? (row.selected ? Theme.dim : Theme.faint)
                                : (row.selected ? Theme.cream : Ui.label2)
                            font.family: textBox.isCode ? "monospace" : Theme.font
                            font.pixelSize: (textBox.isCode ? 11 : 11.5) * root.s
                            font.weight: row.selected || textBox.isUrl ? Font.DemiBold : Font.Medium
                            wrapMode: textBox.isUrl ? Text.NoWrap : Text.WrapAtWordBoundaryOrAnywhere
                            elide: Text.ElideRight
                            maximumLineCount: textBox.isUrl || row.swatch.length > 0 ? 1 : 2
                            textFormat: Text.PlainText
                        }
                        // Lien : le domaine en clair, le chemin en retrait.
                        Text {
                            visible: textBox.isUrl
                            anchors.left: mainText.right
                            anchors.leftMargin: 1 * root.s
                            anchors.right: parent.right
                            text: textBox.isUrl ? row.entry.preview.trim().replace(/^[a-z]+:\/\//i, "").slice(root.hostOf(row.entry.preview.trim()).length) : ""
                            color: Ui.label3
                            font.family: Theme.font
                            font.pixelSize: 10.5 * root.s
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            textFormat: Text.PlainText
                        }
                    }

                    // Application qui avait le focus à la copie.
                    Image {
                        id: appIco
                        readonly property string src: row.entry !== undefined && !row.entry.isImage && row.entry.app ? Cliphist.appIcon(row.entry.app) : ""
                        anchors.right: tail.left
                        anchors.rightMargin: src.length ? 8 * root.s : 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: src.length ? 14 * root.s : 0
                        height: 14 * root.s
                        sourceSize.width: Math.round(28 * root.s)
                        sourceSize.height: Math.round(28 * root.s)
                        fillMode: Image.PreserveAspectFit
                        smooth: true
                        asynchronous: true
                        source: src
                        opacity: row.selected ? 0.95 : 0.6
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                    }

                    // Actions de la ligne : boutons ronds au survol (épingler, aperçu, texte, supprimer) ; la touche ↵ quand elle est sélectionnée au clavier.
                    Item {
                        id: tail
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: acts.implicitWidth
                        height: 22 * root.s
                        Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                        Row {
                            id: acts
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4 * root.s

                            /** Épingler : l'entrée reste en tête de liste et survit à « Tout effacer » (Ctrl+P au clavier). */
                            RoundAct {
                                id: pinBtn
                                readonly property bool pinned: row.entry !== undefined && row.entry.pinned === true
                                visible: pinned || rowHover.hovered
                                s: root.s
                                icon: "pin"
                                active: pinned
                                tip: pinned ? "Désépingler" : "Épingler"
                                onClicked: Cliphist.togglePin(row.entry)
                            }
                            /** Capture d'écran : « Prévisualiser » ouvre la carte d'aperçu de capture (vignette, Annoter, Copier, Texte, Flouter…). */
                            RoundAct {
                                visible: row.entry !== undefined && row.entry.isImage === true && rowHover.hovered
                                s: root.s
                                icon: "eye"
                                tip: "Prévisualiser"
                                onClicked: root.previewShot(row.entry.id)
                            }
                            /** Capture : extraire le texte (tesseract), copié + notifié. */
                            RoundAct {
                                visible: row.entry !== undefined && row.entry.isShot === true && rowHover.hovered
                                s: root.s
                                icon: "type"
                                tip: "Extraire le texte"
                                onClicked: root.ocrShot(row.entry.id)
                            }
                            RoundAct {
                                visible: rowHover.hovered
                                s: root.s
                                icon: "trash"
                                danger: true
                                tip: "Supprimer"
                                onClicked: root.removeAt(row.ri)
                            }
                            KeyCap {
                                visible: row.selected && !rowHover.hovered && !row.copied
                                anchors.verticalCenter: parent.verticalCenter
                                s: root.s
                                text: "↵"
                            }
                        }
                    }
                }
            }
        }
    }

    ScrollEdge { flick: list; tone: Ui.material ? Ui.elev(1) : Theme.cardTop; s: root.s }

    /** Pied de page : total (les raccourcis — ↵ copier, ⌃X supprimer, survol = aperçu — fonctionnent toujours, sans rappel affiché). */
    Item {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        // Le total ne s'affiche que lorsqu'un filtre / une recherche réduit la liste (sinon « Tout N » le dit déjà).
        readonly property bool filtered: root.results.length !== root.counts.all
        height: filtered ? 16 * root.s : 0
        visible: filtered
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Ui.flat ? "transparent" : Theme.hair
        }
        Text {
            id: footCount
            anchors.left: parent.left
            anchors.leftMargin: 4 * root.s
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: 1 * root.s
            text: root.results.length === root.counts.all ? root.counts.all + (root.counts.all > 1 ? " éléments" : " élément")
                : root.results.length + " sur " + root.counts.all
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 10 * root.s
            font.features: { "tnum": 1 }
        }
    }

    // ── Aperçu agrandi sous forme de carte : en-tête (type, taille, application), contenu, actions.
    readonly property string pvText: Cliphist.previewText
    readonly property string pvKind: {
        var e = Cliphist.previewEntry;
        if (!e) return "";
        if (e.isImage) return "image";
        var t = pvText.trim();
        if (!t.length) return root.kindOf(e) === "code" ? "code" : root.kindOf(e);
        var lines = t.split("\n").filter(function (l) { return l.trim().length; }).length;
        var k = ClipSmart.classify(t, lines);
        if (k.length) return k;
        return root.kindOf(e) === "code" ? "code" : "text";
    }
    readonly property bool pvDanger: pvKind === "command" && ClipSmart.isDangerous(pvText.trim().replace(/^\$\s+/, ""))
    readonly property var pvKinds: ({
        url: ["LIEN", "link"], magnet: ["MAGNET", "download"], command: ["COMMANDE", "terminal"], date: ["DATE", "calendar"],
        image: ["IMAGE", "image"], code: ["CODE", "code"], text: ["TEXTE", "note"], secret: ["SECRET", "lock"],
        color: ["COULEUR", "palette"], ip: ["ADRESSE IP", "computer"], address: ["ADRESSE", "map-pin"]
    })
    property bool pvArmed: false
    property string pvMsg: ""
    Timer { id: pvDisarm; interval: 3000; onTriggered: root.pvArmed = false }
    Connections {
        target: Cliphist
        function onPreviewEntryChanged() { root.pvArmed = false; root.pvMsg = ""; ClipSmart.qbState = ""; }
    }

    Rectangle {
        id: previewPane
        visible: root.previewing
        anchors.top: filters.top
        anchors.bottom: footer.top
        anchors.bottomMargin: 4 * root.s
        anchors.left: list.right
        anchors.leftMargin: 12 * root.s
        anchors.right: parent.right
        radius: Ui.shape(16) * root.s
        color: root.pvDanger ? Qt.alpha(Theme.stateBad, 0.10) : (Ui.material ? Ui.tonal : Qt.rgba(1, 1, 1, 0.07))
        border.width: root.pvDanger || !Ui.material ? 1 : 0
        border.color: root.pvDanger ? Theme.stateBad : Ui.cardRim
        clip: true
        opacity: root.previewing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        // ── En-tête : tuile du type, type + métadonnées (heure, taille), application d'origine
        Item {
            id: pvHead
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 10 * root.s
            height: 34 * root.s

            IconTile {
                id: pvIcon
                anchors.verticalCenter: parent.verticalCenter
                s: root.s
                size: 32
                glyph: root.pvDanger ? "alert" : (root.pvKinds[root.pvKind] || root.pvKinds.text)[1]
                tint: root.pvDanger ? Theme.stateBad : Ui.kindTint(root.pvKind)
            }
            Column {
                anchors.left: pvIcon.right
                anchors.leftMargin: 9 * root.s
                anchors.right: pvSrc.left
                anchors.rightMargin: 8 * root.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * root.s
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.pvDanger ? "COMMANDE DANGEREUSE" : (root.pvKinds[root.pvKind] || root.pvKinds.text)[0]
                    color: root.pvDanger ? Theme.stateBad : Ui.label3
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.6 * root.s
                }
                Text {
                    readonly property int nw: root.pvText.trim().split(/\s+/).filter(function (w) { return w.length; }).length
                    readonly property string when: Cliphist.previewEntry === null ? "" : root.agoText(Cliphist.times[Cliphist.previewEntry.id])
                    readonly property string size: Cliphist.previewEntry === null ? ""
                        : Cliphist.previewEntry.isImage ? (pvImg.implicitWidth > 0 ? pvImg.implicitWidth + " × " + pvImg.implicitHeight + " px" : "")
                        : root.pvText.length === 0 ? "" : nw + (nw > 1 ? " mots" : " mot") + " · " + root.pvText.length + " car."
                    width: parent.width
                    elide: Text.ElideRight
                    text: when.length && size.length ? when + " · " + size : when + size
                    color: Ui.label2
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.features: { "tnum": 1 }
                }
            }
            // Application d'où vient la copie.
            Row {
                id: pvSrc
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5 * root.s
                visible: Cliphist.previewEntry !== null && Cliphist.previewEntry.app !== ""
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14 * root.s
                    height: 14 * root.s
                    sourceSize.width: Math.round(28 * root.s)
                    sourceSize.height: Math.round(28 * root.s)
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    visible: source.toString().length > 0
                    source: Cliphist.previewEntry !== null && Cliphist.previewEntry.app ? Cliphist.appIcon(Cliphist.previewEntry.app) : ""
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, 90 * root.s)
                    elide: Text.ElideRight
                    text: Cliphist.previewEntry !== null && Cliphist.previewEntry.app ? Cliphist.appName(Cliphist.previewEntry.app) : ""
                    color: Ui.label3
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                }
            }
        }
        Rectangle {
            id: pvSep
            anchors.top: pvHead.bottom
            anchors.topMargin: 6 * root.s
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Ui.flat ? "transparent" : Theme.hair
        }

        // ── Actions (en bas) : « Copier » en bouton plein, le reste en retrait
        Column {
            id: pvActions
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 10 * root.s
            spacing: 6 * root.s
            Text {
                width: parent.width
                elide: Text.ElideRight
                readonly property string msg: root.pvKind === "magnet" && ClipSmart.qbState !== "" ? ClipSmart.qbText
                    : root.pvArmed ? "Clique encore pour lancer" : root.pvMsg
                visible: msg.length > 0
                text: msg
                color: (root.pvKind === "magnet" && ClipSmart.qbBad) || root.pvArmed ? Theme.stateBad
                    : (root.pvKind === "magnet" && ClipSmart.qbState === "ok") || root.pvMsg.indexOf("✓") >= 0 ? Theme.stateGood : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
            }
            Flow {
                width: parent.width
                spacing: 6 * root.s
                CardButton {
                    s: root.s
                    primary: true
                    label: "Copier"; icon: "clipboard"
                    onClicked: { Cliphist.copy(Cliphist.previewEntry); root.requestClose(); }
                }
                // Lien : navigateurs en icônes seules
                CardButton {
                    id: ffBtn
                    s: root.s
                    visible: root.pvKind === "url"
                    appIcon: "firefox"
                    onClicked: { ClipSmart.openUrlWith("firefox", root.pvText.trim()); root.requestClose(); }
                    InfoTip { anchors.fill: parent; title: "Ouvrir dans Firefox"; show: ffBtn.hot }
                }
                CardButton {
                    id: brBtn
                    s: root.s
                    visible: root.pvKind === "url"
                    appIcon: "brave-origin"
                    onClicked: { ClipSmart.openUrlWith("brave", root.pvText.trim()); root.requestClose(); }
                    InfoTip { anchors.fill: parent; title: "Ouvrir dans Brave"; show: brBtn.hot }
                }
                CardButton {
                    s: root.s
                    visible: root.pvKind === "url" && ClipSmart.cleanUrl(root.pvText.trim()) !== root.pvText.trim()
                    label: "Copier tel quel"; icon: "clipboard"
                    onClicked: { Cliphist.copyRaw(Cliphist.previewEntry); root.requestClose(); }
                }
                // Magnet / .torrent
                CardButton { s: root.s; visible: root.pvKind === "magnet"; label: "Films"; icon: "video"; onClicked: ClipSmart.addTorrent("Films", root.pvText.trim()) }
                CardButton { s: root.s; visible: root.pvKind === "magnet"; label: "Séries"; icon: "tv"; onClicked: ClipSmart.addTorrent("Series", root.pvText.trim()) }
                CardButton { s: root.s; visible: root.pvKind === "magnet"; label: "Autre"; icon: "download"; onClicked: ClipSmart.addTorrent("", root.pvText.trim()) }
                // Commande
                CardButton {
                    s: root.s
                    visible: root.pvKind === "command"
                    armed: root.pvArmed
                    label: root.pvArmed ? "Confirmer : lancer" : root.pvDanger ? "Lancer…" : "Lancer dans kitty"
                    icon: root.pvDanger ? "alert" : "terminal"
                    onClicked: {
                        if (root.pvDanger && !root.pvArmed) { root.pvArmed = true; pvDisarm.restart(); return; }
                        ClipSmart.runShell(root.pvText.trim().replace(/^\$\s+/, ""));
                        root.requestClose();
                    }
                }
                // Date
                CardButton {
                    s: root.s
                    visible: root.pvKind === "date" && root.pvMsg.indexOf("✓") < 0
                    label: "Ajouter à l'agenda"; icon: "calendar"
                    onClicked: {
                        var d = ClipSmart.parseDate(root.pvText.trim());
                        if (!d) return;
                        Events.add(d.date, "", d.time, "", d.title || "Rappel", "");
                        root.pvMsg = "Ajouté à l'agenda ✓";
                    }
                }
                // Image : carte d'aperçu de capture, extraction du texte (icônes seules)
                CardButton {
                    id: pvViewBtn
                    s: root.s
                    visible: root.pvKind === "image" && Cliphist.previewEntry !== null
                    icon: "eye"
                    onClicked: root.previewShot(Cliphist.previewEntry.id)
                    InfoTip { anchors.fill: parent; title: "Prévisualiser"; show: pvViewBtn.hot }
                }
                CardButton {
                    id: pvOcrBtn
                    s: root.s
                    visible: root.pvKind === "image" && Cliphist.previewEntry !== null && Cliphist.previewEntry.isShot === true
                    icon: "type"
                    onClicked: root.ocrShot(Cliphist.previewEntry.id)
                    InfoTip { anchors.fill: parent; title: "Extraire le texte"; show: pvOcrBtn.hot }
                }
                CardButton {
                    id: pvDelBtn
                    s: root.s
                    icon: "trash"
                    danger: true
                    onClicked: root.removeEntry(Cliphist.previewEntry)
                    InfoTip { anchors.fill: parent; title: "Supprimer"; show: pvDelBtn.hot }
                }
            }
        }

        // ── Contenu
        Item {
            id: pvBody
            anchors.top: pvSep.bottom
            anchors.topMargin: 6 * root.s
            anchors.bottom: pvActions.top
            anchors.bottomMargin: 8 * root.s
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 10 * root.s
            anchors.rightMargin: 10 * root.s
            clip: true

            // Image : dans un cadre discret, coins arrondis sur la partie dessinée (le masque suit l'image, pas la boîte).
            Rectangle {
                anchors.fill: parent
                visible: Cliphist.previewEntry !== null && Cliphist.previewEntry.isImage
                radius: Ui.shape(12) * root.s
                color: Ui.material ? Qt.alpha(Theme.cream, 0.05) : Qt.rgba(0, 0, 0, 0.18)
            }
            Image {
                id: pvImg
                anchors.fill: parent
                anchors.margins: 5 * root.s
                visible: Cliphist.previewEntry !== null && Cliphist.previewEntry.isImage
                source: Cliphist.previewImage
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                layer.enabled: visible && status === Image.Ready
                layer.effect: MultiEffect {
                    autoPaddingEnabled: false
                    maskEnabled: true
                    maskSource: pvMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
            }
            Item {
                id: pvMask
                width: pvImg.width
                height: pvImg.height
                visible: false
                layer.enabled: true
                Rectangle {
                    anchors.centerIn: parent
                    width: pvImg.paintedWidth
                    height: pvImg.paintedHeight
                    radius: Ui.shape(10) * root.s
                    color: "white"
                }
            }

            // Code et commande : à chasse fixe sur un fond légèrement teinté.
            Rectangle {
                anchors.fill: parent
                visible: previewFlick.visible && (root.pvKind === "code" || root.pvKind === "command")
                radius: Ui.shape(10) * root.s
                color: Ui.material ? Qt.alpha(Theme.cream, 0.05) : Qt.rgba(0, 0, 0, 0.18)
            }
            Flickable {
                id: previewFlick
                anchors.fill: parent
                anchors.margins: root.pvKind === "code" || root.pvKind === "command" ? 7 * root.s : 0
                visible: Cliphist.previewEntry !== null && !Cliphist.previewEntry.isImage
                contentHeight: previewTxt.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Text {
                    id: previewTxt
                    width: previewFlick.width
                    wrapMode: Text.WrapAnywhere
                    text: Cliphist.previewText
                    color: Theme.cream
                    font.family: root.pvKind === "code" || root.pvKind === "command" ? "monospace" : Theme.font
                    font.pixelSize: 10.5 * root.s
                    lineHeight: 1.15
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
