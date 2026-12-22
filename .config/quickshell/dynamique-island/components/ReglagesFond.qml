pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Fond d'écran » de la fenêtre Réglages : aperçu du fond actuel,
 * sélecteur, transition et dossier des fonds.
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string island: Quickshell.env("HOME") + "/.config/quickshell/dynamique-island"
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
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: sw.modelData.l; color: Theme.subtle; font.family: Theme.fontUi; font.pixelSize: 11 }
                    }
                }
            }
        }
    }

    ReglagesGroupe {
        title: "Sélecteur (Super + W)"

        SettingsRow {
            info: "Le sélecteur de fonds (Super+W) s'ouvre sur les derniers ajoutés au lieu du fond actuel."
            name: "Ouvrir sur les plus récents"
            icon: "wallpaper"
            last: true
            LinkToggle { on: Flags.wallpaperOpenNewest; onToggled: Flags.wallpaperOpenNewest = !Flags.wallpaperOpenNewest }
        }
    }

    ReglagesGroupe {
        title: "Transition"

        SettingsRow {
            info: "Animation quand le fond d'écran change."
            flag: "wallTransition"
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
            info: "Durée de cette animation."
            flag: "wallSpeed"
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
        title: "Effets du bureau"

        SettingsRow {
            info: "Arrondit les quatre coins de l'écran."
            flag: "screenCorners"
            name: "Coins d'écran arrondis"
            icon: "monitor"
            LinkToggle { on: Flags.screenCorners; onToggled: Flags.screenCorners = !Flags.screenCorners }
        }
        SettingsRow {
            info: "Le fond se décale un peu quand tu changes de bureau, pour donner de la profondeur."
            flag: "wallParallax"
            name: "Fond qui glisse entre les bureaux"
            icon: "wallpaper"
            LinkToggle { on: Flags.wallParallax; onToggled: Flags.wallParallax = !Flags.wallParallax }
        }
        SettingsRow {
            info: "Pendant la musique, l'accent prend la couleur de la pochette (quand Spotify est à l'écran)."
            flag: "albumAccent"
            name: "Couleur de la pochette pendant la musique"
            icon: "sparkles"
            last: true
            LinkToggle { on: Flags.albumAccent; onToggled: Flags.albumAccent = !Flags.albumAccent }
        }
    }

    ReglagesGroupe {
        adv: true
        title: "Affichage"

        SettingsRow {
            info: "Choisis le dossier où l'île cherche les fonds d'écran."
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
