pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../Singletons"

/**
 * Sélecteur de photo de profil, dans la fenêtre Réglages (à la place d'un sélecteur de fichiers extérieur) : un voile, une
 * carte avec les dossiers d'images (Images et ses sous-dossiers, Téléchargements) en pastilles et une grille de miniatures
 * récentes. Un clic sur une image émet `picked(chemin)` ; « Parcourir… » émet `browse()` (sélecteur de fichiers système, pour
 * une image hors de ces dossiers). Échap, clic à côté ou la croix ferment. La photo choisie sert à la carte de profil et à
 * l'écran de verrouillage (voir ReglagesPanel.useAvatar).
 */
Item {
    id: root

    property bool open: false
    property bool busy: false
    signal picked(string path)
    signal browse()
    signal closed()

    readonly property string home: Quickshell.env("HOME")
    property var folders: []
    property string folder: ""
    property var files: []

    visible: opacity > 0.01
    opacity: root.open ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
    focus: root.open
    Keys.onEscapePressed: root.closed()
    onOpenChanged: if (root.open) { root.forceActiveFocus(); dirs.running = true; }

    // Dossiers proposés : Images, ses sous-dossiers directs, Téléchargements.
    Process {
        id: dirs
        command: ["sh", "-c", "d=\"$(xdg-user-dir DOWNLOAD 2>/dev/null)\"; [ -d \"$d\" ] || d=\"$HOME/Téléchargements\"; "
                  + "echo \"$HOME/Images\"; find \"$HOME/Images\" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort; [ -d \"$d\" ] && echo \"$d\"; true"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.folders = this.text.split("\n").filter(function (l) { return l.length > 0; });
                if (root.folders.indexOf(root.folder) < 0) root.folder = root.folders.length ? root.folders[0] : "";
            }
        }
    }
    Process {
        id: lister
        stdout: StdioCollector {
            onStreamFinished: root.files = this.text.split("\n").filter(function (l) { return l.length > 0; })
        }
    }
    // La commande est posée à la main juste avant de lancer : un binding sur `folder` pourrait arriver après le lancement.
    onFolderChanged: {
        if (root.folder.length === 0) return;
        root.files = [];
        lister.running = false;
        lister.command = ["sh", "-c", "find \"$1\" -maxdepth 1 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' -o -iname '*.avif' -o -iname '*.bmp' \\) "
                          + "-printf '%T@\\t%p\\n' 2>/dev/null | sort -rn | head -150 | cut -f2-", "_", root.folder];
        lister.running = true;
    }

    function label(p) { return p === root.home + "/Images" ? "Images" : p.split("/").pop(); }

    // Voile : un clic à côté de la carte ferme
    Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.55)
        MouseArea { anchors.fill: parent; onClicked: root.closed() }
    }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 700)
        height: Math.min(parent.height - 48, 540)
        radius: Ui.shape(26)
        color: Ui.material ? Ui.card : Qt.alpha(Theme.cardTop, 0.96)
        border.width: Ui.material ? 0 : 1
        border.color: Ui.cardRim
        scale: root.open ? 1 : 0.95
        Behavior on scale { NumberAnimation { duration: Motion.ms(320); easing.type: Easing.BezierSpline; easing.bezierCurve: [0.05, 0.7, 0.1, 1, 1, 1] } }
        MouseArea { anchors.fill: parent }   // les clics dans la carte ne ferment pas

        // En-tête
        Item {
            id: head
            x: 22; y: 18
            width: parent.width - 44; height: 34
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Choisir une photo"
                color: Theme.bright; font.family: Theme.fontUi; font.pixelSize: 18; font.weight: Font.Bold
            }
            Rectangle {
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                width: 32; height: 32; radius: 16
                color: closeArea.containsMouse ? Theme.frameBg : "transparent"
                Behavior on color { ColorAnimation { duration: Motion.ms(120) } }
                GlyphIcon { anchors.centerIn: parent; width: 14; height: 14; name: "close"; color: Theme.subtle; stroke: 2 }
                MouseArea { id: closeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.closed() }
            }
        }

        // Dossiers
        Flickable {
            id: chips
            x: 22; y: head.y + head.height + 10
            width: parent.width - 44; height: 34
            contentWidth: chipRow.implicitWidth
            clip: true
            flickableDirection: Flickable.HorizontalFlick
            boundsBehavior: Flickable.StopAtBounds
            Row {
                id: chipRow
                spacing: 8
                Repeater {
                    model: root.folders
                    delegate: Rectangle {
                        id: chip
                        required property string modelData
                        readonly property bool active: root.folder === chip.modelData
                        height: 32
                        width: chipText.implicitWidth + 28
                        radius: 16
                        color: chip.active ? Ui.activeFill : (chipArea.containsMouse ? Theme.frameBg : Qt.alpha(Theme.cream, 0.08))
                        Behavior on color { ColorAnimation { duration: Motion.ms(150) } }
                        Text {
                            id: chipText
                            anchors.centerIn: parent
                            text: root.label(chip.modelData)
                            color: chip.active ? Ui.activeText : Theme.cream
                            font.family: Theme.fontUi; font.pixelSize: 12; font.weight: Font.DemiBold
                        }
                        MouseArea { id: chipArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.folder = chip.modelData }
                    }
                }
            }
        }

        // Miniatures
        GridView {
            id: grid
            x: 22; y: chips.y + chips.height + 12
            width: parent.width - 44
            height: parent.height - y - 70
            clip: true
            cellWidth: Math.floor(width / Math.max(3, Math.floor(width / 128)))
            cellHeight: cellWidth
            boundsBehavior: Flickable.StopAtBounds
            model: root.files
            delegate: Item {
                id: cell
                required property string modelData
                width: grid.cellWidth; height: grid.cellHeight
                Rectangle {
                    anchors.fill: parent; anchors.margins: 5
                    radius: Ui.shape(16)
                    color: Qt.alpha(Theme.cream, 0.08)
                    scale: cellArea.containsMouse ? 1.04 : 1
                    Behavior on scale { NumberAnimation { duration: Motion.ms(160); easing.type: Easing.OutCubic } }
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: "transparent"
                        Image {
                            anchors.fill: parent
                            source: "file://" + cell.modelData
                            sourceSize.width: 256; sourceSize.height: 256
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            opacity: status === Image.Ready ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: Motion.ms(200) } }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent; radius: parent.radius
                        color: "transparent"
                        border.width: cellArea.containsMouse ? 2 : 0
                        border.color: Ui.accent
                    }
                }
                MouseArea {
                    id: cellArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !root.busy
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(cell.modelData)
                }
            }
            Text {
                anchors.centerIn: parent
                visible: root.files.length === 0 && !lister.running
                text: "Aucune image dans ce dossier"
                color: Theme.subtle; font.family: Theme.fontUi; font.pixelSize: 13
            }
        }

        // Pied
        Item {
            x: 22; y: parent.height - 56
            width: parent.width - 44; height: 36
            Text {
                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                width: parent.width - browseBtn.width - 12
                text: root.busy ? "Application de la photo…" : "Sert à la carte de profil et à l'écran de verrouillage."
                elide: Text.ElideRight
                color: Theme.subtle; font.family: Theme.fontUi; font.pixelSize: 11
            }
            ReglagesBouton {
                id: browseBtn
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                label: "Parcourir…"; icon: "folder"
                enabled: !root.busy
                onClicked: root.browse()
            }
        }
    }
}
