pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Raccourcis » de la fenêtre Réglages : tous les raccourcis de
 * keybindings.lua (même extraction que le panneau Super+Shift+R), groupés par
 * section, avec une recherche. Clic sur la touche d'un raccourci → éditeur :
 * modificateurs (Super, Ctrl, Maj, Alt) + nom de la touche, puis
 * hypr-keybind-set.py réécrit la ligne (conflits refusés, sauvegarde,
 * rechargement d'Hyprland, retour arrière en cas d'erreur).
 */
Column {
    id: page

    property string tab: "liste"
    readonly property bool listMode: page.tab === "liste"

    width: parent ? parent.width : 0
    spacing: 18

    readonly property string scripts: Quickshell.env("HOME") + "/.config/Scripts/quickshell"
    property var entries: []
    property string filter: ""
    property int editing: -1          // n° de ligne en cours de modification
    property var editMods: []
    property string editKey: ""
    property string message: ""
    property bool messageBad: false
    property bool confirmDelete: false   // 1er clic sur Supprimer = demande de confirmation

    function load() { if (!loader.running) loader.running = true; }
    Component.onCompleted: load()

    Process {
        id: loader
        // clean.py lance lui-même l'extraction (hypr-keybinds-data.sh) : ~4 s.
        command: ["python3", page.scripts + "/hypr-keybinds-clean.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.entries = JSON.parse(this.text); } catch (e) { page.entries = []; }
            }
        }
    }

    Process {
        id: setter
        stdout: StdioCollector {
            onStreamFinished: {
                var out = this.text.trim();
                page.messageBad = out.indexOf("OK") !== 0;
                page.message = page.messageBad ? out.replace(/^(ERREUR|CONFLIT): /, "")
                    : out === "OK supprimé" ? "Raccourci supprimé (la ligne est gardée en commentaire dans keybindings.lua)"
                    : "Raccourci changé : " + out.slice(3) + " (déjà actif)";
                if (!page.messageBad) { page.editing = -1; page.load(); }
            }
        }
    }

    /** Raccourci modifiable : un hl.bind simple, hors souris. */
    function editable(e) {
        return e.kind !== "bindm" && /^hl\.bind\((mainMod \.\. )?"[^"]*"/.test(e.raw || "");
    }

    /** Modificateurs et touche actuels, lus dans la ligne Lua. */
    function startEdit(e) {
        var m = (e.raw || "").match(/^hl\.bind\((mainMod \.\. )?"([^"]*)"/);
        if (!m) return;
        var toks = m[2].split("+").map(function (t) { return t.trim(); }).filter(function (t) { return t.length; });
        var mods = toks.slice(0, -1).map(function (t) { return t.toUpperCase() === "CONTROL" ? "CTRL" : t.toUpperCase(); });
        if (m[1]) mods.push("SUPER");
        page.editMods = mods;
        page.editKey = toks.length ? toks[toks.length - 1] : "";
        page.editing = e.line;
        page.confirmDelete = false;
        page.message = "";
    }

    function remove() {
        if (setter.running) return;
        if (!page.confirmDelete) { page.confirmDelete = true; return; }
        page.confirmDelete = false;
        setter.command = ["python3", page.scripts + "/hypr-keybind-set.py", "--delete", String(page.editing)];
        setter.running = true;
    }

    function toggleMod(mod) {
        var a = page.editMods.slice();
        var i = a.indexOf(mod);
        if (i >= 0) a.splice(i, 1); else a.push(mod);
        page.editMods = a;
    }

    function apply() {
        if (setter.running || page.editKey.trim() === "") return;
        setter.command = ["python3", page.scripts + "/hypr-keybind-set.py", String(page.editing), page.editMods.join(","), page.editKey.trim()];
        setter.running = true;
    }

    function matches(e) {
        var t = page.filter.trim().toLowerCase();
        if (!t) return true;
        return (e.action + " " + e.combo + " " + e.section + " " + (e.subsection || "")).toLowerCase().indexOf(t) >= 0;
    }
    readonly property var shown: page.entries.filter(function (e) { return page.matches(e); })
    readonly property var sections: {
        var seen = [];
        for (var i = 0; i < page.shown.length; i++)
            if (seen.indexOf(page.shown[i].section) < 0) seen.push(page.shown[i].section);
        return seen;
    }

    // ── Clavier dessiné ─────────────────────────────────────────────────
    ClavierAzerty {
        visible: page.tab === "clavier"
        entries: page.entries
    }

    // ── Recherche ──────────────────────────────────────────────────────
    Rectangle {
        visible: page.listMode
        width: parent.width
        height: 36
        radius: 12
        color: Theme.cardTop
        border.width: 1
        border.color: rsearch.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : "transparent"

        GlyphIcon {
            id: rsIcon
            anchors.left: parent.left
            anchors.leftMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            name: "search"
            color: Theme.faint
            stroke: 2
        }
        TextInput {
            id: rsearch
            anchors.left: rsIcon.right
            anchors.leftMargin: 9
            anchors.right: count.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.cream
            font.family: Theme.fontUi
            font.pixelSize: 12
            selectByMouse: true
            selectionColor: Theme.vermLit
            clip: true
            onTextEdited: page.filter = text
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: rsearch.text === ""
                text: "Chercher une action ou une touche (ex. thunar, Super + E)"
                color: Theme.faint
                font: rsearch.font
            }
        }
        Text {
            id: count
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: loader.running && page.entries.length === 0 ? "Chargement…" : page.shown.length + " raccourcis"
            color: Theme.faint
            font.family: Theme.fontUi
            font.pixelSize: 11
        }
    }

    Text {
        visible: page.listMode && page.message.length > 0
        width: parent.width
        text: page.message
        wrapMode: Text.WordWrap
        color: page.messageBad ? Theme.stateBad : Theme.stateGood
        font.family: Theme.fontUi
        font.pixelSize: 11
    }

    // ── Sections ───────────────────────────────────────────────────────
    Repeater {
        model: page.sections
        delegate: ReglagesGroupe {
            id: grp
            required property string modelData
            visible: page.listMode
            title: grp.modelData

            Repeater {
                model: page.shown.filter(function (e) { return e.section === grp.modelData; })
                delegate: Column {
                    id: line
                    required property var modelData
                    readonly property bool canEdit: page.editable(line.modelData)
                    readonly property bool open: page.editing === line.modelData.line
                    width: parent ? parent.width : 0

                    SettingsRow {
                        name: line.modelData.action
                        status: line.modelData.subsection || ""
                        captionOnFocus: true
                        icon: line.modelData.kind === "bindm" ? "mouse" : ""

                        // La touche, façon touches de clavier ; clic = modifier.
                        Rectangle {
                            width: keyText.implicitWidth + 20
                            height: 26
                            radius: 8
                            color: line.open ? Qt.alpha(Theme.vermLit, 0.18) : (keyArea.containsMouse && line.canEdit ? Theme.frameBg : Theme.cardBot)
                            border.width: 1
                            border.color: line.open ? Qt.alpha(Theme.vermLit, 0.6) : "transparent"
                            Text {
                                id: keyText
                                anchors.centerIn: parent
                                text: line.modelData.combo
                                color: line.open ? Theme.vermLit : Theme.cream
                                font.family: Theme.fontUi
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                            }
                            MouseArea {
                                id: keyArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: line.canEdit ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: {
                                    if (!line.canEdit) {
                                        page.messageBad = true;
                                        page.message = "« " + line.modelData.action + " » n'est pas modifiable ici (raccourci généré ou souris).";
                                    } else if (line.open) {
                                        page.editing = -1;
                                    } else {
                                        page.startEdit(line.modelData);
                                    }
                                }
                            }
                        }
                    }

                    // Éditeur : modificateurs + touche
                    Rectangle {
                        visible: line.open
                        width: parent.width
                        height: visible ? editRow.childrenRect.height + 20 : 0
                        radius: 12
                        color: Theme.cardBot
                        border.width: 1
                        border.color: "transparent"

                        // Flow : passe à la ligne si la fenêtre est étroite.
                        Flow {
                            id: editRow
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8

                            Repeater {
                                model: [{ id: "SUPER", label: "Super" }, { id: "CTRL", label: "Ctrl" },
                                        { id: "SHIFT", label: "Maj" }, { id: "ALT", label: "Alt" }]
                                delegate: Rectangle {
                                    id: modChip
                                    required property var modelData
                                    readonly property bool on: page.editMods.indexOf(modChip.modelData.id) >= 0
                                    width: modText.implicitWidth + 20
                                    height: 28
                                    radius: 8
                                    color: modChip.on ? Qt.alpha(Theme.vermLit, 0.18) : "transparent"
                                    border.width: 1
                                    border.color: modChip.on ? Qt.alpha(Theme.vermLit, 0.6) : "transparent"
                                    Text {
                                        id: modText
                                        anchors.centerIn: parent
                                        text: modChip.modelData.label
                                        color: modChip.on ? Theme.vermLit : Theme.subtle
                                        font.family: Theme.fontUi
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: page.toggleMod(modChip.modelData.id)
                                    }
                                }
                            }

                            Text {
                                height: 28
                                verticalAlignment: Text.AlignVCenter
                                text: "+"
                                color: Theme.faint
                                font.family: Theme.fontUi
                                font.pixelSize: 13
                            }

                            Rectangle {
                                width: 120
                                height: 28
                                radius: 8
                                color: Theme.cardTop
                                border.width: 1
                                border.color: keyInput.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : "transparent"
                                TextInput {
                                    id: keyInput
                                    anchors.fill: parent
                                    anchors.leftMargin: 10
                                    anchors.rightMargin: 10
                                    verticalAlignment: TextInput.AlignVCenter
                                    text: page.editKey
                                    color: Theme.cream
                                    font.family: Theme.fontUi
                                    font.pixelSize: 12
                                    selectByMouse: true
                                    clip: true
                                    onTextEdited: page.editKey = text
                                    Keys.onReturnPressed: page.apply()
                                    Keys.onEscapePressed: page.editing = -1
                                }
                            }

                            ReglagesBouton {
                                label: setter.running ? "…" : "Enregistrer"
                                primary: true
                                enabled: !setter.running && page.editKey.trim().length > 0
                                onClicked: page.apply()
                            }
                            ReglagesBouton {
                                label: "Annuler"
                                onClicked: page.editing = -1
                            }
                            ReglagesBouton {
                                label: page.confirmDelete ? "Confirmer ?" : "Supprimer"
                                icon: "trash"
                                enabled: !setter.running
                                onClicked: page.remove()
                            }
                        }
                    }
                }
            }
        }
    }

    Text {
        visible: page.listMode
        width: parent.width
        text: "Touche : une lettre ou un chiffre (E, 5), ou un nom de touche : Return, space, Tab, Escape, Delete, Print, F1…F12, left, right, up, down, less. "
            + "Un raccourci déjà pris est refusé. Supprimer désactive la ligne (gardée en commentaire). Chaque changement garde une copie de keybindings.lua dans ~/.local/state/backups."
        wrapMode: Text.WordWrap
        color: Theme.faint
        font.family: Theme.fontUi
        font.pixelSize: 10
        lineHeight: 1.2
    }

    ReglagesMultiTap {
        visible: page.tab === "multi"
        width: parent.width
    }
}
