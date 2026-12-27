pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Onglets « Disposition » et « Bureaux » de Réglages › Fenêtres, via
 * hypr-layout-set.py : disposition des fenêtres (grille / dwindle / master), terminal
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

    ReglagesNote {
        bad: true
        visible: page.message.length > 0
        width: parent.width
        text: page.message
        wrapMode: Text.WordWrap
    }

    // ══ DISPOSITION ══════════════════════════════════════════════════════

    ReglagesGroupe {
        shown: page.tab === "disposition"
        title: "Disposition"

        SettingsRow {
            info: "Disposition de départ des bureaux. Super+Y la change pour un seul bureau, qui garde ensuite la sienne."
            name: "Rangement des fenêtres"
            icon: "layers"
            last: true
            ReglagesSelect {
                options: [{ label: "Cases égales", value: "lua:grille" }, { label: "Partage", value: "dwindle" }, { label: "Principale + pile", value: "master" }]
                value: page.lay.layout
                onPicked: (v) => page.set("layout", v)
            }
        }
    }

    ReglagesGroupe {
        shown: page.tab === "disposition" && page.lay.layout === "dwindle"
        title: "Mode partage"

        SettingsRow {
            info: "Côté où s'ouvre une nouvelle fenêtre quand l'écran se découpe."
            name: "Nouvelle fenêtre"
            icon: "app-window"
            ReglagesSelect {
                options: [{ label: "Côté souris", value: 0 }, { label: "Gauche / haut", value: 1 }, { label: "Droite / bas", value: 2 }]
                value: page.lay.force_split
                onPicked: (v) => page.set("force_split", v)
            }
        }
        SettingsRow {
            info: "La fenêtre se découpe du côté où se trouve le curseur."
            name: "Découpage selon la souris"
            icon: "expand"
            LinkToggle { on: !!page.lay.smart_split; onToggled: page.set("smart_split", !page.lay.smart_split) }
        }
        SettingsRow {
            info: "Un découpage garde son sens (horizontal ou vertical) même quand la fenêtre change de taille."
            name: "Garder le sens du découpage"
            icon: "layers"
            last: true
            LinkToggle { on: !!page.lay.preserve_split; onToggled: page.set("preserve_split", !page.lay.preserve_split) }
        }
    }

    // ══ COMPORTEMENT ═════════════════════════════════════════════════════

    ReglagesGroupe {
        shown: page.tab === "comportement"
        title: "Fenêtres"

        SettingsRow {
            name: "Une seule fenêtre : plein cadre"
            info: "Sans espace, ni bordure, ni arrondi quand elle est seule sur le bureau"
            icon: "expand"
            LinkToggle { on: !!page.lay.smart_gaps; onToggled: page.set("smart_gaps", !page.lay.smart_gaps) }
        }
        SettingsRow {
            info: "Une fenêtre flottante se colle aux autres et aux bords quand tu la déplaces près d'eux."
            name: "Aimanter les fenêtres flottantes"
            icon: "layers"
            LinkToggle { on: !!page.lay.snap; onToggled: page.set("snap", !page.lay.snap) }
        }
        SettingsRow {
            info: "Change la taille d'une fenêtre en tirant sur sa bordure à la souris."
            name: "Redimensionner en tirant sur le bord"
            icon: "scaling"
            last: true
            LinkToggle { on: !!page.lay.resize_on_border; onToggled: page.set("resize_on_border", !page.lay.resize_on_border) }
        }
    }

    ReglagesGroupe {
        shown: page.tab === "comportement"
        title: "Focus et plein écran"

        SettingsRow {
            info: "Une appli qui demande l'attention (lien ouvert, notification cliquée) passe au premier plan."
            name: "Donner le focus à l'appli qui le demande"
            icon: "eye"
            LinkToggle { on: !!page.lay.focus_on_activate; onToggled: page.set("focus_on_activate", !page.lay.focus_on_activate) }
        }
        SettingsRow {
            info: "Ce qui arrive à une fenêtre qui s'ouvre pendant qu'une autre est en plein écran."
            name: "Fenêtre qui s'ouvre pendant un plein écran"
            icon: "windows"
            last: page.lay.layout !== "dwindle"   // « Redimensionnement intelligent » n'existe qu'en partage
            ReglagesSelect {
                options: [{ label: "Reste derrière", value: 0 }, { label: "Prend la place", value: 1 }, { label: "Sort du plein écran", value: 2 }]
                value: page.lay.fullscreen_takeover
                onPicked: (v) => page.set("fullscreen_takeover", v)
            }
        }
        SettingsRow {
            visible: page.lay.layout === "dwindle"
            name: "Redimensionnement intelligent"
            info: "Tirer un bord agit sur la fenêtre voisine la plus proche (partage)"
            icon: "scaling"
            last: true
            LinkToggle { on: !!page.lay.smart_resizing; onToggled: page.set("smart_resizing", !page.lay.smart_resizing) }
        }
    }

    // ══ BUREAUX ══════════════════════════════════════════════════════════

    ReglagesGroupe {
        shown: page.tab === "bureaux"
        title: "Navigation"
        adv: true

        SettingsRow {
            name: "Revenir au bureau précédent"
            info: "Rappuyer sur Super + le numéro du bureau où tu es te ramène au bureau d'avant"
            icon: "layers"
            last: true
            LinkToggle { on: !!page.lay.back_and_forth; onToggled: page.set("back_and_forth", !page.lay.back_and_forth) }
        }
    }

    ReglagesGroupe {
        adv: true
        shown: page.tab === "disposition" && page.lay.layout === "master"
        title: "Mode principale + pile"

        SettingsRow {
            info: "Disposition « principale + pile » : la nouvelle fenêtre devient la principale ou rejoint la pile."
            name: "Nouvelle fenêtre"
            icon: "app-window"
            ReglagesSelect {
                options: [{ label: "Devient principale", value: "master" }, { label: "Va dans la pile", value: "slave" }]
                value: page.lay.master_new
                onPicked: (v) => page.set("master_new", v)
            }
        }
        SettingsRow {
            info: "Côté de l'écran où se place la fenêtre principale."
            name: "Place de la principale"
            icon: "expand"
            ReglagesSelect{
                options: [{ label: "Gauche", value: "left" }, { label: "Droite", value: "right" }, { label: "Haut", value: "top" }, { label: "Bas", value: "bottom" }, { label: "Centre", value: "center" }]
                value: page.lay.master_orient
                onPicked: (v) => page.set("master_orient", v)
            }
        }
        SettingsRow {
            info: "Part de l'écran occupée par la fenêtre principale."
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
        shown: page.tab === "bureaux"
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
            info: "Choisis une fenêtre ouverte : son appli s'ouvrira toujours sur le bureau indiqué."
            name: "Ajouter une appli ouverte"
            status: adder.open ? "Choisis l'appli, puis son bureau" : ""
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
                        radius: Ui.shape(8)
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
                            Text { width: parent.width; elide: Text.ElideRight; text: crow.modelData.title; color: Theme.faint; font.family: Theme.fontUi; font.pixelSize: 11 }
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
                radius: Ui.shape(8)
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
