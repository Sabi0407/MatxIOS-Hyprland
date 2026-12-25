pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Réglages › Raccourcis › Multi-appuis : une touche, plusieurs actions selon le nombre
 * d'appuis rapides (1, 2 ou 3). Lu par multi-tap.sh (flags multiTap / multiTapWindow).
 */
Column {
    id: page

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property var actions: [
        { label: "Rien", value: "none" },
        { label: "Firefox", value: "firefox" }, { label: "Firefox privé", value: "firefox-private" },
        { label: "Brave Origin", value: "brave" }, { label: "Brave Tor", value: "brave-tor" },
        { label: "Terminal", value: "terminal" }, { label: "Fichiers", value: "files" },
        { label: "Lanceur", value: "launcher" }, { label: "Réglages", value: "settings" },
        { label: "Alimentation", value: "menu" }, { label: "Verrouiller", value: "lock" },
        { label: "Veille", value: "sleep" }, { label: "Redémarrer", value: "reboot" }, { label: "Éteindre", value: "off" }
    ]
    readonly property var builtin: [
        { id: "superb", title: "Super + B", icon: "globe", defs: ["firefox", "brave", "none"] },
        { id: "superaltb", title: "Super + Alt + B", icon: "shield", defs: ["firefox-private", "brave-tor", "none"] },
        { id: "superesc", title: "Super + Échap · bouton d'alimentation", icon: "shutdown", defs: ["menu", "lock", "sleep", "reboot", "off"], slots: 5 }
    ]

    property var customs: parseCustoms()
    function parseCustoms() { try { return JSON.parse(Flags.customTaps || "[]"); } catch (e) { return []; } }
    Connections { target: Flags; function onCustomTapsChanged() { page.customs = page.parseCustoms(); } }
    readonly property var shortcuts: builtin.concat(customs.map(function (c) {
        return { id: c.id, title: c.mods.replace(/ \+ /g, " + ").replace("SUPER", "Super").replace("ALT", "Alt").replace("SHIFT", "Maj").replace("CTRL", "Ctrl") + " + " + c.key.toUpperCase(),
                 icon: "keyboard", defs: ["none", "none", "none"], custom: true };
    }))

    property bool adding: false
    property string newMods: "SUPER"
    property string newKey: ""
    function addCustom() {
        var k = newKey.trim();
        if (!/^[A-Za-z0-9_]+$/.test(k)) return;
        var list = customs.slice();
        for (var i = 0; i < list.length; i++) if (list[i].mods === newMods && list[i].key.toLowerCase() === k.toLowerCase()) return;
        var n = 1;
        list.forEach(function (c) { n = Math.max(n, parseInt(c.id.slice(1)) + 1); });
        list.push({ id: "c" + n, mods: newMods, key: k });
        Flags.customTaps = JSON.stringify(list);
        newKey = "";
        applyTimer.restart();
    }
    function removeCustom(id) {
        Flags.customTaps = JSON.stringify(customs.filter(function (c) { return c.id !== id; }));
        reset(id);
        applyTimer.restart();
    }
    Timer { id: applyTimer; interval: 700; onTriggered: gen.running = true }
    Process { id: gen; command: [Quickshell.env("HOME") + "/.config/Scripts/system/ile/gen-custom-taps.sh"] }

    property var cfg: { try { return JSON.parse(Flags.multiTap || "{}"); } catch (e) { return {}; } }
    Connections { target: Flags; function onMultiTapChanged() { page.cfg = (function () { try { return JSON.parse(Flags.multiTap || "{}"); } catch (e) { return {}; } })(); } }

    function get(id, n, defs) { var a = page.cfg[id]; return (a && a[n] !== undefined) ? a[n] : defs[n]; }
    function setAction(id, n, v, defs) {
        var o = Object.assign({}, page.cfg);
        var a = defs.map(function (d, i) { return page.get(id, i, defs); });
        a[n] = v;
        o[id] = a;
        Flags.multiTap = JSON.stringify(o);
    }
    function reset(id) {
        var o = Object.assign({}, page.cfg);
        delete o[id];
        Flags.multiTap = JSON.stringify(o);
    }
    function isDefault(id) { return page.cfg[id] === undefined; }

    ReglagesGroupe {
        title: "Réglages communs"

        SettingsRow {
            info: "Temps maximal entre deux appuis pour qu'ils comptent comme un double ou triple appui."
            flag: "multiTapWindow"
            name: "Rapidité des appuis"
            icon: "stopwatch"
            SettingsSeg {
                plain: true
                options: [{ label: "Rapide", value: 330 }, { label: "Normal", value: 450 }, { label: "Lent", value: 650 }]
                value: Flags.multiTapWindow
                onPicked: (v) => Flags.multiTapWindow = v
            }
        }
        SettingsRow {
            info: "Durée du compte à rebours avant l'extinction."
            flag: "powerOffDelay"
            name: "Délai avant l'extinction"
            icon: "clock"
            last: true
            ReglagesSelect {
                options: [{ label: "Tout de suite", value: 0 }, { label: "3 s", value: 3 }, { label: "5 s", value: 5 }, { label: "10 s", value: 10 }]
                value: Flags.powerOffDelay
                onPicked: (v) => Flags.powerOffDelay = v
            }
        }
    }

    Item {
        width: page.width
        height: 34
        ReglagesBouton {
            anchors.right: parent.right
            primary: Ui.material
            icon: page.adding ? "close" : "plus"
            label: page.adding ? "Fermer" : "Nouveau raccourci"
            onClicked: page.adding = !page.adding
        }
    }

    ReglagesGroupe {
        visible: page.adding
        title: "Nouveau raccourci"

        SettingsRow {
            info: "Touches à tenir avec la touche du raccourci (Super, Alt…)."
            name: "Modificateurs"
            icon: "keyboard"
            ReglagesSelect {
                options: [{ label: "Super", value: "SUPER" }, { label: "Super+Alt", value: "SUPER + ALT" },
                          { label: "Super+Maj", value: "SUPER + SHIFT" }, { label: "Ctrl+Alt", value: "CTRL + ALT" }]
                value: page.newMods
                onPicked: (v) => page.newMods = v
            }
        }
        SettingsRow {
            info: "Touche du nouveau raccourci."
            name: "Touche"
            icon: "keyboard"
            last: true
            Row {
                spacing: 8
                Rectangle {
                    width: 90; height: 28; radius: Ui.material ? 14 : 8
                    color: Ui.field
                    border.width: keyIn.activeFocus ? 1 : 0
                    border.color: Theme.vermLit
                    TextInput {
                        id: keyIn
                        anchors.fill: parent
                        anchors.leftMargin: 10; anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: Theme.cream
                        font.family: Theme.fontUi
                        font.pixelSize: 12
                        selectByMouse: true
                        clip: true
                        maximumLength: 16
                        text: page.newKey
                        onTextChanged: page.newKey = text
                        onAccepted: { page.addCustom(); page.adding = false; }
                        ReglagesNote {
                            visible: keyIn.text === ""
                            anchors.verticalCenter: parent.verticalCenter
                            text: "ex. G"
                            font: keyIn.font
                        }
                    }
                }
                ReglagesBouton {
                    label: "Ajouter"
                    icon: "plus"
                    onClicked: { page.addCustom(); keyIn.text = ""; page.adding = false; }
                }
            }
        }
    }

    Repeater {
        model: page.shortcuts
        delegate: ReglagesGroupe {
            id: grp
            required property var modelData
            title: modelData.title
            note: modelData.id === "superesc" ? "Remplace le bouton power du PC (aucun signal reçu)." : ""

            SettingsRow {
                name: grp.modelData.slots === 5 ? "1 à 5 appuis" : "1 · 2 · 3 appuis"
                info: grp.modelData.slots === 5 ? "Chaque case = action quand tu appuies 1 à 5 fois de suite sur la touche. Par défaut : 1 menu, 2 verrouiller, 3 mise en veille, 4 redémarrer, 5 éteindre (extinction propre : toutes les fenêtres sont fermées d'abord). « Rien » dans les dernières cases supprime l'attente." : "Chaque case = action quand tu appuies 1, 2 ou 3 fois de suite sur la touche. « Rien » en 2 et 3 supprime l'attente."
                icon: grp.modelData.icon
                last: page.isDefault(grp.modelData.id) && !grp.modelData.custom
                Flow {
                    spacing: 6
                    width: grp.modelData.slots === 5 ? Math.min(page.width * 0.62, 500) : implicitWidth
                    Repeater {
                        model: grp.modelData.slots === 5 ? [0, 1, 2, 3, 4] : [0, 1, 2]
                        delegate: ReglagesSelect {
                            required property int modelData
                            width: grp.modelData.slots === 5 ? 96 : 112
                            options: page.actions
                            value: page.get(grp.modelData.id, modelData, grp.modelData.defs)
                            onPicked: (v) => page.setAction(grp.modelData.id, modelData, v, grp.modelData.defs)
                        }
                    }
                }
            }
            SettingsRow {
                visible: !page.isDefault(grp.modelData.id) || !!grp.modelData.custom
                name: grp.modelData.custom ? "Gérer" : "Actions d'origine"
                icon: "undo"
                last: true
                Row {
                    spacing: 8
                    ReglagesBouton {
                        visible: !page.isDefault(grp.modelData.id)
                        label: "Rétablir"
                        icon: "undo"
                        onClicked: page.reset(grp.modelData.id)
                    }
                    ReglagesBouton {
                        visible: !!grp.modelData.custom
                        label: "Supprimer"
                        icon: "trash"
                        onClicked: page.removeCustom(grp.modelData.id)
                    }
                }
            }
        }
    }
}
