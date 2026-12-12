import QtQuick
import "../Singletons"

/** Réglages › Centre de contrôle : les interrupteurs de la carte (lus par Pill.qml et Singletons/CcLayout.qml). */
Column {
    id: page

    property string tab: ""
    readonly property bool v2: Flags.dynamicV2

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    // ── Blocs optionnels de Dynamic V2 (appliqués tout de suite)
    function blockOn(id) { return Flags.ccBlocks.indexOf('"' + id + '"') >= 0; }
    function setBlock(id, on) {
        var l = [];
        try { l = JSON.parse(Flags.ccBlocks); } catch (e) { l = []; }
        l = l.filter(function (x) { return x !== id; });
        if (on) l.push(id);
        Flags.ccBlocks = JSON.stringify(l);
    }
    ReglagesGroupe {
        visible: page.v2
        title: "Blocs de Dynamic V2"
        note: "« Même carte que Bubble » : le centre de contrôle de Complet reprend la disposition de la carte Wi-Fi de Bubble. Désactivé, il garde la grille de Dynamic V2 avec les blocs ci-dessous."
        SettingsRow {
            name: "Même carte que Bubble"
            icon: "wifi"
            LinkToggle { on: Flags.ccSimpleContent; onToggled: Flags.ccSimpleContent = !Flags.ccSimpleContent }
        }
        SettingsRow {
            name: "Calendrier"
            icon: "calendar"
            LinkToggle { on: Flags.ccCalendar; onToggled: Flags.ccCalendar = !Flags.ccCalendar }
        }
        SettingsRow {
            name: "Homelab"
            icon: "server"
            LinkToggle { on: page.blockOn("home"); onToggled: page.setBlock("home", !page.blockOn("home")) }
        }
        SettingsRow {
            name: "Système"
            icon: "gauge"
            LinkToggle { on: page.blockOn("sys"); onToggled: page.setBlock("sys", !page.blockOn("sys")) }
        }
        SettingsRow {
            name: "Presse-papiers"
            icon: "clipboard"
            LinkToggle { on: page.blockOn("clip"); onToggled: page.setBlock("clip", !page.blockOn("clip")) }
        }
        SettingsRow {
            name: "Transferts"
            icon: "download"
            last: true
            LinkToggle { on: page.blockOn("xfer"); onToggled: page.setBlock("xfer", !page.blockOn("xfer")) }
        }
    }

    // ── Aspect (versions Bubble et Barre)
    ReglagesGroupe {
        visible: !page.v2
        title: "Aspect"
        SettingsRow {
            name: "Notifications"
            icon: "bell"
            SettingsSeg {
                plain: true
                options: [{ label: "Dans la carte", value: "" }, { label: "À gauche", value: "left" }, { label: "À droite", value: "right" }]
                value: Flags.ccSide
                onPicked: (v) => Flags.ccSide = v
            }
        }
        SettingsRow {
            name: "Curseurs en pilule"
            icon: "sun"
            LinkToggle { on: Flags.ccPillSliders; onToggled: Flags.ccPillSliders = !Flags.ccPillSliders }
        }
        SettingsRow {
            name: "Lecteur média large"
            icon: "music"
            last: true
            LinkToggle { on: Flags.ccMediaWide; onToggled: Flags.ccMediaWide = !Flags.ccMediaWide }
        }
    }
}
