pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Fenêtre « Archiver » (Mod+Alt+A, clic droit Thunar → Archiver…) : même
 * famille que Renommer une série (SeriesRenameWindow).
 *   en-tête : titre, résumé (éléments, fichiers, taille), Ajouter / Dossier / Vider ;
 *   liste   : fichiers et dossiers à archiver ;
 *   réglages: format (TAR · TAR.ZST · ZIP · 7Z), empreinte SHA-256,
 *             mot de passe (7Z), dossier de destination ;
 *   pied    : nom de l'archive, progression, Archiver / Annuler.
 * Glisser-déposer depuis Thunar sur toute la fenêtre.
 *   Échap fermer (pendant l'archivage : 2× Échap = annuler) · Ctrl+O fichiers ·
 *   Ctrl+Maj+O dossier · Ctrl+Suppr vider · Ctrl+D destination · Entrée archiver
 */
Rectangle {
    id: win

    // Échelle auto selon la taille de la fenêtre (redimensionnable)
    property real s: Math.max(0.8, Math.min(1.1, Math.min(width / 560, height / 560)))
    readonly property bool narrow: width < 620
    readonly property real lw: (narrow ? 66 : 92) * s
    signal closeRequested()

    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }
    readonly property real pad: (Ui.material ? 24 : 18) * s
    readonly property real r: 10 * s
    property bool showPw: false

    // ── Briques (mêmes boutons ronds à icône que Renommer une série)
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
    component Label: Text {
        color: Ui.faintText
        font.family: Theme.fontUi
        font.pixelSize: 10 * win.s
        font.weight: Font.DemiBold
        font.letterSpacing: 1.2 * win.s
        font.capitalization: Font.AllUppercase
    }

    /** Icône d'une ligne selon le type : dossier, vidéo, image, audio, archive, document. */
    function kindIcon(it) {
        if (it.dir) return "folder";
        var n = it.name || "";
        if (/\.(mp4|mkv|mov|avi|m4v|webm|wmv|ts|mpg|mpeg)$/i.test(n)) return "video";
        if (/\.(jpe?g|png|gif|webp|heic|heif|avif|bmp|tiff?|svg|raw|cr2|nef|arw|dng)$/i.test(n)) return "image";
        if (/\.(mp3|flac|ogg|opus|wav|m4a|aac|wma)$/i.test(n)) return "music";
        if (/\.(zip|tar|gz|tgz|bz2|xz|zst|7z|rar|iso)$/i.test(n)) return "archive";
        return "note";
    }
    function addFiles() { if (!Archiver.running && !picker.running) { picker.dirs = false; picker.running = true; } }
    function addDir() { if (!Archiver.running && !picker.running) { picker.dirs = true; picker.running = true; } }
    function chooseDest() { if (!Archiver.running && !destPicker.running) destPicker.running = true; }
    readonly property bool done: Archiver.lastOut.length > 0 && !Archiver.running && Archiver.items.length === 0

    property double escAt: 0
    focus: true
    Keys.onPressed: (e) => {
        var ctrl = e.modifiers & Qt.ControlModifier, shift = e.modifiers & Qt.ShiftModifier;
        if (e.key === Qt.Key_Escape) {
            if (Archiver.running) {
                if (Date.now() - win.escAt < 1500) Archiver.cancel();
                win.escAt = Date.now();
            } else if (nameField.activeFocus || pwField.activeFocus) win.forceActiveFocus();
            else win.closeRequested();
        } else if (ctrl && shift && e.key === Qt.Key_O) win.addDir();
        else if (ctrl && e.key === Qt.Key_O) win.addFiles();
        else if (ctrl && e.key === Qt.Key_D) win.chooseDest();
        else if (ctrl && e.key === Qt.Key_Delete) Archiver.clear();
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) Archiver.start();
        else return;
        e.accepted = true;
    }

    Process {
        id: picker
        property bool dirs: false
        command: dirs
            ? ["zenity", "--file-selection", "--directory", "--multiple", "--separator=\n", "--title=Dossiers à archiver"]
            : ["zenity", "--file-selection", "--multiple", "--separator=\n", "--title=Fichiers à archiver"]
        stdout: StdioCollector {
            onStreamFinished: Archiver.add(this.text.split("\n").filter(function (l) { return l.length > 0; }))
        }
    }
    Process {
        id: destPicker
        command: ["zenity", "--file-selection", "--directory", "--title=Dossier de destination", "--filename=" + Archiver.outDir + "/"]
        stdout: StdioCollector {
            onStreamFinished: { var t = this.text.trim(); if (t.length) Archiver.outDirCustom = t; }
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
            icon: Archiver.extractMode ? "download" : "archive"
            title: Archiver.extractMode ? "Extraire" : "Archiver"
            subtitle: Archiver.items.length === 0 ? "Glisse des fichiers à archiver, ou des archives à extraire"
                : Archiver.items.length + " élément" + (Archiver.items.length > 1 ? "s" : "") + " · "
                  + Archiver.totalFiles + " fichier" + (Archiver.totalFiles > 1 ? "s" : "") + " · "
                  + (Archiver.probingAny ? "calcul…" : Archiver.fmtSize(Archiver.totalSize))
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6 * win.s
            Btn { tip: "Ajouter des fichiers"; keys: "Ctrl + O"; icon: "plus"; dim: Archiver.running; onClicked: win.addFiles() }
            Btn { tip: "Ajouter un dossier"; keys: "Ctrl + Maj + O"; icon: "folder"; dim: Archiver.running; onClicked: win.addDir() }
            Btn { tip: "Vider la liste"; keys: "Ctrl + Suppr"; icon: "trash"; danger: true; dim: Archiver.running || Archiver.items.length === 0; onClicked: Archiver.clear() }
        }
        Rectangle { visible: !Ui.flat; anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }
    }

    // ── Liste
    ListView {
        id: list
        anchors.top: header.bottom
        anchors.bottom: opts.top
        anchors.left: parent.left
        anchors.right: parent.right
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: Archiver.items
        visible: Archiver.items.length > 0
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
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
                name: win.kindIcon(row.modelData)
                color: Theme.iconDim
                stroke: 1.7
            }
            Column {
                anchors.left: rowIcon.right
                anchors.leftMargin: 12 * win.s
                anchors.right: rowSize.left
                anchors.rightMargin: 12 * win.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * win.s
                Cell { width: parent.width; text: row.modelData.name; color: Theme.cream; elide: Text.ElideMiddle }
                Cell {
                    width: parent.width
                    font.pixelSize: 9.5 * win.s
                    color: Ui.faintText
                    elide: Text.ElideMiddle
                    text: (row.modelData.dir ? row.modelData.files + " fichier" + (row.modelData.files > 1 ? "s" : "") + " · " : "")
                        + row.modelData.path.substring(0, row.modelData.path.lastIndexOf("/"))
                }
            }
            Cell {
                id: rowSize
                anchors.right: rowDel.left
                anchors.rightMargin: 12 * win.s
                height: parent.height
                width: 80 * win.s
                horizontalAlignment: Text.AlignRight
                text: row.modelData.probing ? "…" : Archiver.fmtSize(row.modelData.size)
            }
            Item {
                id: rowDel
                anchors.right: parent.right
                anchors.rightMargin: win.pad
                anchors.verticalCenter: parent.verticalCenter
                width: 24 * win.s
                height: 24 * win.s
                Rectangle { anchors.fill: parent; radius: width / 2; color: delArea.containsMouse ? Theme.frameBg : "transparent" }
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 11 * win.s
                    height: 11 * win.s
                    name: "close"
                    color: delArea.containsMouse ? Theme.stateBad : Theme.iconDim
                    stroke: 1.9
                }
                MouseArea {
                    id: delArea
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !Archiver.running
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Archiver.remove(row.index)
                }
            }
            Rectangle { anchors.bottom: parent.bottom; anchors.left: parent.left; anchors.right: parent.right; anchors.leftMargin: win.pad; anchors.rightMargin: win.pad; height: 1; color: Ui.flat ? "transparent" : Theme.hair }
        }
    }

    // ── État vide
    Rectangle {
        anchors.top: header.bottom
        anchors.bottom: opts.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: win.pad
        visible: Archiver.items.length === 0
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
                name: "archive"
                color: drop.containsDrag ? Theme.vermLit : Theme.iconDim
                stroke: 1.5
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: drop.containsDrag ? "Lâche pour ajouter" : "Glisse des fichiers ou des archives ici"
                color: Theme.cream
                font.family: Theme.fontUi
                font.pixelSize: 14 * win.s
                font.weight: Font.DemiBold
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "fichiers ou dossiers depuis Thunar, ou avec +  (Ctrl + O) · Échap pour fermer"
                color: Ui.faintText
                font.family: Theme.fontUi
                font.pixelSize: 10.5 * win.s
                width: Math.min(implicitWidth, win.width - 4 * win.pad)
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // ── Réglages : format, empreinte, mot de passe, destination
    Rectangle {
        id: opts
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        anchors.leftMargin: win.pad
        anchors.rightMargin: win.pad
        anchors.bottomMargin: 10 * win.s
        height: optCol.implicitHeight + 28 * win.s
        radius: Ui.rCard
        color: Ui.liquid ? Ui.card : Theme.cardTop
        border.width: Ui.flat ? (0) : (1)
        border.color: Ui.cardRim

        Column {
            id: optCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 14 * win.s
            anchors.leftMargin: 16 * win.s
            anchors.rightMargin: 16 * win.s
            spacing: 12 * win.s

            // Format
            Row {
                visible: !Archiver.extractMode
                spacing: 14 * win.s
                Label { width: win.lw; anchors.verticalCenter: parent.verticalCenter; text: "Format" }
                SettingsSeg {
plain: true
                    anchors.verticalCenter: parent.verticalCenter
                    s: win.s
                    enabled: !Archiver.running
                    options: Archiver.formats.map(function (f) { return { label: f.label, value: f.value }; })
                    value: Archiver.format
                    onPicked: (v) => Archiver.format = v
                }
                Text {
                    visible: !win.narrow
                    anchors.verticalCenter: parent.verticalCenter
                    text: Archiver.fmt.desc
                    color: Theme.subtle
                    font.family: Theme.fontUi
                    font.pixelSize: 10.5 * win.s
                }
            }

            // Empreinte
            Row {
                visible: !Archiver.extractMode
                spacing: 14 * win.s
                Label { width: win.lw; anchors.verticalCenter: parent.verticalCenter; text: "Empreinte" }
                Rectangle {
                    id: sw
                    anchors.verticalCenter: parent.verticalCenter
                    width: 34 * win.s
                    height: 18 * win.s
                    radius: height / 2
                    color: Archiver.checksum ? Qt.alpha(Theme.vermLit, 0.45) : Theme.frameBg
                    border.width: 1
                    border.color: Archiver.checksum ? Qt.alpha(Theme.vermLit, 0.7) : Theme.frameBorder
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    Rectangle {
                        width: parent.height - 6 * win.s
                        height: width
                        radius: width / 2
                        y: 3 * win.s
                        x: Archiver.checksum ? parent.width - width - 3 * win.s : 3 * win.s
                        color: Theme.cream
                        Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !Archiver.running
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Archiver.checksum = !Archiver.checksum
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    width: Math.max(60 * win.s, Math.min(implicitWidth, optCol.width - win.lw - 110 * win.s))
                    text: Archiver.checksum
                        ? "Fichier .sha256 à côté : vérifie plus tard que l'archive n'est pas abîmée (sha256sum -c)"
                        : "Sans empreinte : impossible de vérifier l'archive plus tard"
                    color: Theme.subtle
                    font.family: Theme.fontUi
                    font.pixelSize: 10.5 * win.s
                }
            }

            // Fermer après l'archivage : toute la ligne est cliquable (avant,
            // seulement le petit interrupteur → clic sur le texte sans effet)
            Item {
                width: autoCloseRow.implicitWidth
                height: autoCloseRow.implicitHeight
                Row {
                    id: autoCloseRow
                    spacing: 14 * win.s
                    Label { width: win.lw; anchors.verticalCenter: parent.verticalCenter; text: "Après" }
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 34 * win.s
                        height: 18 * win.s
                        radius: height / 2
                        color: Flags.archiveAutoClose ? Qt.alpha(Theme.vermLit, 0.45) : Theme.frameBg
                        border.width: 1
                        border.color: Flags.archiveAutoClose ? Qt.alpha(Theme.vermLit, 0.7) : Theme.frameBorder
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        Rectangle {
                            width: parent.height - 6 * win.s
                            height: width
                            radius: width / 2
                            y: 3 * win.s
                            x: Flags.archiveAutoClose ? parent.width - width - 3 * win.s : 3 * win.s
                            color: Theme.cream
                            Behavior on x { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        width: Math.max(60 * win.s, Math.min(implicitWidth, optCol.width - win.lw - 110 * win.s))
                        text: Flags.archiveAutoClose
                            ? "Fermer la fenêtre dès que c'est fini (la notification reste)"
                            : "Garder la fenêtre ouverte à la fin"
                        color: Theme.subtle
                        font.family: Theme.fontUi
                        font.pixelSize: 10.5 * win.s
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Flags.archiveAutoClose = !Flags.archiveAutoClose
                }
            }

            // Mot de passe : 7z à créer, ou archive protégée à extraire
            Row {
                visible: Archiver.extractMode ? Archiver.needPassword : Archiver.format === "7z"
                spacing: 14 * win.s
                Label { width: win.lw; anchors.verticalCenter: parent.verticalCenter; text: "Mot de passe" }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(260 * win.s, optCol.width - win.lw - 14 * win.s)
                    height: 30 * win.s
                    radius: height / 2
                    color: Theme.frameBg
                    border.width: 1
                    border.color: pwField.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
                    TextInput {
                        id: pwField
                        anchors.left: parent.left
                        anchors.right: eye.left
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.leftMargin: 14 * win.s
                        anchors.rightMargin: 6 * win.s
                        clip: true
                        enabled: !Archiver.running
                        echoMode: win.showPw ? TextInput.Normal : TextInput.Password
                        passwordCharacter: "•"
                        color: Theme.cream
                        selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                        font.family: Theme.fontUi
                        font.pixelSize: 11.5 * win.s
                        text: Archiver.password
                        onTextEdited: Archiver.password = text
                        Connections { target: Archiver; function onPasswordChanged() { if (pwField.text !== Archiver.password) pwField.text = Archiver.password; } }
                        Keys.onReturnPressed: Archiver.start()
                        Keys.onEnterPressed: Archiver.start()
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: parent.text.length === 0
                            text: Archiver.extractMode ? "mot de passe de l'archive" : "facultatif"
                            color: Ui.faintText
                            font.family: Theme.fontUi
                            font.pixelSize: 11 * win.s
                        }
                    }
                    Item {
                        id: eye
                        anchors.right: parent.right
                        anchors.rightMargin: 6 * win.s
                        anchors.verticalCenter: parent.verticalCenter
                        width: 22 * win.s
                        height: 22 * win.s
                        GlyphIcon {
                            anchors.centerIn: parent
                            width: 12 * win.s
                            height: 12 * win.s
                            name: win.showPw ? "eye-off" : "eye"
                            color: eyeArea.containsMouse ? Theme.cream : Theme.iconDim
                            stroke: 1.8
                        }
                        MouseArea { id: eyeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.showPw = !win.showPw }
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    elide: Text.ElideRight
                    width: Math.max(60 * win.s, Math.min(implicitWidth, optCol.width - win.lw - 110 * win.s))
                    text: Archiver.extractMode ? "Puis Entrée pour réessayer"
                        : Archiver.password.length ? "AES-256 · noms des fichiers cachés aussi · à ne pas perdre, aucune récupération possible"
                                                   : "Vide = archive non chiffrée"
                    color: !Archiver.extractMode && Archiver.password.length ? Theme.vermLit : Theme.subtle
                    font.family: Theme.fontUi
                    font.pixelSize: 10.5 * win.s
                }
            }

            // Destination
            Row {
                spacing: 14 * win.s
                Label { width: win.lw; anchors.verticalCenter: parent.verticalCenter; text: "Destination" }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, optCol.width - win.lw - 80 * win.s)
                    elide: Text.ElideMiddle
                    text: Archiver.outDir === "" ? "À côté de chaque archive"
                        : Archiver.outDir + (Archiver.outDirCustom.length ? "" : Archiver.extractMode ? "  (dossier de l'archive)" : "  (dossier des fichiers)")
                    color: Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 11 * win.s
                }
                Btn { anchors.verticalCenter: parent.verticalCenter; width: 26 * win.s; height: 26 * win.s; tip: "Choisir le dossier"; keys: "Ctrl + D"; tipAt: "above"; icon: "pencil"; dim: Archiver.running; onClicked: win.chooseDest() }
                Btn { anchors.verticalCenter: parent.verticalCenter; width: 26 * win.s; height: 26 * win.s; visible: Archiver.outDirCustom.length > 0; tip: Archiver.extractMode ? "Revenir à côté des archives" : "Revenir au dossier des fichiers"; tipAt: "above"; icon: "undo"; dim: Archiver.running; onClicked: Archiver.outDirCustom = "" }
            }
        }
    }

    // ── Pied : message, progression, nom, Archiver
    Rectangle {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 96 * win.s
        color: Theme.sheen
        Rectangle { visible: !Ui.flat; anchors.top: parent.top; width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }

        Text {
            id: msg
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.top: parent.top
            anchors.topMargin: 14 * win.s
            width: parent.width * 0.6
            elide: Text.ElideRight
            text: Archiver.error.length ? Archiver.error
                : win.done && Archiver.lastExtract ? "✓ Extrait · " + (Archiver.lastCount > 1 ? Archiver.lastCount + " archives" : Archiver.lastOut.substring(Archiver.lastOut.lastIndexOf("/") + 1))
                : win.done ? "✓ Archive créée · " + Archiver.lastOut.substring(Archiver.lastOut.lastIndexOf("/") + 1)
                    + (Archiver.lastSha.length ? "  ·  SHA-256 " + Archiver.lastSha.substring(0, 16) + "…" : "")
                : Archiver.running ? (Archiver.phase === "checksum" ? "Calcul de l'empreinte…"
                    : Archiver.phase === "extract" ? "Extraction · " + Archiver.currentName : "Archivage…")
                : Archiver.items.length === 0 ? "Ajoute des fichiers ou des dossiers"
                : Archiver.probingAny ? "Calcul de la taille…"
                : Archiver.extractMode ? "Extraire " + Archiver.items.length + " archive" + (Archiver.items.length > 1 ? "s" : "")
                    + " · " + Archiver.fmtSize(Archiver.totalSize)
                : Archiver.fmt.label + " · environ " + Archiver.fmtSize(Archiver.totalSize) + (Archiver.format === "7z" && Archiver.password.length ? " · chiffrée" : "")
            color: Archiver.error.length ? Theme.stateBad : win.done ? Theme.stateGood : Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 11 * win.s
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: msg.verticalCenter
            visible: Archiver.running
            text: Archiver.phase === "checksum" ? "presque fini"
                : Archiver.pct + " %" + (Archiver.eta >= 0 ? " · " + Archiver.fmtDur(Archiver.eta) + " restant" : "")
                  + (Archiver.speed > 0 ? " · " + Archiver.speed.toFixed(0) + " Mo/s" : "")
            color: Theme.cream
            font.family: Theme.fontUi
            font.pixelSize: 11 * win.s
            font.features: { "tnum": 1 }
        }
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: win.pad
            anchors.rightMargin: win.pad
            anchors.top: msg.bottom
            anchors.topMargin: 8 * win.s
            height: 3 * win.s
            radius: 1.5 * win.s
            color: Theme.threadBg
            visible: Archiver.running
            Rectangle {
                width: parent.width * Math.min(1, Archiver.pct / 100)
                height: parent.height
                radius: parent.radius
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Theme.vermDeep }
                    GradientStop { position: 1.0; color: Theme.vermLit }
                }
                Behavior on width { NumberAnimation { duration: Motion.standard } }
            }
        }

        Row {
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14 * win.s
            spacing: 10 * win.s
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: !win.narrow
                opacity: Archiver.extractMode ? 0 : 1
                text: "Nom de l'archive"
                color: Ui.faintText
                font.family: Theme.fontUi
                font.pixelSize: 10.5 * win.s
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: footer.width - 2 * win.pad - (win.narrow ? 0 : 110 * win.s) - actionBtn.width - 20 * win.s - (win.done ? 42 * win.s : 0)
                height: 32 * win.s
                radius: height / 2
                color: Theme.frameBg
                border.width: 1
                border.color: nameField.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
                opacity: Archiver.extractMode ? 0 : (Archiver.items.length && !Archiver.running ? 1 : 0.45)
                TextInput {
                    id: nameField
                    anchors.left: parent.left
                    anchors.right: extText.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14 * win.s
                    anchors.rightMargin: 6 * win.s
                    clip: true
                    enabled: Archiver.items.length > 0 && !Archiver.running && !Archiver.extractMode
                    color: Theme.cream
                    selectByMouse: true
                    selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                    font.family: Theme.fontUi
                    font.pixelSize: 11.5 * win.s
                    text: Archiver.customName.length ? Archiver.customName : Archiver.defaultName
                    onTextEdited: Archiver.customName = text
                    function sync() { if (!activeFocus) text = Archiver.customName.length ? Archiver.customName : Archiver.defaultName; }
                    Connections {
                        target: Archiver
                        function onDefaultNameChanged() { nameField.sync(); }
                        function onCustomNameChanged() { nameField.sync(); }
                    }
                    Keys.onReturnPressed: Archiver.start()
                    Keys.onEnterPressed: Archiver.start()
                }
                Text {
                    id: extText
                    anchors.right: parent.right
                    anchors.rightMargin: 14 * win.s
                    anchors.verticalCenter: parent.verticalCenter
                    text: Archiver.fmt.ext
                    color: Ui.faintText
                    font.family: Theme.fontUi
                    font.pixelSize: 11 * win.s
                }
            }
            Btn {
                visible: win.done
                anchors.verticalCenter: parent.verticalCenter
                tipAt: "above"
                tip: "Afficher dans le dossier"
                icon: "folder"
                onClicked: Archiver.show(Archiver.lastOut)
            }
            Btn {
                id: actionBtn
                anchors.verticalCenter: parent.verticalCenter
                tipAt: "above"
                tip: Archiver.running ? "Annuler" : Archiver.extractMode ? "Extraire" : "Archiver"
                keys: Archiver.running ? "Échap deux fois" : "Entrée"
                icon: Archiver.running ? "close" : Archiver.extractMode ? "download" : "archive"
                primary: !Archiver.running
                danger: Archiver.running
                dim: !Archiver.running && !Archiver.canStart
                onClicked: Archiver.running ? Archiver.cancel() : Archiver.start()
            }
        }
    }

    // ── Glisser-déposer sur toute la fenêtre
    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
        enabled: !Archiver.running
        onDropped: (d) => { if (d.hasUrls) Archiver.add(d.urls); }
    }
    Rectangle {
        anchors.fill: parent
        visible: drop.containsDrag && Archiver.items.length > 0
        color: Qt.alpha(Theme.vermLit, 0.06)
        border.width: 2
        border.color: Qt.alpha(Theme.vermLit, 0.6)
    }
}
