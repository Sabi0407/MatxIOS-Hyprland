pragma ComponentBehavior: Bound

import QtQuick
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
    mLeft: 17
    mRight: 17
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
    readonly property real emptyH: search.height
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
        list.positionViewAtIndex(selectedIndex, ListView.Contain);
    }

    function activate() {
        if (results.length === 0 || selectedIndex < 0 || selectedIndex >= results.length)
            return;
        Cliphist.copy(results[selectedIndex]);
        root.requestClose();
    }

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

    Text {
        anchors.centerIn: list
        visible: root.results.length === 0 && root.query.length > 0
        text: "Aucun résultat"
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 10.5 * root.s
    }

    /** Filtres par type : Tout · Texte · Images · Liens · Code (puces M3 / poignée de verre / pastilles, selon le style). */
    ChipBar {
        id: filters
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
        boundsBehavior: Flickable.StopAtBounds
        model: root.results.length

        delegate: Item {
            id: row
            required property int index
            width: list.width
            height: leaving ? 0 : (entry && entry.isImage ? 48 : 28) * root.s
            clip: true
            Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Easing.InCubic } }

            readonly property bool leaving: entry !== undefined && root.removingId !== "" && entry.id === root.removingId
            readonly property bool fresh: entry !== undefined && root.freshId !== "" && entry.id === root.freshId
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

            readonly property var entry: root.results[index]
            readonly property bool selected: index === root.selectedIndex
            readonly property string kind: entry === undefined ? "text" : root.kindOf(entry)
            readonly property string swatch: entry === undefined ? "" : root.hexColor(entry)

            HoverHandler {
                id: rowHover
                onHoveredChanged: if (hovered) root.hoverEntry = row.entry
                onPointChanged: {
                    if (!hovered)
                        return;
                    var sp = point.scenePosition;
                    if (sp.x !== root.lastPointer.x || sp.y !== root.lastPointer.y) {
                        root.lastPointer = Qt.point(sp.x, sp.y);
                        root.selectedIndex = row.index;
                    }
                }
            }

            // Éclat de la nouvelle copie, qui s'estompe.
            Rectangle {
                anchors.fill: parent
                radius: 8 * root.s
                color: Qt.alpha(Theme.vermLit, 0.28)
                opacity: row.fresh ? 1 - row.enterT * 0.6 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.ms(900); easing.type: Easing.OutQuad } }
            }
            Rectangle {
                anchors.fill: parent
                radius: 8 * root.s
                visible: row.selected || rowHover.hovered
                color: row.selected ? Theme.frameBg : Qt.alpha(Theme.wash, 0.03)
                border.width: row.selected ? 1 : 0
                border.color: Theme.frameBorder

                // Repère de sélection : petite barre d'accent à gauche.
                Rectangle {
                    anchors.left: parent.left
                    anchors.leftMargin: 3 * root.s
                    anchors.verticalCenter: parent.verticalCenter
                    width: 2.5 * root.s
                    height: parent.height * 0.5
                    radius: width / 2
                    color: Theme.vermLit
                    opacity: row.selected ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
            }

            MouseArea {
                id: rowArea
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.selectedIndex = row.index;
                    root.activate();
                }
            }

            Item {
                anchors.fill: parent
                anchors.leftMargin: 11 * root.s
                anchors.rightMargin: 11 * root.s

                Rectangle {
                    id: thumbTile
                    anchors.verticalCenter: parent.verticalCenter
                    visible: row.entry !== undefined && row.entry.isImage
                    width: visible ? 64 * root.s : 0
                    height: 38 * root.s
                    radius: 8 * root.s
                    color: Theme.tileBg
                    border.width: 1
                    border.color: Ui.flat ? ("transparent") : (Theme.border)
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
                }

                // Type de l'entrée d'un coup d'œil : pastille de couleur, ou glyphe lien / code / note.
                Item {
                    id: kindTile
                    anchors.verticalCenter: parent.verticalCenter
                    visible: !thumbTile.visible
                    width: visible ? 16 * root.s : 0
                    height: 16 * root.s
                    Rectangle {
                        anchors.centerIn: parent
                        visible: row.swatch.length > 0
                        width: 13 * root.s
                        height: width
                        radius: width / 2
                        color: row.swatch.length ? row.swatch : "transparent"
                        border.width: 1
                        border.color: Theme.frameBorder
                    }
                    GlyphIcon {
                        anchors.centerIn: parent
                        visible: row.swatch.length === 0
                        width: 12 * root.s
                        height: 12 * root.s
                        name: row.kind === "url" ? "link" : row.kind === "code" ? "terminal" : "note"
                        color: row.selected ? Theme.vermLit : Theme.iconDim
                        stroke: 1.8
                        opacity: row.selected ? 1 : 0.75
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                    }
                }

                Item {
                    id: textBox
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: thumbTile.visible ? thumbTile.right : kindTile.right
                    anchors.leftMargin: thumbTile.visible ? 9 * root.s : 8 * root.s
                    anchors.right: appIco.left
                    anchors.rightMargin: 8 * root.s
                    height: mainText.implicitHeight
                    readonly property bool isUrl: row.kind === "url" && row.entry !== undefined && !row.entry.isImage

                    Text {
                        id: mainText
                        width: textBox.isUrl ? Math.min(implicitWidth, textBox.width * 0.62) : textBox.width
                        text: row.entry === undefined || row.entry.isImage ? ""
                            : (textBox.isUrl ? root.hostOf(row.entry.preview.trim()) : row.entry.preview)
                        color: row.entry !== undefined && row.entry.isImage
                            ? (row.selected ? Theme.dim : Theme.faint)
                            : (row.selected ? Theme.cream : Theme.subtle)
                        font.family: Theme.font
                        font.pixelSize: 11.5 * root.s
                        font.weight: row.selected || textBox.isUrl ? Font.DemiBold : Font.Medium
                        elide: Text.ElideRight
                        maximumLineCount: 1
                        textFormat: Text.PlainText
                    }
                    // Lien : le domaine en clair, le chemin en retrait.
                    Text {
                        visible: textBox.isUrl
                        anchors.left: mainText.right
                        anchors.leftMargin: 1 * root.s
                        anchors.right: parent.right
                        text: textBox.isUrl ? row.entry.preview.trim().replace(/^[a-z]+:\/\//i, "").slice(root.hostOf(row.entry.preview.trim()).length) : ""
                        color: Theme.faint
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

                Item {
                    id: tail
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    // Réserve la place des boutons visibles (épingle, œil, Aa) : le libellé se coupe (…) avant eux
                    // au lieu de passer dessous, et s'adapte à la largeur de la liste.
                    readonly property real extra: (pinBtn.pinned || rowHover.hovered ? pinBtn.width + 10 * root.s : 0)
                        + (viewBtn.visible && rowHover.hovered ? viewBtn.width + 10 * root.s : 0)
                        + (ocrBtn.visible && rowHover.hovered ? ocrBtn.implicitWidth + 10 * root.s : 0)
                    width: Math.max(ret.implicitWidth, dismiss.implicitWidth) + extra
                    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                    height: Math.max(ret.implicitHeight, dismiss.implicitHeight)

                    /** Épingler : l'entrée reste en tête de liste et survit à « Tout effacer » (Ctrl+P au clavier). */
                    Item {
                        id: pinBtn
                        readonly property bool pinned: row.entry !== undefined && row.entry.pinned === true
                        anchors.right: viewBtn.visible ? viewBtn.left : (ocrBtn.visible ? ocrBtn.left : dismiss.left)
                        anchors.rightMargin: 10 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        width: 12 * root.s
                        height: 12 * root.s
                        opacity: pinned || rowHover.hovered ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                        GlyphIcon {
                            anchors.fill: parent
                            name: "pin"
                            color: pinBtn.pinned ? Theme.vermLit : (pinArea.containsMouse ? Theme.cream : Theme.dim)
                            stroke: 1.8
                        }
                        MouseArea {
                            id: pinArea
                            anchors.fill: parent
                            anchors.margins: -6 * root.s
                            enabled: rowHover.hovered || pinBtn.pinned
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Cliphist.togglePin(row.entry)
                        }
                    }

                    Text {
                        id: ret
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: row.selected && !rowHover.hovered ? 1 : 0
                        text: "↵"
                        color: Theme.vermLit
                        font.family: Theme.font
                        font.pixelSize: 12 * root.s
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                    }

                    /** Capture d'écran : « Prévisualiser » ouvre la carte d'aperçu de capture (vignette, Annoter, Copier, Texte, Flouter…). */
                    Item {
                        id: viewBtn
                        visible: row.entry !== undefined && row.entry.isImage === true
                        anchors.right: ocrBtn.visible ? ocrBtn.left : dismiss.left
                        anchors.rightMargin: 10 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13 * root.s
                        height: 13 * root.s
                        opacity: rowHover.hovered ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                        GlyphIcon {
                            anchors.fill: parent
                            name: "eye"
                            color: viewArea.containsMouse ? Theme.vermLit : Theme.dim
                            stroke: 1.8
                        }
                        MouseArea {
                            id: viewArea
                            anchors.fill: parent
                            anchors.margins: -6 * root.s
                            enabled: rowHover.hovered
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.previewShot(row.entry.id)
                        }
                        InfoTip { anchors.fill: parent; title: "Prévisualiser"; show: viewArea.containsMouse }
                    }

                    /** Image : extraire le texte (tesseract), copié + notifié. */
                    Text {
                        id: ocrBtn
                        visible: row.entry !== undefined && row.entry.isShot === true
                        anchors.right: dismiss.left
                        anchors.rightMargin: 10 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: rowHover.hovered ? 1 : 0
                        text: "Aa"
                        color: ocrArea.containsMouse ? Theme.vermLit : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.DemiBold
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                        MouseArea {
                            id: ocrArea
                            anchors.fill: parent
                            anchors.margins: -6 * root.s
                            enabled: rowHover.hovered
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.ocrShot(row.entry.id)
                        }
                    }

                    Text {
                        id: dismiss
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: rowHover.hovered ? 1 : 0
                        text: "✕"
                        color: dismissArea.containsMouse ? Theme.cream : Theme.dim
                        font.pixelSize: 10 * root.s
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                        MouseArea {
                            id: dismissArea
                            anchors.fill: parent
                            anchors.margins: -6 * root.s
                            enabled: rowHover.hovered
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.removeAt(row.index)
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
            font.pixelSize: 9 * root.s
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
        radius: Ui.shape(14) * root.s
        color: Theme.frameBg
        border.width: 1
        border.color: root.pvDanger ? Theme.stateBad : Theme.frameBorder
        clip: true
        opacity: root.previewing ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        // ── En-tête
        Item {
            id: pvHead
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 10 * root.s
            height: 30 * root.s

            Rectangle {
                id: pvIcon
                anchors.verticalCenter: parent.verticalCenter
                width: 28 * root.s
                height: 28 * root.s
                radius: 8 * root.s
                color: Qt.alpha(root.pvDanger ? Theme.stateBad : Theme.vermLit, 0.14)
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 13 * root.s
                    height: 13 * root.s
                    name: root.pvDanger ? "alert" : (root.pvKinds[root.pvKind] || root.pvKinds.text)[1]
                    color: root.pvDanger ? Theme.stateBad : Theme.vermLit
                    stroke: 1.8
                }
            }
            Column {
                anchors.left: pvIcon.right
                anchors.leftMargin: 9 * root.s
                anchors.right: pvSrc.left
                anchors.rightMargin: 8 * root.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 1 * root.s
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.pvDanger ? "COMMANDE DANGEREUSE" : (root.pvKinds[root.pvKind] || root.pvKinds.text)[0]
                    color: root.pvDanger ? Theme.stateBad : Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 8.5 * root.s
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.6 * root.s
                }
                Text {
                    readonly property int nw: root.pvText.trim().split(/\s+/).filter(function (w) { return w.length; }).length
                    width: parent.width
                    elide: Text.ElideRight
                    text: Cliphist.previewEntry === null ? ""
                        : Cliphist.previewEntry.isImage ? (pvImg.implicitWidth > 0 ? pvImg.implicitWidth + " × " + pvImg.implicitHeight + " px" : "")
                        : root.pvText.length === 0 ? "" : nw + (nw > 1 ? " mots" : " mot") + " · " + root.pvText.length + " caractères"
                    color: Theme.subtle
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
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 9.5 * root.s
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

        // ── Actions (en bas)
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

            Image {
                id: pvImg
                anchors.fill: parent
                visible: Cliphist.previewEntry !== null && Cliphist.previewEntry.isImage
                source: Cliphist.previewImage
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
            }
            Flickable {
                id: previewFlick
                anchors.fill: parent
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
