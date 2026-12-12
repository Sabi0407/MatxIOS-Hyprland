pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Clavier AZERTY dessiné (Réglages › Raccourcis › Clavier) : pour la
 * combinaison de modificateurs choisie, chaque touche est colorée si elle
 * est déjà prise (accent) ou laissée libre (neutre). Survol / clic : l'action
 * liée s'affiche en dessous. `entries` = liste des raccourcis (combo, action).
 */
Column {
    id: kb

    property var entries: []
    property string mods: "Super"      // "Super", "Super + Shift", "Super + Alt", "Super + Ctrl", ""
    property string picked: ""

    width: parent ? parent.width : 0
    spacing: 14

    // Nom d'une touche dans les combos → identifiant de touche physique.
    readonly property var alias: ({
        "ampersand": "&", "eacute": "é", "quotedbl": "\"", "apostrophe": "'", "parenleft": "(",
        "minus": "-", "egrave": "è", "underscore": "_", "ccedilla": "ç", "agrave": "à",
        "parenright": ")", "equal": "=", "less": "<", "Esc": "Échap", "ESCAPE": "Échap", "Escape": "Échap",
        "Enter": "Entrée", "Return": "Entrée", "Space": "Espace", "Delete": "Suppr", "Print": "Impr",
        "Left": "←", "Right": "→", "Up": "↑", "Down": "↓", "Tab": "Tab", "section": "²"
    })
    function keyOf(name) { return kb.alias[name] !== undefined ? kb.alias[name] : name; }

    // Actions par touche pour le filtre de modificateurs courant.
    readonly property var used: {
        var map = {};
        for (var i = 0; i < kb.entries.length; i++) {
            var parts = kb.entries[i].combo.split(" + ");
            var key = kb.keyOf(parts.pop());
            if (parts.join(" + ") === kb.mods)
                map[key] = (map[key] ? map[key] + " · " : "") + kb.entries[i].action;
        }
        return map;
    }
    readonly property int count: Object.keys(kb.used).length

    // [libellé, largeur en unités]
    readonly property var rows: [
        [["Échap", 1], ["F1", 1], ["F2", 1], ["F3", 1], ["F4", 1], ["F5", 1], ["F6", 1], ["F7", 1], ["F8", 1], ["F9", 1], ["F10", 1], ["F11", 1], ["F12", 1], ["Impr", 1], ["Suppr", 1]],
        [["²", 1], ["&", 1], ["é", 1], ["\"", 1], ["'", 1], ["(", 1], ["-", 1], ["è", 1], ["_", 1], ["ç", 1], ["à", 1], [")", 1], ["=", 1], ["⌫", 2]],
        [["Tab", 1.5], ["A", 1], ["Z", 1], ["E", 1], ["R", 1], ["T", 1], ["Y", 1], ["U", 1], ["I", 1], ["O", 1], ["P", 1], ["^", 1], ["$", 1], ["Entrée", 1.5]],
        [["Verr Maj", 1.75], ["Q", 1], ["S", 1], ["D", 1], ["F", 1], ["G", 1], ["H", 1], ["J", 1], ["K", 1], ["L", 1], ["M", 1], ["ù", 1], ["*", 1], ["", 1.25]],
        [["Maj", 1.25], ["<", 1], ["W", 1], ["X", 1], ["C", 1], ["V", 1], ["B", 1], ["N", 1], [",", 1], [";", 1], [":", 1], ["!", 1], ["Maj", 2.75]],
        [["Ctrl", 1.25], ["Super", 1.25], ["Alt", 1.25], ["Espace", 6.25], ["AltGr", 1.25], ["←", 1], ["↑", 1], ["↓", 1], ["→", 1]]
    ]
    readonly property real unit: (kb.width - 24 - 14 * 4) / 15   // 15 unités par rangée, 14 espaces de 4 px

    // Choix des modificateurs
    Row {
        spacing: 6
        Repeater {
            model: [["Super", "Super"], ["Super + Shift", "Super + Maj"], ["Super + Alt", "Super + Alt"], ["Super + Ctrl", "Super + Ctrl"], ["", "Sans Super"]]
            delegate: Rectangle {
                id: mchip
                required property var modelData
                readonly property bool on: kb.mods === mchip.modelData[0]
                width: mtext.implicitWidth + 22
                height: 28
                radius: Ui.shape(14)
                color: mchip.on ? Theme.vermLit : (marea.containsMouse ? Theme.frameBg : "transparent")
                border.width: 1
                border.color: mchip.on ? Theme.vermLit : Theme.frameBorder
                Text {
                    id: mtext
                    anchors.centerIn: parent
                    text: mchip.modelData[1]
                    color: mchip.on ? Theme.cardBot : Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: marea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { kb.mods = mchip.modelData[0]; kb.picked = ""; }
                }
            }
        }
    }

    // Le clavier
    Rectangle {
        width: parent.width
        height: keys.implicitHeight + 24
        radius: Ui.shape(16)
        color: Theme.cardTop
        border.width: 1
        border.color: Theme.border

        Column {
            id: keys
            x: 12
            y: 12
            spacing: 4
            Repeater {
                model: kb.rows
                delegate: Row {
                    id: krow
                    required property var modelData
                    spacing: 4
                    Repeater {
                        model: krow.modelData
                        delegate: Rectangle {
                            id: key
                            required property var modelData
                            readonly property string id_: key.modelData[0]
                            readonly property bool modKey: ["Ctrl", "Super", "Alt", "Maj", "AltGr"].indexOf(key.id_) >= 0
                            readonly property bool taken: kb.used[key.id_] !== undefined
                            readonly property bool sel: key.id_ !== "" && kb.picked === key.id_
                            width: key.modelData[1] * kb.unit + (key.modelData[1] - 1) * 4
                            height: 34
                            radius: 8
                            color: key.sel ? Theme.vermLit
                                : key.taken ? Qt.alpha(Theme.vermLit, 0.28)
                                : key.modKey && kb.mods.indexOf(key.id_ === "Maj" ? "Shift" : key.id_) >= 0 ? Qt.alpha(Theme.cream, 0.18)
                                : Theme.cardBot
                            border.width: 1
                            border.color: key.taken ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
                            Text {
                                anchors.centerIn: parent
                                text: key.id_
                                color: key.sel ? Theme.cardBot : key.taken ? Theme.bright : Theme.subtle
                                font.family: Theme.fontUi
                                font.pixelSize: key.id_.length > 3 ? 9 : 11
                                font.weight: key.taken ? Font.Bold : Font.Normal
                            }
                            MouseArea {
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onEntered: kb.picked = key.id_
                            }
                        }
                    }
                }
            }
        }
    }

    // Légende + touche survolée
    Rectangle {
        width: parent.width
        height: 52
        radius: Ui.shape(14)
        color: Theme.cardTop
        border.width: 1
        border.color: Theme.border
        Column {
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.right: parent.right
            anchors.rightMargin: 16
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: kb.entries.length === 0 ? "Chargement des raccourcis…"
                    : kb.picked === "" ? (kb.count + " touche" + (kb.count > 1 ? "s" : "") + " prise" + (kb.count > 1 ? "s" : "") + " avec " + (kb.mods || "aucun modificateur") + " · survole une touche")
                    : (kb.mods ? kb.mods + " + " : "") + kb.picked + "  →  " + (kb.used[kb.picked] || "libre")
                color: kb.picked !== "" && !kb.used[kb.picked] ? Theme.stateGood : Theme.bright
                font.family: Theme.fontUi
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
            Text {
                text: "Accent = déjà prise · neutre = libre. Pour en changer une : onglet Liste, clic sur sa touche."
                color: Theme.faint
                font.family: Theme.fontUi
                font.pixelSize: 10
            }
        }
    }
}
