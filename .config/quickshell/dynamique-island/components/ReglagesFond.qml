pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Fond d'écran » de la fenêtre Réglages : choix et tirage aléatoire,
 * rotation automatique (Walls.qml, intervalle Flags.wallpaperRotateMin),
 * dossier, ajustement (wallpaper.sh fit) et portée du tirage.
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string island: Quickshell.env("HOME") + "/.config/quickshell/dynamique-island"
    function mins(m) { return m >= 60 ? (m / 60) + " h" : m + " min"; }
    function shortPath(p) { return (p || "").replace(Quickshell.env("HOME"), "~"); }

    // Fond actuel (écrit par wallpaper.sh) ; la liste des fonds est chargée
    // à l'ouverture de la page (l'île ne la charge qu'avec le sélecteur).
    readonly property string current: (curFile.text() || "").trim()
    FileView {
        id: curFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island-wallpaper"
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
    }
    Component.onCompleted: Walls.refresh()

    // ── Fond actuel : aperçu, nom, palette générée (matugen) et deux boutons
    readonly property bool isImage: /\.(png|jpe?g|webp|bmp|avif)$/i.test(page.current)
    readonly property string previewSrc: page.current.length === 0 ? ""
        : "file://" + (page.isImage ? page.current : Quickshell.env("HOME") + "/.cache/hyprlock/dynamic-wallpaper.png")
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
            spacing: 14
            Rectangle {
                id: prev
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.width, 560)
                height: Math.round(width * 9 / 16)
                radius: Ui.shape(16)
                color: Qt.alpha(Theme.cream, 0.08)
                clip: true
                Image {
                    id: prevImg
                    anchors.fill: parent
                    source: page.previewSrc
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                    sourceSize.width: 1120
                    opacity: status === Image.Ready ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.ms(240) } }
                }
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 32; height: 32
                    visible: prevImg.status !== Image.Ready
                    name: "wallpaper"; color: Theme.iconDim; stroke: 1.6
                }
            }
            Item {
                width: parent.width; height: nameCol.implicitHeight
                Column {
                    id: nameCol
                    anchors.left: parent.left
                    anchors.right: btns.left
                    anchors.rightMargin: 12
                    spacing: 2
                    Text { width: parent.width; text: page.current.length ? "Fond d'écran actuel" : "Aucun fond"; elide: Text.ElideMiddle; color: Theme.bright; font.family: Theme.fontUi; font.pixelSize: 15; font.weight: Font.Bold }
                    Text { width: parent.width; text: page.shortPath(page.current.substring(0, page.current.lastIndexOf("/"))); elide: Text.ElideMiddle; color: Theme.subtle; font.family: Theme.fontUi; font.pixelSize: 11 }
                }
                Row {
                    id: btns
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 8
                    ReglagesBouton { label: "Au hasard"; icon: "refresh"; onClicked: Quickshell.execDetached(["bash", Walls.setScript]) }
                    ReglagesBouton {
                        label: "Choisir"; primary: true
                        onClicked: Quickshell.execDetached(["qs", "-p", page.island, "ipc", "call", "dynamique-island", "wallpaper", ""])
                    }
                }
            }
            // Palette générée à partir du fond (les couleurs de toute l'interface)
            Row {
                spacing: 10
                Repeater {
                    model: [
                        { c: Dyn.primary, l: "Accent" }, { c: Dyn.primaryContainer, l: "Actif" }, { c: Dyn.surfaceContainerHigh, l: "Surface" },
                        { c: Dyn.surface, l: "Fond" }, { c: Dyn.cream, l: "Texte" }, { c: Dyn.outline, l: "Contour" }
                    ]
                    delegate: Column {
                        id: sw
                        required property var modelData
                        spacing: 4
                        Rectangle {
                            width: 44; height: 44; radius: 22
                            color: sw.modelData.c
                            border.width: 1; border.color: Qt.alpha(Theme.cream, 0.18)
                            Behavior on color { ColorAnimation { duration: Motion.ms(300) } }
                        }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: sw.modelData.l; color: Theme.subtle; font.family: Theme.fontUi; font.pixelSize: 10 }
                    }
                }
            }
        }
    }

    ReglagesGroupe {
        title: "Sélecteur (Super + W)"

        SettingsRow {
            name: "Ouvrir sur les plus récents"
            icon: "wallpaper"
            last: true
            LinkToggle { on: Flags.wallpaperOpenNewest; onToggled: Flags.wallpaperOpenNewest = !Flags.wallpaperOpenNewest }
        }
    }

    ReglagesGroupe {
        title: "Changement automatique"

        SettingsRow {
            name: "Changer tout seul"
            status: Flags.wallpaperAutoRotate ? "Toutes les " + page.mins(Flags.wallpaperRotateMin) : "Désactivé"
            icon: "refresh"
            last: !Flags.wallpaperAutoRotate
            LinkToggle {
                on: Flags.wallpaperAutoRotate
                onToggled: Flags.wallpaperAutoRotate = !Flags.wallpaperAutoRotate
            }
        }
        SettingsRow {
            visible: Flags.wallpaperAutoRotate
            name: "Intervalle"
            icon: "stopwatch"
            ReglagesSelect{
                options: [{ label: "15 min", value: 15 }, { label: "30 min", value: 30 }, { label: "1 h", value: 60 }, { label: "2 h", value: 120 }, { label: "4 h", value: 240 }]
                value: Flags.wallpaperRotateMin
                onPicked: (v) => Flags.wallpaperRotateMin = v
            }
        }
        SettingsRow {
            name: "Fonds clairs au tirage"
            info: "Exclut les fonds clairs du tirage au hasard (Super+B et changement automatique). « En journée » : entre 10 h et 20 h seulement."
            icon: "moon"
            last: true
            SettingsSeg {
                plain: true
                options: [{ label: "Jamais", value: "jamais" }, { label: "En journée", value: "jour" }, { label: "Toujours", value: "toujours" }]
                value: Flags.wallpaperDarkMode
                onPicked: (v) => Flags.wallpaperDarkMode = v
            }
        }
    }

    ReglagesGroupe {
        title: "Transition"

        SettingsRow {
            name: "Effet"
            icon: "sparkles"
            ReglagesSelect {
                options: [{ label: "Au hasard (les 5)", value: "random" }, { label: "Iris", value: "iris" }, { label: "Persiennes", value: "persiennes" },
                          { label: "Mosaïque", value: "mosaique" }, { label: "Diagonale", value: "diagonale" }, { label: "Zoom", value: "zoom" },
                          { label: "Aucune", value: "none" }]
                value: ["random", "iris", "persiennes", "mosaique", "diagonale", "zoom", "none"].indexOf(Flags.wallTransition) >= 0 ? Flags.wallTransition : "random"
                onPicked: (v) => Flags.wallTransition = v
            }
        }
        SettingsRow {
            name: "Vitesse de la transition"
            icon: "gauge"
            last: true
            SettingsSeg {
plain: true
                options: [{ label: "Rapide", value: "rapide" }, { label: "Normale", value: "normal" }, { label: "Lente", value: "lent" }]
                value: Flags.wallSpeed
                onPicked: (v) => Flags.wallSpeed = v
            }
        }
    }

    ReglagesGroupe {
        adv: true
        title: "Affichage"

        SettingsRow {
            name: "Ajustement"
            icon: "expand"
            SettingsSeg {
plain: true
                options: [{ label: "Remplir", value: "crop" }, { label: "Adapter", value: "fit" }, { label: "Étirer", value: "stretch" }]
                value: Flags.wallpaperFit
                onPicked: (v) => { Flags.wallpaperFit = v; Walls.applyFit(v); }
            }
        }
        SettingsRow {
            name: "Écrans du tirage au hasard"
            icon: "monitor"
            SettingsSeg {
plain: true
                options: [{ label: "Tous les écrans", value: "all" }, { label: "Écran sous la souris", value: "cursor" }]
                value: Flags.randomScope
                onPicked: (v) => Flags.randomScope = v
            }
        }
        SettingsRow {
            name: "Changer de dossier"
            icon: "folder"
            last: true
            ReglagesBouton {
                label: "Choisir"
                onClicked: if (!dirPicker.running) dirPicker.running = true
            }
        }
    }

    Process {
        id: dirPicker
        command: ["zenity", "--file-selection", "--directory", "--title=Dossier des fonds d'écran", "--filename=" + Walls.wpDir + "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                var d = this.text.trim();
                if (d.length > 0) {
                    Flags.wallpaperDir = d;
                    Walls.refresh();
                }
            }
        }
    }
}
