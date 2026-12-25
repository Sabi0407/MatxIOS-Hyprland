pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Page « Aide » de la fenêtre Réglages : les raccourcis clavier les plus utiles, classés du plus utile au moins utile
 * (Essentiel, Fréquent, Avancé), comme le panneau « ? » de mpv. Liste tenue ici (SECTIONS) : si hypr/configs/keybindings.lua
 * change, change-la aussi. La liste complète est dans Applications › Raccourcis (ou Super+Maj+R).
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    // Chaque ligne : [touches, libellé, icône]
    readonly property var sections: [
        { title: "Essentiel", rows: [
            ["Super + Tab", "Lanceur d'applications", "search"],
            ["Super + N", "Notifications", "bell"],
            ["Super + Entrée", "Terminal", "terminal"],
            ["Super + E", "Fichiers", "folder"],
            ["Super + F", "Plein écran", "monitor"],
            ["Super + X", "Fermer la fenêtre", "close"],
            ["Super + D", "Afficher le bureau", "windows"],
            ["Super + L", "Verrouiller", "lock"],
            ["Super + Alt + S", "Réglages", "cog"]
        ] },
        { title: "Fréquent", rows: [
            ["Super + C", "Presse-papiers", "clipboard"],
            ["Super + W", "Fond d'écran", "image"],
            ["Super + Q", "qBittorrent", "download"],
            ["Super + Alt + & / é / \"", "Spotify · Signal · Telegram", "app-window"],
            ["Super + Alt + '", "Anchor Notes", "app-window"],
            ["Super + M  ·  Super + Maj + T", "Sortir un scratchpad · rouvrir la dernière fenêtre fermée", "windows"],
            ["Super + I  ·  Super + Maj + I", "Espace spécial · y envoyer", "layers"],
            ["Super + Maj + R", "Tous les raccourcis", "info"]
        ] },
        { title: "Avancé", rows: [
            ["Super + G", "Grouper les fenêtres en onglets", "layers"],
            ["Super + J  ·  Super + Y", "Sens du découpage · disposition", "windows"],
            ["Super + Alt + A / W", "Archives · renommer une série", "wrench"],
            ["Super + Alt + G", "Dépôts Git", "wrench"],
            ["Super + Alt + P", "Panneau Homepage (homelab)", "server"],
            ["Super + Ctrl + R", "Recharger la configuration", "refresh"],
            ["Super + Ctrl + Maj + R", "Relancer l'île", "refresh"],
            ["Super + Échap (plusieurs appuis)", "Menu d'alimentation", "shutdown"]
        ] }
    ]

    Repeater {
        model: page.sections
        delegate: ReglagesGroupe {
            id: grp
            required property var modelData
            title: grp.modelData.title
            Repeater {
                model: grp.modelData.rows
                delegate: SettingsRow {
                    id: line
                    required property var modelData
                    required property int index
                    name: line.modelData[1]
                    icon: line.modelData[2]
                    last: line.index === grp.modelData.rows.length - 1
                    Rectangle {
                        height: 26
                        width: keys.implicitWidth + 20
                        radius: height / 2
                        color: Ui.tonal
                        border.width: Ui.liquid ? 1 : 0
                        border.color: Ui.cardRim
                        Text {
                            id: keys
                            anchors.centerIn: parent
                            text: line.modelData[0]
                            color: Theme.cream
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }
    }
}
