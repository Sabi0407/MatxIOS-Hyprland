pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"
import "../lib/fuzzy.js" as Fuzzy

/**
 * Raccourcis (Super+Alt+X) : tous les raccourcis de Hyprland, une case par action avec ses touches, et une recherche (touche,
 * action ou rubrique). Relus à chaque ouverture dans la configuration par hypr-keybinds-clean.py, donc toujours à jour.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true
    implicitHeight: content.implicitHeight

    property var binds: []
    property string query: ""

    readonly property real maxListH: 330 * root.s
    readonly property real headH: 26 * root.s
    readonly property real rowH: 36 * root.s
    readonly property real tallH: 46 * root.s
    readonly property real gap: 5 * root.s

    // ── Touches : noms de la configuration → ce qui est écrit sur le clavier (AZERTY)
    readonly property var keyNames: ({
        "Shift": "Maj", "Enter": "Entrée", "Space": "Espace", "Esc": "Échap", "ESCAPE": "Échap", "Delete": "Suppr",
        "Left": "←", "Right": "→", "Up": "↑", "Down": "↓",
        "ampersand": "1", "eacute": "2", "quotedbl": "3", "'": "4", "parenleft": "5", "-": "6", "egrave": "7", "underscore": "8",
        "ccedilla": "9", "agrave": "0", "parenright": ")", "semicolon": ";",
        "Wheel Up": "Molette ↑", "Wheel Down": "Molette ↓", "Mouse Left": "Clic gauche", "Mouse Right": "Clic droit",
        "Lid Close": "Fermer le capot", "Lid Open": "Ouvrir le capot", "Numpad +": "Pavé +", "Numpad -": "Pavé −"
    })
    readonly property var sectionNames: ({ "Workspaces": "Bureaux", "Lancements": "Ouvrir", "Zoom": "Loupe" })
    function keysOf(combo) {
        return combo.split(" + ").map(function (k) {
            var held = k.indexOf(" (maintenir)");
            if (held > 0) return { t: k.slice(0, held), held: true };
            return { t: root.keyNames[k] !== undefined ? root.keyNames[k] : k, held: false };
        });
    }

    /** Raccourcis prêts à afficher : deux raccourcis voisins qui font la même chose (← → ↑ ↓, Échap ou Entrée) partagent leur case. */
    readonly property var entries: {
        var out = [], last = null;
        for (var i = 0; i < root.binds.length; i++) {
            var b = root.binds[i], keys = root.keysOf(b.combo), mods = keys.slice(0, -1), end = keys[keys.length - 1];
            var modText = mods.map(function (k) { return k.t; }).join("+");
            var words = b.combo + " " + modText + " " + end.t + " " + b.action + " " + b.section + " " + (root.sectionNames[b.section] || "") + " " + b.subsection;
            if (last && last.section === b.section && last.sub === b.subsection && last.action === b.action && last.modText === modText && !end.held) {
                last.ends.push(end.t);
                last.count++;
                last.hay += " " + Fuzzy.fold(words);
                last.keys.push(Fuzzy.fold(end.t));
                continue;
            }
            last = { section: b.section, sub: b.subsection, action: b.action, mods: mods.map(function (k) { return k.t; }), modText: modText,
                     ends: [end.t], held: end.held, count: 1, hay: Fuzzy.fold(words), keys: keys.map(function (k) { return Fuzzy.fold(k.t); }) };
            out.push(last);
        }
        return out;
    }
    /** Tous les mots doivent être trouvés ; une lettre seule parmi d'autres mots désigne une touche (« super x »). */
    readonly property var shown: {
        var ws = Fuzzy.fold(root.query).split(/[\s+]+/).filter(function (w) { return w.length; });
        if (!ws.length) return root.entries;
        return root.entries.filter(function (e) {
            return ws.every(function (w) { return ws.length > 1 && w.length === 1 ? e.keys.indexOf(w) >= 0 : e.hay.indexOf(w) >= 0; });
        });
    }
    function total(l) { return l.reduce(function (n, e) { return n + e.count; }, 0); }

    /** Lignes de la liste : titres de rubrique { head, note } et raccourcis { e }. */
    readonly property var rows: {
        var out = [], last = "";
        root.shown.forEach(function (e) {
            var k = e.section + "|" + e.sub;
            if (k !== last) {
                var name = root.sectionNames[e.section] || e.section, note = "", m = /^(.*?) \((.*)\)$/.exec(e.sub);
                var sub = m ? m[1] : e.sub;
                if (m) note = m[2];
                out.push({ head: e.section === "Modes" && sub ? sub : sub ? name + " · " + sub : name, note: note });
                last = k;
            }
            out.push({ e: e });
        });
        return out;
    }
    function heightOf(r) { return r.head !== undefined ? headH : r.e.action.length > 42 ? tallH : rowH; }
    readonly property real rowsH: root.rows.reduce(function (h, r) { return h + root.heightOf(r); }, 0) + Math.max(0, root.rows.length - 1) * root.gap

    function scrollBy(dy) { list.contentY = Math.max(list.originY, Math.min(list.originY + Math.max(0, list.contentHeight - list.height), list.contentY + dy)); }

    onQueryChanged: list.positionViewAtBeginning()
    onActiveChanged: {
        if (active) {
            search.text = "";
            reader.running = true;
            list.positionViewAtBeginning();
            Qt.callLater(function () { search.input.forceActiveFocus(); });
        }
    }

    Process {
        id: reader
        command: ["python3", "-I", Quickshell.env("HOME") + "/.config/Scripts/quickshell/hypr-keybinds-clean.py"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.binds = JSON.parse(this.text); } catch (e) {} }
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 8 * root.s

        PageHead {
            s: root.s
            title: "RACCOURCIS"
            info: root.binds.length === 0 ? "Lecture…" : root.query.trim().length ? root.total(root.shown) + " sur " + root.binds.length : String(root.binds.length)
        }

        SearchField {
            id: search
            width: parent.width
            s: root.s
            onTextChanged: root.query = text
            onMoved: (d) => root.scrollBy(d * (root.rowH + root.gap))
            onDismissed: root.requestClose()
            onKeyPressed: (e) => {
                if (e.key === Qt.Key_PageDown || e.key === Qt.Key_PageUp) {
                    root.scrollBy((e.key === Qt.Key_PageDown ? 1 : -1) * (list.height - root.rowH));
                    e.accepted = true;
                }
            }
        }

        Item {
            width: parent.width
            height: root.rows.length ? Math.min(root.maxListH, root.rowsH) : 100 * root.s

            EmptyState {
                visible: root.rows.length === 0 && root.binds.length > 0
                anchors.centerIn: parent
                s: root.s
                compact: true
                glyph: "search"
                title: "Aucun résultat"
                hint: "Essayez une touche ou un autre mot."
            }

            ListView {
                id: list
                anchors.fill: parent
                // La bordure de la dernière case ne doit pas être coupée.
                anchors.bottomMargin: -1 * root.s
                spacing: root.gap
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.rows

                delegate: Item {
                    id: row
                    required property var modelData
                    readonly property var e: modelData.e !== undefined ? modelData.e : null
                    width: list.width
                    height: root.heightOf(modelData)

                    // ── Titre de rubrique ; à droite, quand il s'applique (« après Super+R »)
                    Text {
                        visible: row.e === null
                        anchors.left: parent.left
                        anchors.leftMargin: 2 * root.s
                        anchors.right: note.left
                        anchors.rightMargin: 8 * root.s
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3 * root.s
                        elide: Text.ElideRight
                        text: row.e === null ? row.modelData.head.toUpperCase() : ""
                        color: Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.4 * root.s
                    }
                    Text {
                        id: note
                        visible: row.e === null
                        anchors.right: parent.right
                        anchors.rightMargin: 2 * root.s
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 3 * root.s
                        text: row.e === null ? row.modelData.note : ""
                        color: Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 10.5 * root.s
                        font.weight: Font.Medium
                    }

                    // ── Un raccourci : ce qu'il fait, puis ses touches
                    Case {
                        visible: row.e !== null
                        anchors.fill: parent
                        s: root.s
                        radius: 14 * root.s

                        Text {
                            anchors.left: parent.left
                            anchors.leftMargin: 13 * root.s
                            anchors.right: caps.left
                            anchors.rightMargin: 10 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            text: row.e ? row.e.action : ""
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 11.5 * root.s
                            font.weight: Font.Medium
                            wrapMode: Text.WordWrap
                            maximumLineCount: row.height > root.rowH ? 2 : 1
                            elide: Text.ElideRight
                        }

                        Row {
                            id: caps
                            anchors.right: parent.right
                            anchors.rightMargin: 9 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4 * root.s

                            component Hint: Text {
                                anchors.verticalCenter: parent ? parent.verticalCenter : undefined
                                color: Theme.subtle
                                font.family: Theme.font
                                font.pixelSize: 10.5 * root.s
                                font.weight: Font.Medium
                            }

                            Repeater {
                                model: row.e ? row.e.mods : []
                                KeyCap {
                                    required property string modelData
                                    s: root.s
                                    text: modelData
                                }
                            }
                            Repeater {
                                model: row.e ? row.e.ends : []
                                Row {
                                    id: end
                                    required property string modelData
                                    required property int index
                                    spacing: 4 * root.s
                                    Hint { visible: end.index > 0 && "←→↑↓".indexOf(end.modelData) < 0; text: "ou" }
                                    KeyCap { s: root.s; text: end.modelData }
                                }
                            }
                            Hint { visible: row.e !== null && row.e.held; text: "maintenu" }
                        }
                    }
                }
            }
            ScrollEdge { flick: list; tone: Ui.material ? Ui.elev(1) : Theme.cardTop; s: root.s }
            WheelScroller { anchors.fill: list; s: root.s; flick: list }
        }
    }
}
