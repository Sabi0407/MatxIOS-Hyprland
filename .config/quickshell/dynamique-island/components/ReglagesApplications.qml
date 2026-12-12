pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Applications » de la fenêtre Réglages :
 *  - Démarrage : applis lancées à l'ouverture de session (section
 *    « Applications » de autostart.lua, via hypr-autostart.py) : activer,
 *    couper, ajouter une appli installée, retirer celles ajoutées ici ;
 *  - Par défaut : appli qui ouvre chaque type de fichier (default-apps.py,
 *    xdg-mime) et terminal par défaut.
 */
Column {
    id: page

    property string tab: "demarrage"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string scripts: Quickshell.env("HOME") + "/.config/Scripts/quickshell/"
    property var startup: []
    property var defaults: []
    property string openCat: ""

    function icon(name) { return name ? Quickshell.iconPath(name, true) : ""; }
    function entryIcon(did) {
        var e = did ? DesktopEntries.byId(did) : null;
        return e ? page.icon(e.icon) : "";
    }
    // Appli de démarrage sans .desktop connu : retrouve l'entrée d'après le
    // programme lancé (« signal-desktop --start-in-tray » → signal.desktop).
    function startupIcon(a) {
        if (a.desktop) return page.entryIcon(a.desktop);
        var skip = ["hl.exec_cmd", "bash", "sh", "-lc", "sleep", "pgrep", "exec", "||", "&&", ">/dev/null"];
        var words = a.cmd.replace(/hl\.exec_cmd\(|[()"';]/g, " ").split(/\s+/);
        for (var i = 0; i < words.length; i++) {
            var w = words[i];
            if (!w || w[0] === "-" || skip.indexOf(w) >= 0 || /^[0-9]+$/.test(w)) continue;
            w = w.split("/").pop();
            var e = DesktopEntries.byId(w) || DesktopEntries.byId(w.replace(/-desktop$/, ""))
                || DesktopEntries.heuristicLookup(w);
            if (e && e.icon) return page.icon(e.icon);
        }
        return "";
    }

    Process {
        id: startupGet
        running: true
        command: ["python3", page.scripts + "hypr-autostart.py", "list"]
        stdout: StdioCollector { onStreamFinished: { try { page.startup = JSON.parse(this.text); } catch (e) {} } }
    }
    Process {
        id: startupSet
        onExited: startupGet.running = true
    }
    function startupRun(args) {
        if (startupSet.running) return;
        startupSet.command = ["python3", page.scripts + "hypr-autostart.py"].concat(args);
        startupSet.running = true;
    }

    Process {
        id: defaultsGet
        running: page.tab === "defaut"
        command: ["python3", page.scripts + "default-apps.py", "get"]
        stdout: StdioCollector { onStreamFinished: { try { page.defaults = JSON.parse(this.text); } catch (e) {} } }
    }
    Process {
        id: defaultsSet
        onExited: defaultsGet.running = true
    }

    // ══ DÉMARRAGE ════════════════════════════════════════════════════════

    ReglagesGroupe {
        visible: page.tab === "demarrage"
        title: "Au démarrage"
        note: "Pris en compte à la prochaine ouverture de session. Les services du système (île, veille, réseau…) ne sont pas listés ici."

        SettingsRow {
            visible: page.startup.length === 0
            name: "Chargement…"
            icon: "refresh"
        }
        Repeater {
            model: page.startup
            delegate: SettingsRow {
                id: srow
                required property var modelData
                required property int index
                name: srow.modelData.name
                status: srow.modelData.added ? "Ajoutée depuis Réglages" : (srow.modelData.on ? "Se lance à l'ouverture de session" : "Désactivée")
                icon: "app-window"
                iconSource: page.startupIcon(srow.modelData)
                Row {
                    spacing: 10
                    ReglagesBouton {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: srow.modelData.added
                        icon: "trash"
                        label: "Retirer"
                        onClicked: page.startupRun(["remove", srow.modelData.desktop || srow.modelData.cmd])
                    }
                    LinkToggle {
                        anchors.verticalCenter: parent.verticalCenter
                        on: srow.modelData.on
                        onToggled: page.startupRun(["set", srow.modelData.desktop ? "gtk-launch " + srow.modelData.desktop : srow.modelData.cmd, srow.modelData.on ? "off" : "on"])
                    }
                }
            }
        }
        SettingsRow {
            name: "Ajouter une appli"
            status: picker.open ? "Cherche parmi tes applis installées" : "N'importe quelle appli du lanceur"
            icon: "plus"
            last: !picker.open
            ReglagesBouton {
                label: picker.open ? "Annuler" : "Ajouter"
                primary: !picker.open
                onClicked: { picker.open = !picker.open; pickInput.text = ""; if (picker.open) pickInput.forceActiveFocus(); }
            }
        }
        Item {
            id: picker
            property bool open: false
            readonly property var matches: {
                if (!picker.open) return [];
                var q = pickInput.text.trim().toLowerCase();
                var taken = page.startup.map(function (a) { return a.desktop; });
                return DesktopEntries.applications.values.filter(function (e) {
                    return e && !e.noDisplay && taken.indexOf(e.id) < 0
                        && (q === "" || e.name.toLowerCase().indexOf(q) >= 0 || e.id.toLowerCase().indexOf(q) >= 0);
                }).sort(function (a, b) { return a.name.localeCompare(b.name); }).slice(0, 8);
            }
            visible: picker.open
            width: parent.width
            height: picker.open ? pickCol.implicitHeight + 16 : 0

            Column {
                id: pickCol
                x: 16
                y: 4
                width: parent.width - 32
                spacing: 4

                Rectangle {
                    width: parent.width
                    height: 34
                    radius: 12
                    color: Theme.cardBot
                    border.width: 1
                    border.color: pickInput.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : "transparent"
                    GlyphIcon {
                        id: pickIcon
                        anchors.left: parent.left
                        anchors.leftMargin: 11
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13
                        height: 13
                        name: "search"
                        color: Theme.faint
                        stroke: 2
                    }
                    TextInput {
                        id: pickInput
                        anchors.left: pickIcon.right
                        anchors.leftMargin: 8
                        anchors.right: parent.right
                        anchors.rightMargin: 10
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.cream
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        selectByMouse: true
                        selectionColor: Theme.vermLit
                        clip: true
                        Keys.onEscapePressed: picker.open = false
                        onAccepted: if (picker.matches.length > 0) { page.startupRun(["add", picker.matches[0].id]); picker.open = false; }
                        Text {
                            visible: pickInput.text === ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: "Nom de l'appli…"
                            color: Theme.faint
                            font: pickInput.font
                        }
                    }
                }
                Repeater {
                    model: picker.matches
                    delegate: AppLine {
                        required property var modelData
                        width: pickCol.width
                        appName: modelData.name
                        iconSrc: page.icon(modelData.icon)
                        onClicked: { page.startupRun(["add", modelData.id]); picker.open = false; }
                    }
                }
            }
        }
    }

    // ══ PAR DÉFAUT ═══════════════════════════════════════════════════════

    ReglagesGroupe {
        visible: page.tab === "defaut"
        title: "Ouvrir avec"

        SettingsRow {
            visible: page.defaults.length === 0
            name: "Recherche des applis installées…"
            icon: "refresh"
            last: true
        }
        Repeater {
            model: page.defaults
            delegate: Column {
                id: cat
                required property var modelData
                required property int index
                readonly property bool open: page.openCat === cat.modelData.id
                width: parent.width

                SettingsRow {
                    name: cat.modelData.label
                    status: cat.modelData.currentName
                    icon: ({ web: "globe", fichiers: "folder", video: "video", audio: "music", image: "image", pdf: "book-open", texte: "note", archive: "archive", mail: "mail", terminal: "terminal" })[cat.modelData.id] || "app-window"
                    last: cat.index === page.defaults.length - 1 && !cat.open
                    ReglagesBouton {
                        // aussi quand l'appli actuelle n'est pas (plus) installée
                        visible: cat.modelData.apps.length > 1
                            || (cat.modelData.apps.length === 1 && cat.modelData.apps[0].id !== cat.modelData.current)
                        label: cat.open ? "Fermer" : "Changer"
                        onClicked: page.openCat = cat.open ? "" : cat.modelData.id
                    }
                }
                Column {
                    visible: cat.open
                    x: 16
                    width: parent.width - 32
                    bottomPadding: 8
                    spacing: 2
                    Repeater {
                        model: cat.open ? cat.modelData.apps : []
                        delegate: AppLine {
                            required property var modelData
                            width: parent.width
                            appName: modelData.name
                            iconSrc: page.icon(modelData.icon)
                            selected: modelData.id === cat.modelData.current
                            onClicked: {
                                if (defaultsSet.running) return;
                                defaultsSet.command = ["python3", page.scripts + "default-apps.py", "set", cat.modelData.id, modelData.id];
                                defaultsSet.running = true;
                                page.openCat = "";
                            }
                        }
                    }
                }
            }
        }
    }

    /** Ligne d'appli cliquable : icône, nom, coche si choisie. */
    component AppLine: Rectangle {
        id: line
        property string appName: ""
        property string iconSrc: ""
        property bool selected: false
        signal clicked()
        height: 34
        radius: 8
        color: line.selected ? Qt.alpha(Theme.vermLit, 0.14) : (lineArea.containsMouse ? Theme.frameBg : "transparent")
        Row {
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10
            Image {
                anchors.verticalCenter: parent.verticalCenter
                width: 20
                height: 20
                sourceSize: Qt.size(40, 40)
                source: line.iconSrc
                visible: line.iconSrc !== ""
                asynchronous: true
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: line.appName
                color: line.selected ? Theme.vermLit : Theme.cream
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: line.selected ? Font.DemiBold : Font.Normal
            }
        }
        Text {
            visible: line.selected
            anchors.right: parent.right
            anchors.rightMargin: 12
            anchors.verticalCenter: parent.verticalCenter
            text: "✓"
            color: Theme.vermLit
            font.pixelSize: 13
        }
        MouseArea { id: lineArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: line.clicked() }
    }
}
