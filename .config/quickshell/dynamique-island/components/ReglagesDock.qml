pragma ComponentBehavior: Bound

import QtQuick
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

    ReglagesGroupe {
        title: "Affichage"
        note: "Masqué, un dock se réduit à une petite forme sombre au bord bas et s'ouvre quand la souris la touche. Super+Maj+H l'ouvre au clavier."
        SettingsRow {
            name: "Dock du bas"
            icon: "power"
            info: "Disponible avec les trois styles d'île (Complet, Bubble, Barre) : collé au bord de l'écran, un seul coin arrondi."
            LinkToggle { on: Flags.bottomDock; onToggled: Flags.bottomDock = !Flags.bottomDock }
        }
        SettingsRow {
            name: "Capture d'écran en bas"
            icon: "camera"
            LinkToggle { on: Flags.captureCorner; onToggled: Flags.captureCorner = !Flags.captureCorner }
        }
        SettingsRow {
            name: "Ouvrir au survol du bord"
            icon: "cursor"
            info: "Désactivé : le dock ne s'ouvre qu'avec le raccourci clavier."
            LinkToggle { on: Flags.dockOpenOnHover; onToggled: Flags.dockOpenOnHover = !Flags.dockOpenOnHover }
        }
        SettingsRow {
            name: "Taille du dock"
            icon: "scaling"
            status: Flags.dockScale + " %"
            SettingsSeg {
                plain: true
                options: [{ label: "Petit", value: 70 }, { label: "Normal", value: 85 }, { label: "Grand", value: 100 }, { label: "Très grand", value: 115 }]
                value: Flags.dockScale
                onPicked: (v) => Flags.dockScale = v
            }
        }
        SettingsRow {
            name: "Taille sur l'écran du portable"
            icon: "computer"
            status: Flags.dockInternalScale + " %"
            info: "Multiplie la taille du dock sur l'écran intégré (eDP) : à pixels égaux il paraît plus petit que sur un grand écran externe."
            SettingsSeg {
                plain: true
                options: [{ label: "100", value: 100 }, { label: "115", value: 115 }, { label: "130", value: 130 }, { label: "150", value: 150 }]
                value: Flags.dockInternalScale
                onPicked: (v) => Flags.dockInternalScale = v
            }
        }
        SettingsRow {
            name: "Délai de fermeture"
            icon: "clock"
            status: Flags.dockCloseDelay + " ms"
            SettingsSeg {
                plain: true
                options: [{ label: "Vite", value: 150 }, { label: "Normal", value: 250 }, { label: "Lent", value: 500 }, { label: "Très lent", value: 1000 }]
                value: Flags.dockCloseDelay
                onPicked: (v) => Flags.dockCloseDelay = v
            }
        }
        SettingsRow {
            name: "Caché en plein écran"
            icon: "monitor"
            last: true
            info: "Activé : le survol ne l'ouvre pas pendant une vidéo ou un jeu en plein écran (le raccourci clavier l'ouvre quand même)."
            LinkToggle { on: Flags.dockHideFullscreen; onToggled: Flags.dockHideFullscreen = !Flags.dockHideFullscreen }
        }
    }

    ReglagesGroupe {
        title: "Masquage automatique"
        note: "Désactivé, le dock reste affiché (sur l'écran externe s'il est branché, sinon sur le portable) et les fenêtres lui laissent la place. Les deux coins deviennent une petite capsule qui s'ouvre au survol."
        SettingsRow {
            name: "Dock central"
            icon: "power"
            LinkToggle { on: !Flags.dockPinned; onToggled: Flags.dockPinned = !Flags.dockPinned }
        }
        SettingsRow {
            name: "Capture et enregistrement"
            icon: "camera"
            LinkToggle { on: !Flags.capturePinned; onToggled: Flags.capturePinned = !Flags.capturePinned }
        }
        SettingsRow {
            name: "Son et luminosité"
            icon: "speaker"
            last: true
            LinkToggle { on: !Flags.soundPinned; onToggled: Flags.soundPinned = !Flags.soundPinned }
        }
    }

    ReglagesDockButtons {}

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
