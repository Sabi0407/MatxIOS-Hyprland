pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Onglets « Disposition » et « Bureaux » de Réglages › Fenêtres, via
 * hypr-layout-set.py : disposition des fenêtres (dwindle / master), terminal
 * avalé, retour au bureau précédent et règles « appli → bureau » (écrites
 * dans configs/comportement.lua, généré).
 */
Column {
    id: page

    property string tab: "disposition"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string helper: Quickshell.env("HOME") + "/.config/Scripts/quickshell/hypr-layout-set.py"
    property var lay: ({})
    readonly property var rules: page.lay.rules || []
    property string message: ""

    Process {
        id: getter
        running: true
        command: ["python3", page.helper, "get"]
        stdout: StdioCollector { onStreamFinished: { try { page.lay = JSON.parse(this.text); } catch (e) {} } }
    }
    Process {
        id: setter
        stderr: StdioCollector { onStreamFinished: page.message = this.text.trim() }
        onExited: getter.running = true
    }

    function set(key, v) {
        if (setter.running) return;
        var o = Object.assign({}, page.lay);
        o[key] = v;
        page.lay = o;
        page.message = "";
        setter.command = ["python3", page.helper, "set", key, String(v)];
        setter.running = true;
    }
    function saveRules(list) {
        if (setter.running) return;
        var o = Object.assign({}, page.lay);
        o.rules = list;
        page.lay = o;
        page.message = "";
        setter.command = ["python3", page.helper, "rules-set", JSON.stringify(list)];
        setter.running = true;
    }
    function ruleName(r) {
        if (r.match === "title") return "Titre contenant « " + r.pattern.replace(/^\.\*|\.\*$/g, "") + " »";
        return r.pattern.replace(/^\^\(?|\)?\$$/g, "").split("|").map(function (x) { return x.split(".").pop(); }).join(" · ");
    }

    Text {
        visible: page.message.length > 0
        width: parent.width
        text: page.message
        wrapMode: Text.WordWrap
        color: Theme.stateBad
        font.family: Theme.fontUi
        font.pixelSize: 11
    }

    // ══ DISPOSITION ══════════════════════════════════════════════════════

    ReglagesGroupe {
        visible: page.tab === "disposition"
        title: "Disposition"

        SettingsRow {
            name: "Rangement des fenêtres"
            status: page.lay.layout === "master" ? "Une grande fenêtre principale, les autres empilées à côté" : "Chaque nouvelle fenêtre partage la place de la fenêtre active"
            icon: "layers"
            last: true
            SettingsSeg {
plain: true
                options: [{ label: "Partage", value: "dwindle" }, { label: "Principale + pile", value: "master" }]
                value: page.lay.layout
                onPicked: (v) => page.set("layout", v)
            }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "disposition" && page.lay.layout !== "master"
        title: "Mode partage"

        SettingsRow {
            name: "Nouvelle fenêtre"
            icon: "app-window"
            SettingsSeg {
plain: true
                options: [{ label: "Côté souris", value: 0 }, { label: "Gauche / haut", value: 1 }, { label: "Droite / bas", value: 2 }]
                value: page.lay.force_split
                onPicked: (v) => page.set("force_split", v)
            }
        }
        SettingsRow {
            name: "Découpage selon la souris"
            icon: "expand"
            LinkToggle { on: !!page.lay.smart_split; onToggled: page.set("smart_split", !page.lay.smart_split) }
        }
        SettingsRow {
            name: "Garder le sens du découpage"
            icon: "layers"
            last: true
            LinkToggle { on: !!page.lay.preserve_split; onToggled: page.set("preserve_split", !page.lay.preserve_split) }
        }
    }

    // ══ COMPORTEMENT ═════════════════════════════════════════════════════

    ReglagesGroupe {
        visible: page.tab === "comportement"
        title: "Fenêtres"

        SettingsRow {
            name: "Une seule fenêtre : plein cadre"
            info: "Sans espace, ni bordure, ni arrondi quand elle est seule sur le bureau"
            icon: "expand"
            LinkToggle { on: !!page.lay.smart_gaps; onToggled: page.set("smart_gaps", !page.lay.smart_gaps) }
        }
        SettingsRow {
            name: "Aimanter les fenêtres flottantes"
            icon: "layers"
            last: !page.lay.snap
            LinkToggle { on: !!page.lay.snap; onToggled: page.set("snap", !page.lay.snap) }
        }
        SettingsRow {
            visible: !!page.lay.snap
            name: "Distance entre fenêtres"
            icon: "app-window"
            ReglagesSlider {
                from: 1; to: 40; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.lay.snap_window_gap === undefined ? 1 : page.lay.snap_window_gap
                onCommitted: (v) => page.set("snap_window_gap", Math.round(v))
            }
        }
        SettingsRow {
            visible: !!page.lay.snap
            name: "Distance au bord de l'écran"
            icon: "expand"
            last: true
            ReglagesSlider {
                from: 1; to: 40; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.lay.snap_monitor_gap === undefined ? 1 : page.lay.snap_monitor_gap
                onCommitted: (v) => page.set("snap_monitor_gap", Math.round(v))
            }
        }
        SettingsRow {
            name: "Redimensionner en tirant sur le bord"
            icon: "scaling"
            last: !page.lay.resize_on_border
            LinkToggle { on: !!page.lay.resize_on_border; onToggled: page.set("resize_on_border", !page.lay.resize_on_border) }
        }
        SettingsRow {
            visible: !!page.lay.resize_on_border
            name: "Zone de saisie du bord"
            icon: "expand"
            last: true
            ReglagesSlider {
                from: 0; to: 40; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.lay.grab_area === undefined ? 0 : page.lay.grab_area
                onCommitted: (v) => page.set("grab_area", Math.round(v))
            }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "comportement"
        title: "Focus et plein écran"

        SettingsRow {
            name: "Donner le focus à l'appli qui le demande"
            icon: "eye"
            LinkToggle { on: !!page.lay.focus_on_activate; onToggled: page.set("focus_on_activate", !page.lay.focus_on_activate) }
        }
        SettingsRow {
            name: "Fenêtre qui s'ouvre pendant un plein écran"
            icon: "windows"
            ReglagesSelect {
                options: [{ label: "Reste derrière", value: 0 }, { label: "Prend la place", value: 1 }, { label: "Sort du plein écran", value: 2 }]
                value: page.lay.fullscreen_takeover
                onPicked: (v) => page.set("fullscreen_takeover", v)
            }
        }
        SettingsRow {
            name: "Opacité en plein écran"
            icon: "sun"
            ReglagesSlider {
                from: 0.3; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.lay.fullscreen_opacity === undefined ? 1 : page.lay.fullscreen_opacity
                onCommitted: (v) => page.set("fullscreen_opacity", v.toFixed(2))
            }
        }
        SettingsRow {
            name: "Espace entre les bureaux"
            icon: "layers"
            ReglagesSlider {
                from: 0; to: 60; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.lay.gaps_workspaces === undefined ? 0 : page.lay.gaps_workspaces
                onCommitted: (v) => page.set("gaps_workspaces", Math.round(v))
            }
        }
        SettingsRow {
            visible: page.lay.layout !== "master"
            name: "Redimensionnement intelligent"
            info: "Tirer un bord agit sur la fenêtre voisine la plus proche (partage)"
            icon: "scaling"
            last: true
            LinkToggle { on: !!page.lay.smart_resizing; onToggled: page.set("smart_resizing", !page.lay.smart_resizing) }
        }
    }

    // ══ BUREAUX ══════════════════════════════════════════════════════════

    ReglagesGroupe {
        visible: page.tab === "bureaux"
        title: "Navigation"
        folded: true

        SettingsRow {
            name: "Revenir au bureau précédent"
            info: "Rappuyer sur Super + le numéro du bureau où tu es te ramène au bureau d'avant"
            icon: "layers"
            last: true
            LinkToggle { on: !!page.lay.back_and_forth; onToggled: page.set("back_and_forth", !page.lay.back_and_forth) }
        }
    }

    ReglagesGroupe {
        folded: true
        adv: true
        visible: page.tab === "disposition" && page.lay.layout === "master"
        title: "Mode principale + pile"

        SettingsRow {
            name: "Nouvelle fenêtre"
            icon: "app-window"
            SettingsSeg {
plain: true
                options: [{ label: "Devient principale", value: "master" }, { label: "Va dans la pile", value: "slave" }]
                value: page.lay.master_new
                onPicked: (v) => page.set("master_new", v)
            }
        }
        SettingsRow {
            name: "Place de la principale"
            icon: "expand"
            ReglagesSelect{
                options: [{ label: "Gauche", value: "left" }, { label: "Droite", value: "right" }, { label: "Haut", value: "top" }, { label: "Bas", value: "bottom" }, { label: "Centre", value: "center" }]
                value: page.lay.master_orient
                onPicked: (v) => page.set("master_orient", v)
            }
        }
        SettingsRow {
            name: "Taille de la principale"
            icon: "layers"
            last: true
            ReglagesSlider {
                from: 0.3; to: 0.8; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.lay.mfact === undefined ? 0.55 : page.lay.mfact
                onCommitted: (v) => page.set("mfact", v.toFixed(2))
            }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.tab === "disposition"
        title: "Terminal"
        folded: true

        SettingsRow {
            name: "Terminal avalé"
            info: "Quand kitty lance mpv, imv ou zathura, le terminal se cache derrière et revient à la fermeture"
            icon: "terminal"
            last: true
            LinkToggle { on: !!page.lay.swallow; onToggled: page.set("swallow", !page.lay.swallow) }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "comportement"
        adv: true
        title: "Curseur de la souris"

        SettingsRow {
            name: "Masquer en tapant"
            icon: "eye"
            LinkToggle { on: !!page.lay.cursor_hide_typing; onToggled: page.set("cursor_hide_typing", !page.lay.cursor_hide_typing) }
        }
        SettingsRow {
            name: "Masquer après inactivité"
            icon: "moon"
            ReglagesSlider {
                from: 0; to: 30; step: 1
                format: function (v) { return v < 0.5 ? "Jamais" : Math.round(v) + " s"; }
                value: page.lay.cursor_timeout === undefined ? 0 : page.lay.cursor_timeout
                onCommitted: (v) => page.set("cursor_timeout", Math.round(v))
            }
        }
        SettingsRow {
            name: "Ne pas téléporter le curseur"
            icon: "app-window"
            last: true
            LinkToggle { on: !!page.lay.cursor_no_warps; onToggled: page.set("cursor_no_warps", !page.lay.cursor_no_warps) }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.tab === "comportement"
        title: "Groupes de fenêtres (onglets)"
        folded: true
        note: "Un groupe réunit plusieurs fenêtres en onglets dans le même cadre (action togglegroup)."

        SettingsRow {
            name: "Grouper automatiquement"
            icon: "layers"
            LinkToggle { on: !!page.lay.group_auto; onToggled: page.set("group_auto", !page.lay.group_auto) }
        }
        SettingsRow {
            name: "Insérer après l'onglet actif"
            icon: "plus"
            LinkToggle { on: !!page.lay.group_after_current; onToggled: page.set("group_after_current", !page.lay.group_after_current) }
        }
        SettingsRow {
            name: "Fusionner en glissant"
            icon: "windows"
            LinkToggle { on: !!page.lay.group_merge; onToggled: page.set("group_merge", !page.lay.group_merge) }
        }
        SettingsRow {
            name: "Barre d'onglets"
            icon: "app-window"
            last: !page.lay.groupbar
            LinkToggle { on: !!page.lay.groupbar; onToggled: page.set("groupbar", !page.lay.groupbar) }
        }
        SettingsRow {
            visible: !!page.lay.groupbar
            name: "Hauteur de la barre"
            icon: "expand"
            ReglagesSlider {
                from: 8; to: 40; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.lay.groupbar_height === undefined ? 8 : page.lay.groupbar_height
                onCommitted: (v) => page.set("groupbar_height", Math.round(v))
            }
        }
        SettingsRow {
            visible: !!page.lay.groupbar
            name: "Taille du texte"
            icon: "note"
            ReglagesSlider {
                from: 6; to: 24; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.lay.groupbar_font === undefined ? 6 : page.lay.groupbar_font
                onCommitted: (v) => page.set("groupbar_font", Math.round(v))
            }
        }
        SettingsRow {
            visible: !!page.lay.groupbar
            name: "Onglets dégradés"
            icon: "palette"
            last: true
            LinkToggle { on: !!page.lay.groupbar_gradients; onToggled: page.set("groupbar_gradients", !page.lay.groupbar_gradients) }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "bureaux"
        adv: true
        title: "Appli → bureau"
        note: "À l'ouverture, l'appli part sur son bureau. « En arrière-plan » : tu restes où tu es ; sinon tu la suis."

        SettingsRow {
            visible: page.rules.length === 0
            name: "Aucune règle"
            icon: "app-window"
        }
        Repeater {
            model: page.rules
            delegate: SettingsRow {
                id: rrow
                required property var modelData
                required property int index
                name: page.ruleName(rrow.modelData)
                status: "Bureau " + rrow.modelData.workspace + (rrow.modelData.silent ? " · en arrière-plan" : " · tu la suis")
                icon: rrow.modelData.match === "title" ? "note" : "app-window"
                Row {
                    spacing: 8
                    WsPick {
                        anchors.verticalCenter: parent.verticalCenter
                        value: parseInt(rrow.modelData.workspace)
                        onPicked: (n) => {
                            var l = page.rules.slice();
                            l[rrow.index] = Object.assign({}, l[rrow.index], { workspace: String(n) });
                            page.saveRules(l);
                        }
                    }
                    ReglagesBouton {
                        anchors.verticalCenter: parent.verticalCenter
                        label: rrow.modelData.silent ? "Suivre" : "Rester"
                        onClicked: {
                            var l = page.rules.slice();
                            l[rrow.index] = Object.assign({}, l[rrow.index], { silent: !rrow.modelData.silent });
                            page.saveRules(l);
                        }
                    }
                    ReglagesBouton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "trash"
                        label: ""
                        onClicked: { var l = page.rules.slice(); l.splice(rrow.index, 1); page.saveRules(l); }
                    }
                }
            }
        }
        SettingsRow {
            name: "Ajouter une appli ouverte"
            status: adder.open ? "Choisis l'appli, puis son bureau" : "Prend une fenêtre déjà ouverte comme modèle"
            icon: "plus"
            last: !adder.open
            ReglagesBouton {
                label: adder.open ? "Annuler" : "Ajouter"
                primary: !adder.open
                onClicked: { adder.open = !adder.open; adder.picked = ""; if (adder.open) clients.running = true; }
            }
        }
        Item {
            id: adder
            property bool open: false
            property string picked: ""
            property var list: []
            visible: adder.open
            width: parent.width
            height: adder.open ? addCol.implicitHeight + 16 : 0

            Process {
                id: clients
                command: ["hyprctl", "clients", "-j"]
                stdout: StdioCollector {
                    onStreamFinished: {
                        try {
                            var seen = {}, out = [];
                            JSON.parse(this.text).forEach(function (c) {
                                if (!c.class || seen[c.class] || c.workspace.id < 0) return;
                                seen[c.class] = true;
                                out.push({ cls: c.class, title: c.title });
                            });
                            adder.list = out.sort(function (a, b) { return a.cls.localeCompare(b.cls); });
                        } catch (e) {}
                    }
                }
            }

            Column {
                id: addCol
                x: 16
                y: 4
                width: parent.width - 32
                spacing: 4

                Repeater {
                    model: adder.list
                    delegate: Rectangle {
                        id: crow
                        required property var modelData
                        readonly property bool on: adder.picked === crow.modelData.cls
                        width: addCol.width
                        height: 34
                        radius: 8
                        color: crow.on ? Qt.alpha(Theme.vermLit, 0.14) : (carea.containsMouse ? Theme.frameBg : "transparent")
                        border.width: crow.on ? 1 : 0
                        border.color: Qt.alpha(Theme.vermLit, 0.5)
                        Column {
                            anchors.left: parent.left
                            anchors.leftMargin: 12
                            anchors.right: parent.right
                            anchors.rightMargin: 12
                            anchors.verticalCenter: parent.verticalCenter
                            Text { text: crow.modelData.cls; color: Theme.cream; font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.Medium }
                            Text { width: parent.width; elide: Text.ElideRight; text: crow.modelData.title; color: Theme.faint; font.family: Theme.fontUi; font.pixelSize: 10 }
                        }
                        MouseArea { id: carea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: adder.picked = crow.modelData.cls }
                    }
                }
                Row {
                    visible: adder.picked !== ""
                    spacing: 10
                    topPadding: 6
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Bureau"; color: Theme.subtle; font.family: Theme.fontUi; font.pixelSize: 12 }
                    WsPick {
                        id: newWs
                        anchors.verticalCenter: parent.verticalCenter
                        value: 1
                        onPicked: (n) => newWs.value = n
                    }
                    ReglagesBouton {
                        anchors.verticalCenter: parent.verticalCenter
                        label: "Créer la règle"
                        primary: true
                        onClicked: {
                            var esc = adder.picked.replace(/[.*+?^${}()|[\]\\]/g, "\\$&");
                            page.saveRules(page.rules.concat([{ match: "class", pattern: "^(" + esc + ")$", workspace: String(newWs.value), silent: true }]));
                            adder.open = false;
                            adder.picked = "";
                        }
                    }
                }
            }
        }
    }

    /** Numéro de bureau 1-10 : − / + autour du chiffre. */
    component WsPick: Row {
        id: wp
        property int value: 1
        signal picked(int n)
        spacing: 4
        Repeater {
            model: [-1, 0, 1]
            delegate: Rectangle {
                id: wb
                required property int modelData
                width: wb.modelData === 0 ? 30 : 24
                height: 24
                radius: 8
                color: wb.modelData !== 0 && wbArea.containsMouse ? Theme.frameBg : (wb.modelData === 0 ? Qt.alpha(Theme.vermLit, 0.14) : "transparent")
                border.width: 1
                border.color: wb.modelData === 0 ? Qt.alpha(Theme.vermLit, 0.5) : "transparent"
                Text {
                    anchors.centerIn: parent
                    text: wb.modelData === 0 ? wp.value : (wb.modelData < 0 ? "−" : "+")
                    color: wb.modelData === 0 ? Theme.vermLit : Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: wbArea
                    anchors.fill: parent
                    enabled: wb.modelData !== 0
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: wp.picked(Math.max(1, Math.min(10, wp.value + wb.modelData)))
                }
            }
        }
    }
}
