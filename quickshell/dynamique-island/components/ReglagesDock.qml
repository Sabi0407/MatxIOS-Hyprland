pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray
import "../Singletons"

/**
 * Réglages › Dock : le dock du bas (Complet, Bubble, Barre) — affichage, boutons et ordre, lanceurs personnalisés.
 * Réglages dans Flags (bottomDock, dockOpenOnHover, dockCloseDelay, dockHideFullscreen, dockLayout, dockCustom) ; lus par BottomDock.
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    // ── Aperçu du dock tel qu'il est vraiment (même forme, mêmes boutons, même ordre, ta taille) sur ton fond d'écran actuel.
    readonly property string wallFile: (wallCur.text() || "").trim()
    readonly property bool wallIsImage: /\.(png|jpe?g|webp|bmp|avif)$/i.test(page.wallFile)
    readonly property string wallSrc: page.wallFile.length === 0 ? ""
        : "file://" + (page.wallIsImage ? page.wallFile : Quickshell.env("HOME") + "/.cache/hyprlock/dynamic-wallpaper.png")
    FileView {
        id: wallCur
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island-wallpaper"
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
    }
    /** Applis en arrière-plan (mêmes règles que le dock) : le bouton n'existe que s'il y en a. */
    readonly property var trayItems: SystemTray.items.values.filter(function (it) {
        var key = ((it.id || "") + " " + (it.title || "") + " " + (it.tooltipTitle || "")).toLowerCase();
        return !/(nm[ _-]?applet|blueman|network[- ]?manager|bluetooth[- ]?manager)/.test(key);
    })
    readonly property int trayCount: trayItems.length
    readonly property var trayIcons: trayItems.map(function (it) { return it.icon; }).slice(0, 3)
    function glyphOf(k) {
        var m = { moon: "moon", power: "shutdown", energie: "gauge", ecrans: "monitor", terminal: "terminal", clipboard: "clipboard",
                  capture: "camera", phonebox: "phone", tray: "tray", cours: Cours.active ? "school" : "home", more: "more" };
        return m[k] || (dockButtons.info(k) || ({})).icon || "grid";
    }
    /** Boutons réellement présents dans le dock : la disposition, moins ceux rangés dans le menu « … » et ceux dont la condition manque (mode nuit en mode cours, applis sans icône, écrans sans externe). */
    readonly property var previewKeys: {
        var keys = dockButtons.enabledKeys, more = keys.indexOf("more") >= 0, out = [], folded = false;
        for (var j = 0; j < keys.length; j++) {
            var f = keys[j];
            if (f === "terminal" || f === "clipboard" || f === "capture" || f.indexOf("c:") === 0) folded = true;
        }
        for (var i = 0; i < keys.length; i++) {
            var k = keys[i];
            if (more && (k === "terminal" || k === "clipboard" || k === "capture" || k.indexOf("c:") === 0)) continue;
            if (k === "more" && !folded) continue;
            if (k === "moon" && Cours.active) continue;
            if (k === "tray" && page.trayCount === 0) continue;
            if (k === "ecrans" && !Displays.connected) continue;
            out.push(k);
        }
        return out;
    }
    Rectangle {
        id: hero
        width: parent.width
        height: heroCol.implicitHeight + 32
        radius: Ui.shape(Ui.material ? 28 : 20)
        color: Ui.material ? Ui.card : "transparent"
        border.width: Ui.material ? 0 : 1
        border.color: Ui.cardRim
        Column {
            id: heroCol
            x: 16; y: 16
            width: parent.width - 32
            spacing: 12
            Rectangle {
                id: prev
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, 640)
                // Bandeau : seulement le bas de l'écran (là où est le dock), avec ton fond derrière.
                height: Math.round(56 * zf * k + 70 * k + 36)
                radius: Ui.shape(16)
                color: Qt.alpha(Theme.cream, 0.08)
                clip: true
                /** Écran 1920 × 1080 en réduction, avec ton fond ; le dock est à sa vraie place (bas, centré, marge de 8 px), agrandi de 100 % pour rester lisible, à ta taille (« Taille du dock »). */
                readonly property real zf: DockPins.zoomFor(null)
                readonly property real rowW: page.previewKeys.reduce(function (acc, key) { return acc + (key === "maj" ? 76 : 40) + 10; }, -10)
                readonly property real k: Math.min(width / 1920 * 2.0, (width - 28) / Math.max(1, (rowW + 28) * zf))
                Image {
                    id: wallImg
                    // L'écran entier (16:9) calé sur le bas du bandeau : on n'en voit que la bande du bas.
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width
                    height: Math.round(width * 9 / 16)
                    source: page.wallSrc
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: 1120
                }
                // Le dock, dessiné comme le vrai : carte de 56 px arrondie à fond d'île, boutons ronds de 40 px, 10 px entre deux, glyphes de 18 px.
                Rectangle {
                    id: capsule
                    visible: Flags.bottomDock && page.previewKeys.length > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.max(3, 8 * prev.k)
                    width: (prev.rowW + 28) * prev.zf * prev.k
                    height: 56 * prev.zf * prev.k
                    radius: height / 2
                    color: Ui.liquid ? DockPins.fill : Qt.alpha(Ui.material ? Ui.surface : Theme.cardTop, DockPins.fillAlpha)
                    Row {
                        anchors.centerIn: parent
                        spacing: 10 * prev.zf * prev.k
                        Repeater {
                            model: page.previewKeys
                            delegate: Rectangle {
                                id: slot
                                required property string modelData
                                readonly property bool triple: modelData === "maj"
                                width: (triple ? 76 : 40) * prev.zf * prev.k
                                height: 40 * prev.zf * prev.k
                                radius: height / 2
                                color: Ui.tileOff
                                // Applis en arrière-plan : leurs vraies icônes, 3 au plus qui se chevauchent (comme le vrai dock).
                                Item {
                                    visible: slot.modelData === "tray" && page.trayIcons.length > 0
                                    anchors.fill: parent
                                    Repeater {
                                        model: page.trayIcons
                                        delegate: Image {
                                            required property var modelData
                                            required property int index
                                            readonly property int n: page.trayIcons.length
                                            width: 17 * prev.zf * prev.k
                                            height: width
                                            x: (slot.width - (17 + (n - 1) * 9) * prev.zf * prev.k) / 2 + index * 9 * prev.zf * prev.k
                                            anchors.verticalCenter: parent.verticalCenter
                                            z: n - index
                                            source: modelData
                                            sourceSize.width: 34
                                            sourceSize.height: 34
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                        }
                                    }
                                }
                                GlyphIcon {
                                    visible: !slot.triple && !(slot.modelData === "tray" && page.trayIcons.length > 0)
                                    forceMaterial: true
                                    anchors.centerIn: parent
                                    width: 18 * prev.zf * prev.k
                                    height: width
                                    name: page.glyphOf(slot.modelData)
                                    color: (slot.modelData === "power" && Flags.keepAwake) ? Dyn.primary : Theme.cream
                                    stroke: 1.8
                                }
                                Row {
                                    visible: slot.triple
                                    x: 2 * prev.zf * prev.k
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: 0
                                    Repeater {
                                        model: ["arch", "server"]
                                        delegate: Item {
                                            required property string modelData
                                            width: 36 * prev.zf * prev.k
                                            height: slot.height
                                            GlyphIcon {
                                                forceMaterial: true
                                                anchors.centerIn: parent
                                                width: (modelData === "arch" ? 14 : 16) * prev.zf * prev.k
                                                height: width
                                                name: modelData
                                                color: Theme.cream
                                                stroke: 1.8
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                ReglagesTitre {
                    visible: !Flags.bottomDock
                    anchors.centerIn: parent
                    text: "Dock désactivé"
                }
            }
            ReglagesNote {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: !Flags.bottomDock ? "Le dock du bas est désactivé."
                    : (Flags.dockPinned ? "Permanent" : "S'ouvre au survol du bord bas") + "  ·  taille " + Flags.dockScale + " %  ·  " + page.previewKeys.length + " bouton" + (page.previewKeys.length > 1 ? "s" : "")
            }
        }
    }

    ReglagesGroupe {
        title: "Affichage"
        note: "Masqué, un dock se réduit à une petite forme sombre au bord bas et s'ouvre quand la souris la touche. Super+Maj+H l'ouvre au clavier."
        SettingsRow {
            flag: "bottomDock"
            name: "Dock du bas"
            icon: "power"
            info: "Disponible avec les trois styles d'île (Complet, Bubble, Barre) : collé au bord de l'écran, un seul coin arrondi."
            LinkToggle { on: Flags.bottomDock; onToggled: Flags.bottomDock = !Flags.bottomDock }
        }
        SettingsRow {
            info: "Affiche le coin de capture et d'enregistrement en bas à gauche."
            flag: "captureCorner"
            name: "Capture d'écran en bas"
            icon: "camera"
            LinkToggle { on: Flags.captureCorner; onToggled: Flags.captureCorner = !Flags.captureCorner }
        }
        SettingsRow {
            flag: "dockOpenOnHover"
            name: "Ouvrir au survol du bord"
            icon: "cursor"
            info: "Désactivé : le dock ne s'ouvre qu'avec le raccourci clavier."
            LinkToggle { on: Flags.dockOpenOnHover; onToggled: Flags.dockOpenOnHover = !Flags.dockOpenOnHover }
        }
        SettingsRow {
            info: "Taille du dock et de ses icônes."
            flag: "dockScale"
            name: "Taille du dock"
            icon: "scaling"
            last: true
            status: Flags.dockScale + " %"
            ReglagesSelect {
                options: [{ label: "Petit", value: 70 }, { label: "Normal", value: 85 }, { label: "Grand", value: 100 }, { label: "Très grand", value: 115 }]
                value: Flags.dockScale
                onPicked: (v) => Flags.dockScale = v
            }
        }
    }

    ReglagesGroupe {
        title: "Masquage automatique"
        note: "Désactivé, le dock reste affiché sur l'écran choisi plus bas (ou le seul écran allumé) et les fenêtres lui laissent la place. Les deux coins deviennent une petite capsule qui s'ouvre au survol."
        SettingsRow {
            info: "Activé : le dock se cache et revient au survol du bas de l'écran. Désactivé : il reste affiché."
            flag: "dockPinned"
            name: "Dock central"
            icon: "power"
            LinkToggle { on: !Flags.dockPinned; onToggled: Flags.dockPinned = !Flags.dockPinned }
        }
        SettingsRow {
            info: "Activé : le coin capture se cache et revient au survol. Désactivé : il reste affiché."
            flag: "capturePinned"
            name: "Capture et enregistrement"
            icon: "camera"
            LinkToggle { on: !Flags.capturePinned; onToggled: Flags.capturePinned = !Flags.capturePinned }
        }
        SettingsRow {
            info: "Activé : le coin son se cache et revient au survol. Désactivé : il reste affiché."
            flag: "soundPinned"
            name: "Son et luminosité"
            icon: "speaker"
            last: Quickshell.screens.length <= 1
            LinkToggle { on: !Flags.soundPinned; onToggled: Flags.soundPinned = !Flags.soundPinned }
        }
        SettingsRow {
            info: "Écran où restent les docks dont le masquage automatique est désactivé. Les autres docks suivent l'écran actif."
            flag: "dockPinScreen"
            name: "Écran des docks permanents"
            icon: "monitor"
            visible: Quickshell.screens.length > 1
            last: true
            SettingsSeg {
                plain: true
                options: [{ label: "Interne", value: "interne" }, { label: "Externe", value: "externe" }]
                value: Flags.dockPinScreen
                onPicked: (v) => Flags.dockPinScreen = v
            }
        }
    }

    ReglagesDockButtons { id: dockButtons }

    ReglagesGroupe {
        id: lanceurs
        title: "Lanceurs personnalisés"
        note: "Ajoutez vos propres boutons : un clic exécute la commande. Ils apparaissent ensuite dans « Boutons et ordre »."

        property string newName: ""
        property string newCmd: ""
        property string newIcon: "grid"
        readonly property var customs: {
            try { var a = JSON.parse(Flags.dockCustom || "[]"); return Array.isArray(a) ? a : []; } catch (e) { return []; }
        }
        function add() {
            var n = newName.trim(), c = newCmd.trim();
            if (!n.length || !c.length) return;
            var list = customs.slice(), id = 1;
            list.forEach(function (x) { id = Math.max(id, parseInt(x.id) + 1 || 1); });
            list.push({ id: String(id), name: n, icon: newIcon, cmd: c });
            Flags.dockCustom = JSON.stringify(list);
            var parts = String(Flags.dockLayout || "").split(",").filter(function (s) { return s.length; });
            parts.push("c:" + id);
            Flags.dockLayout = parts.join(",");
            newName = ""; newCmd = "";
        }
        function remove(id) {
            Flags.dockCustom = JSON.stringify(customs.filter(function (x) { return x.id !== id; }));
            Flags.dockLayout = String(Flags.dockLayout || "").split(",").filter(function (s) { return s !== "c:" + id; }).join(",");
        }

        Repeater {
            model: lanceurs.customs
            delegate: SettingsRow {
                id: cl
                required property var modelData
                name: modelData.name
                icon: modelData.icon || "grid"
                sub: modelData.cmd
                ReglagesBouton { icon: "trash"; label: "Retirer"; danger: true; onClicked: lanceurs.remove(cl.modelData.id) }
            }
        }
        SettingsRow {
            info: "Nom affiché pour ce lanceur."
            name: "Nom"
            icon: "note"
            Rectangle {
                width: 220; height: 28; radius: Ui.material ? 14 : 8
                color: Ui.field
                border.width: nameIn.activeFocus ? 1 : 0
                border.color: Theme.vermLit
                TextInput {
                    id: nameIn
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    selectByMouse: true
                    clip: true
                    maximumLength: 24
                    text: lanceurs.newName
                    onTextChanged: lanceurs.newName = text
                    Text { visible: nameIn.text === ""; anchors.verticalCenter: parent.verticalCenter; text: "ex. Obsidian"; color: Theme.faint; font: nameIn.font }
                }
            }
        }
        SettingsRow {
            info: "Commande lancée au clic, comme dans un terminal."
            name: "Commande"
            icon: "terminal"
            Rectangle {
                width: 220; height: 28; radius: Ui.material ? 14 : 8
                color: Ui.field
                border.width: cmdIn.activeFocus ? 1 : 0
                border.color: Theme.vermLit
                TextInput {
                    id: cmdIn
                    anchors.fill: parent
                    anchors.leftMargin: 10; anchors.rightMargin: 10
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    selectByMouse: true
                    clip: true
                    maximumLength: 200
                    text: lanceurs.newCmd
                    onTextChanged: lanceurs.newCmd = text
                    onAccepted: lanceurs.add()
                    Text { visible: cmdIn.text === ""; anchors.verticalCenter: parent.verticalCenter; text: "ex. obsidian"; color: Theme.faint; font: cmdIn.font }
                }
            }
        }
        SettingsRow {
            info: "Icône du lanceur."
            name: "Icône"
            icon: "grid"
            last: true
            Row {
                spacing: 8
                ReglagesSelect {
                    options: [{ label: "Grille", value: "grid" }, { label: "Terminal", value: "terminal" }, { label: "Web", value: "globe" },
                              { label: "Dossier", value: "folder" }, { label: "Note", value: "note" }, { label: "Code", value: "code" },
                              { label: "Vidéo", value: "video" }, { label: "Image", value: "image" }, { label: "Musique", value: "music" },
                              { label: "Courrier", value: "mail" }, { label: "Serveur", value: "server" }, { label: "Maison", value: "home" }]
                    value: lanceurs.newIcon
                    onPicked: (v) => lanceurs.newIcon = v
                }
                ReglagesBouton { label: "Ajouter"; icon: "plus"; primary: true; onClicked: { lanceurs.add(); nameIn.text = ""; cmdIn.text = ""; } }
            }
        }
    }
}
