pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Fenêtre « Renommer » (Mod+Alt+W, clic droit Thunar → Renommer la série) : même
 * famille que Archiver.
 *   en-tête : titre, résumé (éléments, dossiers), Ajouter un dossier / Vider ;
 *   liste   : avant → après, fichiers d'abord, puis les dossiers ;
 *   pied    : message, Annuler (remet les anciens noms) et Renommer.
 * Glisser-déposer d'un dossier depuis Thunar sur toute la fenêtre.
 *   South.Park.S13E09.MULTi.VFi.1080p…-TARDiS.mkv  →  South Park S13E09.mkv
 *   South.Park.S13.MULTi…-TARDiS/                  →  Season 13/
 * Moteur : SeriesRename (serie-rename.py).
 *   Échap fermer · Ctrl+O dossier · Ctrl+Suppr vider · Ctrl+Z annuler · Entrée renommer
 */
Rectangle {
    id: win

    // Échelle auto selon la taille de la fenêtre (redimensionnable)
    property real s: Math.max(0.8, Math.min(1.1, Math.min(width / 560, height / 560)))
    readonly property bool narrow: width < 620
    signal closeRequested()

    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }
    readonly property real pad: (Ui.material ? 24 : 18) * win.s

    readonly property int nFiles: SeriesRename.plan.filter(function (i) { return i.kind === "fichier"; }).length
    readonly property int nDirs: SeriesRename.plan.length - nFiles
    readonly property bool hasError: SeriesRename.error.length > 0
    readonly property bool done: SeriesRename.message.length > 0 && !hasError && SeriesRename.done.length > 0

    // ── Briques (mêmes boutons ronds à icône qu'Archiver)
    component Btn: Rectangle {
        id: b
        property string tip: ""
        property string keys: ""
        property string icon: ""
        property bool primary: false
        property bool danger: false
        property bool dim: false
        property string tipAt: "below"
        signal clicked()
        width: 32 * win.s
        height: 32 * win.s
        radius: height / 2
        opacity: b.dim ? 0.35 : 1
        color: b.primary ? Qt.alpha(Theme.vermLit, ba.containsMouse && !b.dim ? 0.32 : 0.2)
                         : (ba.containsMouse && !b.dim ? Theme.frameBg : "transparent")
        border.width: 1
        border.color: b.primary ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        GlyphIcon {
            anchors.centerIn: parent
            width: 14 * win.s
            height: 14 * win.s
            name: b.icon
            color: b.danger && ba.containsMouse ? Theme.stateBad : (b.primary || ba.containsMouse ? Theme.cream : Theme.iconDim)
            stroke: 1.8
        }
        MouseArea {
            id: ba
            anchors.fill: parent
            hoverEnabled: true
            enabled: !b.dim
            cursorShape: Qt.PointingHandCursor
            onClicked: b.clicked()
        }
        HoverHandler { id: bh }
        Tooltip {
            s: win.s
            title: b.tip
            desc: b.keys
            show: bh.hovered && b.tip.length > 0
            placement: b.tipAt
            align: "right"
        }
    }
    component Cell: Text {
        color: Theme.subtle
        font.family: Theme.fontUi
        font.pixelSize: 11 * win.s
        font.features: { "tnum": 1 }
        elide: Text.ElideRight
        verticalAlignment: Text.AlignVCenter
    }

    function addDir() { if (!SeriesRename.busy && !picker.running) picker.running = true; }

    focus: true
    Keys.onPressed: (e) => {
        var ctrl = e.modifiers & Qt.ControlModifier;
        if (e.key === Qt.Key_Escape) win.closeRequested();
        else if (ctrl && e.key === Qt.Key_O) win.addDir();
        else if (ctrl && e.key === Qt.Key_Delete) SeriesRename.clear();
        else if (ctrl && e.key === Qt.Key_Z) SeriesRename.undo();
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) SeriesRename.apply();
        else return;
        e.accepted = true;
    }

    Process {
        id: picker
        command: ["zenity", "--file-selection", "--directory", "--multiple", "--separator=\n", "--title=Dossier de la série"]
        stdout: StdioCollector {
            onStreamFinished: SeriesRename.add(this.text.split("\n").filter(function (l) { return l.length > 0; }))
        }
    }

    // ── En-tête
    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: (Ui.material ? 88 : 74) * win.s

        AppTitle {
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            s: win.s
            maxW: header.width - 2 * win.pad - 130 * win.s
            icon: "video"
            title: "Renommer"
            subtitle: SeriesRename.plan.length === 0 ? "Glisse le dossier d'une série pour la ranger"
                : SeriesRename.plan.length + " élément" + (SeriesRename.plan.length > 1 ? "s" : "") + " · "
                  + win.nFiles + " fichier" + (win.nFiles > 1 ? "s" : "") + " · "
                  + win.nDirs + " dossier" + (win.nDirs > 1 ? "s" : "")
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6 * win.s
            Btn { tip: "Ajouter un dossier"; keys: "Ctrl + O"; icon: "folder"; dim: SeriesRename.busy; onClicked: win.addDir() }
            Btn { tip: "Vider la liste"; keys: "Ctrl + Suppr"; icon: "trash"; danger: true; dim: SeriesRename.busy || SeriesRename.folders.length === 0; onClicked: SeriesRename.clear() }
        }
        Rectangle { visible: !Ui.flat; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }
    }

    // ── Liste : avant → après
    ListView {
        id: list
        anchors.top: header.bottom
        anchors.bottom: footer.top
        anchors.left: parent.left
        anchors.right: parent.right
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: SeriesRename.plan
        visible: SeriesRename.plan.length > 0
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool conflict: row.modelData.state !== "ok"
            readonly property string oldName: row.modelData.path.substring(row.modelData.path.lastIndexOf("/") + 1)
            width: list.width
            height: 46 * win.s
            color: rowArea.containsMouse ? Theme.frameBg : (index % 2 ? Theme.hairSoft : "transparent")
            MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
            GlyphIcon {
                id: rowIcon
                anchors.left: parent.left
                anchors.leftMargin: win.pad
                anchors.verticalCenter: parent.verticalCenter
                width: 15 * win.s
                height: 15 * win.s
                name: row.modelData.kind === "fichier" ? "video" : "folder"
                color: row.conflict ? Theme.stateBad : Theme.iconDim
                stroke: 1.7
            }
            Column {
                anchors.left: rowIcon.right
                anchors.leftMargin: 12 * win.s
                anchors.right: rowState.left
                anchors.rightMargin: 12 * win.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * win.s
                Cell { width: parent.width; text: row.modelData.new; color: row.conflict ? Theme.stateBad : Theme.cream; elide: Text.ElideMiddle }
                Cell {
                    width: parent.width
                    font.pixelSize: 9.5 * win.s
                    color: Ui.faintText
                    elide: Text.ElideMiddle
                    text: row.oldName
                }
            }
            Cell {
                id: rowState
                anchors.right: parent.right
                anchors.rightMargin: win.pad
                height: parent.height
                width: 84 * win.s
                horizontalAlignment: Text.AlignRight
                text: row.conflict ? "existe déjà" : (row.modelData.kind === "fichier" ? "épisode" : row.modelData.kind === "dossier" ? "saison" : "série")
                color: row.conflict ? Theme.stateBad : Ui.faintText
            }
            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: win.pad; anchors.rightMargin: win.pad; height: 1; color: Ui.flat ? "transparent" : Theme.hair }
        }
    }

    // ── État vide
    Rectangle {
        anchors.top: header.bottom
        anchors.bottom: footer.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: win.pad
        visible: SeriesRename.plan.length === 0
        radius: Ui.rCard
        color: drop.containsDrag ? Qt.alpha(Ui.colorOf("outils"), 0.12) : Ui.card
        border.width: 1
        border.color: Ui.flat ? (drop.containsDrag ? Qt.alpha(Ui.colorOf("outils"), 0.6) : "transparent") : (drop.containsDrag ? Qt.alpha(Ui.colorOf("outils"), 0.6) : Theme.border)
        Column {
            anchors.centerIn: parent
            spacing: 10 * win.s
            GlyphIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 34 * win.s
                height: 34 * win.s
                name: "video"
                color: drop.containsDrag ? Theme.vermLit : Theme.iconDim
                stroke: 1.5
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: drop.containsDrag ? "Lâche pour ajouter"
                    : SeriesRename.busy ? "Lecture du dossier…"
                    : SeriesRename.planned ? "Rien à renommer" : "Glisse le dossier de la série ici"
                color: Theme.cream
                font.family: Theme.fontUi
                font.pixelSize: 14 * win.s
                font.weight: Font.DemiBold
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: SeriesRename.planned ? "Aucun fichier « Nom.S01E01… » trouvé, ou tout est déjà bien nommé"
                    : "dossier depuis Thunar, ou avec le dossier  (Ctrl + O) · Échap pour fermer"
                color: Ui.faintText
                font.family: Theme.fontUi
                font.pixelSize: 10.5 * win.s
                width: Math.min(implicitWidth, win.width - 4 * win.pad)
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // ── Pied : message, Annuler, Renommer
    Rectangle {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 64 * win.s
        color: Theme.sheen
        Rectangle { visible: !Ui.flat; anchors.top: parent.top; width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }

        Text {
            id: msg
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.right: footerBtns.left
            anchors.rightMargin: 12 * win.s
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideMiddle
            text: win.hasError ? SeriesRename.error
                : win.done ? "✓ " + SeriesRename.message
                : SeriesRename.message.length ? SeriesRename.message
                : SeriesRename.busy ? "Lecture…"
                : SeriesRename.plan.length === 0 ? "Ajoute le dossier d'une série"
                : SeriesRename.todo + " à renommer" + (SeriesRename.todo < SeriesRename.plan.length ? " · " + (SeriesRename.plan.length - SeriesRename.todo) + " déjà pris" : "")
            color: win.hasError ? Theme.stateBad : win.done ? Theme.stateGood : Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 11 * win.s
        }
        Row {
            id: footerBtns
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6 * win.s
            Btn {
                tipAt: "above"
                tip: "Annuler (anciens noms)"
                keys: "Ctrl + Z"
                icon: "refresh"
                visible: SeriesRename.done.length > 0
                dim: SeriesRename.busy
                onClicked: SeriesRename.undo()
            }
            Btn {
                tipAt: "above"
                tip: "Renommer"
                keys: "Entrée"
                icon: "check"
                primary: true
                dim: SeriesRename.todo === 0 || SeriesRename.busy
                onClicked: SeriesRename.apply()
            }
        }
    }

    // ── Glisser-déposer sur toute la fenêtre
    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
        enabled: !SeriesRename.busy
        onDropped: (d) => { if (d.hasUrls) SeriesRename.add(d.urls); }
    }
    Rectangle {
        anchors.fill: parent
        visible: drop.containsDrag && SeriesRename.plan.length > 0
        color: Qt.alpha(Theme.vermLit, 0.06)
        border.width: 2
        border.color: Qt.alpha(Theme.vermLit, 0.6)
    }
}
