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
            info: "Le centre de contrôle de Complet reprend la carte de Bubble au lieu de sa grille de 4 colonnes."
            flag: "ccSimpleContent"
            name: "Même carte que Bubble"
            icon: "wifi"
            LinkToggle { on: Flags.ccSimpleContent; onToggled: Flags.ccSimpleContent = !Flags.ccSimpleContent }
        }
        SettingsRow {
            info: "Ajoute le bloc Calendrier au centre de contrôle."
            flag: "ccCalendar"
            name: "Calendrier"
            icon: "calendar"
            LinkToggle { on: Flags.ccCalendar; onToggled: Flags.ccCalendar = !Flags.ccCalendar }
        }
        SettingsRow {
            info: "Ajoute le bloc d'état du homelab au centre de contrôle."
            name: "Homelab"
            icon: "server"
            LinkToggle { on: page.blockOn("home"); onToggled: page.setBlock("home", !page.blockOn("home")) }
        }
        SettingsRow {
            info: "Ajoute le bloc Système (processeur, mémoire) au centre de contrôle."
            name: "Système"
            icon: "gauge"
            LinkToggle { on: page.blockOn("sys"); onToggled: page.setBlock("sys", !page.blockOn("sys")) }
        }
        SettingsRow {
            info: "Ajoute le bloc des derniers éléments copiés."
            name: "Presse-papiers"
            icon: "clipboard"
            LinkToggle { on: page.blockOn("clip"); onToggled: page.setBlock("clip", !page.blockOn("clip")) }
        }
        SettingsRow {
            info: "Ajoute le bloc des téléchargements et envois en cours."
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
            info: "Où s'affichent les notifications : dans la carte, ou dans un panneau à gauche ou à droite."
            flag: "ccSide"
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
            info: "Curseurs de volume et de luminosité en forme de pilule (sans effet dans la grille de Complet)."
            flag: "ccPillSliders"
            name: "Curseurs en pilule"
            icon: "sun"
            last: true
            LinkToggle { on: Flags.ccPillSliders; onToggled: Flags.ccPillSliders = !Flags.ccPillSliders }
        }
    }
}
