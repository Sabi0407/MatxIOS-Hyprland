pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Fenêtre « Archiver » (Mod+Alt+A, clic droit Thunar → Archiver… ou Extraire vers…) : même
 * famille que Renommer une série (SeriesRenameWindow). Elle fait aussi l'extraction : si tout ce qu'on y met est
 * une archive, elle passe seule en mode « Extraire » (pas de format ni de nom, mot de passe si l'archive est protégée,
 * pause avec Espace). Un clic sur la bulle « Extraction » de l'île (Extraire ici) l'ouvre sur l'extraction en cours.
 *   en-tête : titre, résumé (éléments, fichiers, taille), Ajouter / Dossier / Vider ;
 *   liste   : fichiers et dossiers à archiver ;
 *   réglages: format (TAR · TAR.ZST · ZIP · 7Z), empreinte SHA-256,
 *             mot de passe (7Z), dossier de destination ;
 *   pied    : nom de l'archive, progression, Archiver / Annuler.
 * Deux visages suivant l'interrupteur de style : Material (en-tête à pastille, boutons tonals, blocs tonals aux coins de 24, bouton
 * principal plein) et verre liquide / iOS (grand titre, capsule d'outils, cartes groupées à filets, bouton principal en capsule).
 * Briques : WinBtn, WinToolbar, WinCard, WinField, WinPrimary, WinIcon.
 * Glisser-déposer depuis Thunar sur toute la fenêtre.
 *   Échap fermer (pendant l'archivage : 2× Échap = annuler) · Espace pause / reprise (extraction) · Ctrl+O fichiers ·
 *   Ctrl+Maj+O dossier · Ctrl+Suppr vider · Ctrl+D destination · Entrée archiver
 */
Rectangle {
    id: win

    // Échelle auto selon la taille de la fenêtre (redimensionnable)
    property real s: Math.max(0.8, Math.min(1.1, Math.min(width / 560, height / 560)))
    readonly property bool narrow: width < 620
    readonly property real lw: Math.ceil(lwProbe.implicitWidth) + 6 * s
    signal closeRequested()

    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }
    readonly property bool mat: Ui.material
    readonly property real pad: (mat ? 24 : 18) * s
    /** Marge intérieure des lignes, dans les cartes. */
    readonly property real ip: 14 * s
    /** Largeur qu'un bouton rond ajoute à une rangée (bouton + espacement). */
    readonly property real btnStep: (mat ? 48 : 42) * s
    readonly property real r: 10 * s
    property bool showPw: false

    // ── Briques (mêmes boutons ronds à icône que Renommer une série)
    component Btn: WinBtn { s: win.s }
    component Cell: WinCell { s: win.s }
    /** Sert seulement à mesurer le plus long des libellés (voir `lw`). */
    Label { id: lwProbe; visible: false; text: "Mot de passe" }
    /** Texte d'aide à droite d'un réglage ; `clickable` : un clic sur le texte agit comme le réglage lui-même. */
    component Hint: Text {
        signal activated()
        property bool clickable: false
        property real reserve: 110
        anchors.verticalCenter: parent.verticalCenter
        elide: Text.ElideRight
        width: Math.max(60 * win.s, Math.min(implicitWidth, optCol.width - win.lw - reserve * win.s))
        color: Theme.subtle
        font.family: Theme.fontUi
        font.pixelSize: 10.5 * win.s
        MouseArea {
            anchors.fill: parent
            enabled: parent.clickable
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.activated()
        }
    }
    // Material : étiquette en casse normale (les capitales espacées sont du style iOS), 22/12/2026.
    component Label: Text {
        color: win.mat ? Ui.faintText : Theme.cream
        font.family: Theme.fontUi
        font.pixelSize: (win.mat ? 12 : 12.5) * win.s
        font.weight: win.mat ? Font.Medium : Font.Normal
    }
    /** Filet entre deux réglages (style iOS seulement) ; `visible` à lier à la ligne qui le précède. */
    component Sep: Rectangle {
        width: parent ? parent.width : 0
        height: 1
        color: Qt.alpha(Theme.cream, 0.13)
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
    readonly property bool hasItems: Archiver.items.length > 0
    readonly property bool done: Archiver.lastOut.length > 0 && !Archiver.running && !hasItems
    /** Le pied (nom, progression, bouton) n'apparaît que s'il y a quelque chose à faire ou à dire. */
    readonly property bool footerOn: hasItems || done || Archiver.running || Archiver.error.length > 0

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
        else if (e.key === Qt.Key_Space && Archiver.running && Archiver.lastExtract) Archiver.togglePause();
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
        height: (win.mat ? 88 : 84) * win.s

        AppTitle {
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            s: win.s
            large: !win.mat
            maxW: header.width - 2 * win.pad - 150 * win.s
            icon: Archiver.extractMode ? "download" : "archive"
            title: Archiver.extractMode ? "Extraire" : "Archiver"
            subtitle: !win.hasItems ? "Les archives sont extraites, le reste est archivé"
                : Archiver.items.length + " élément" + (Archiver.items.length > 1 ? "s" : "") + " · "
                  + Archiver.totalFiles + " fichier" + (Archiver.totalFiles > 1 ? "s" : "") + " · "
                  + (Archiver.probingAny ? "calcul…" : Archiver.fmtSize(Archiver.totalSize))
        }
        WinToolbar {
            s: win.s
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            Btn { bar: true; tip: "Ajouter des fichiers"; keys: "Ctrl + O"; icon: "plus"; dim: Archiver.running; onClicked: win.addFiles() }
            Btn { bar: true; tip: "Ajouter un dossier"; keys: "Ctrl + Maj + O"; icon: "folder"; dim: Archiver.running; onClicked: win.addDir() }
            Btn { bar: true; tip: "Vider la liste"; keys: "Ctrl + Suppr"; icon: "trash"; danger: true; dim: Archiver.running || Archiver.items.length === 0; onClicked: Archiver.clear() }
        }
    }

    // ── Liste : une carte (Material : bloc tonal, lignes qui s'arrondissent au survol ; iOS : carte groupée, lignes séparées par des filets)
    WinCard {
        id: listCard
        s: win.s
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: win.pad
        anchors.rightMargin: win.pad
        // Hauteur des lignes, plafonnée par la place que laissent les réglages
        height: Math.min(opts.y - listCard.y - 10 * win.s, list.contentHeight)
        visible: Archiver.items.length > 0
        // Material : pas de bloc autour, chaque ligne est sa propre carte (liste groupée d'Android 16).
        color: win.mat ? "transparent" : Ui.card
    ListView {
        id: list
        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        spacing: win.mat ? 2 * win.s : 0
        model: Archiver.items
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            width: list.width
            height: (win.mat ? 58 : 54) * win.s
            // Material : grands coins en haut et en bas du groupe, petits entre deux lignes (Android 16).
            readonly property bool firstRow: index === 0
            readonly property bool lastRow: index === Archiver.items.length - 1
            topLeftRadius: win.mat ? (firstRow ? 20 : 4) * win.s : 0
            topRightRadius: win.mat ? (firstRow ? 20 : 4) * win.s : 0
            bottomLeftRadius: win.mat ? (lastRow ? 20 : 4) * win.s : 0
            bottomRightRadius: win.mat ? (lastRow ? 20 : 4) * win.s : 0
            color: win.mat ? Qt.tint(Qt.color(Dyn.surfaceContainerHigh), Ui.stateLayer(Theme.cream, rowArea.containsMouse, false))
                : rowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
            MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
            WinIcon {
                id: rowIcon
                s: win.s
                anchors.left: parent.left
                anchors.leftMargin: win.ip
                anchors.verticalCenter: parent.verticalCenter
                name: win.kindIcon(row.modelData)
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
                    font.pixelSize: 10 * win.s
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
                anchors.rightMargin: win.ip
                anchors.verticalCenter: parent.verticalCenter
                width: 28 * win.s
                height: 28 * win.s
                Rectangle { anchors.fill: parent; radius: width / 2; color: delArea.containsMouse ? Theme.frameBg : "transparent" }
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 16 * win.s
                    height: 16 * win.s
                    name: "close"
                    color: delArea.containsMouse ? Theme.stateBad : Theme.subtle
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
            // Filet iOS, aligné sur le début du texte, sauf après la dernière ligne
            Rectangle {
                visible: !win.mat && row.index < Archiver.items.length - 1
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: win.ip + rowIcon.width + 12 * win.s
                height: 1
                color: Qt.alpha(Theme.cream, 0.13)
            }
        }
    }
    }

    // ── État vide
    WinCard {
        s: win.s
        anchors.top: header.bottom
        anchors.bottom: opts.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: win.pad
        visible: Archiver.items.length === 0
        color: drop.containsDrag ? Qt.alpha(Ui.colorOf("outils"), 0.12) : Ui.card
        border.width: drop.containsDrag ? 1.5 : (win.mat ? 0 : 1)
        border.color: drop.containsDrag ? Qt.alpha(Ui.colorOf("outils"), 0.6) : Ui.cardRim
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
                text: drop.containsDrag ? "Lâche pour ajouter" : "Glisse des fichiers, dossiers ou archives"
                color: Theme.cream
                font.family: Theme.fontUi
                font.pixelSize: 14 * win.s
                font.weight: Font.DemiBold
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "depuis Thunar, ou avec +  (Ctrl + O)"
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
    WinCard {
        id: opts
        s: win.s
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        anchors.leftMargin: win.pad
        anchors.rightMargin: win.pad
        anchors.bottomMargin: win.hasItems ? 10 * win.s : 0
        visible: win.hasItems
        height: win.hasItems ? optCol.implicitHeight + 28 * win.s : 0

        Column {
            id: optCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.topMargin: 14 * win.s
            anchors.leftMargin: win.ip + 2 * win.s
            anchors.rightMargin: win.ip + 2 * win.s
            spacing: (win.mat ? 12 : 8) * win.s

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
            Sep { visible: !win.mat && !Archiver.extractMode }

            // Empreinte
            Row {
                visible: !Archiver.extractMode
                spacing: 14 * win.s
                Label { width: win.lw; anchors.verticalCenter: parent.verticalCenter; text: "Empreinte" }
                LinkToggle {
                    anchors.verticalCenter: parent.verticalCenter
                    s: win.s
                    enabled: !Archiver.running
                    on: Archiver.checksum
                    onToggled: Archiver.checksum = !Archiver.checksum
                }
                Hint {
                    reserve: 130
                    clickable: !Archiver.running
                    onActivated: Archiver.checksum = !Archiver.checksum
                    text: Archiver.checksum ? "Crée un fichier .sha256 à côté de l'archive" : "Pas de fichier .sha256"
                }
            }
            Sep { visible: !win.mat && !Archiver.extractMode }

            // À la fin : fermer la fenêtre ou la garder ouverte (la notification reste dans les deux cas)
            Row {
                spacing: 14 * win.s
                Label { width: win.lw; anchors.verticalCenter: parent.verticalCenter; text: "À la fin" }
                LinkToggle {
                    anchors.verticalCenter: parent.verticalCenter
                    s: win.s
                    on: Flags.archiveAutoClose
                    onToggled: Flags.archiveAutoClose = !Flags.archiveAutoClose
                }
                Hint {
                    reserve: 130
                    clickable: true
                    onActivated: Flags.archiveAutoClose = !Flags.archiveAutoClose
                    text: Flags.archiveAutoClose ? "Fermer la fenêtre" : "Garder la fenêtre ouverte"
                }
            }
            Sep { visible: !win.mat }

            // Originaux à la corbeille (22/12/2026) : après une archive relue sans erreur, ou une extraction réussie
            Row {
                spacing: 14 * win.s
                Label { width: win.lw; anchors.verticalCenter: parent.verticalCenter; text: "Originaux" }
                LinkToggle {
                    anchors.verticalCenter: parent.verticalCenter
                    s: win.s
                    on: Flags.archiveTrashSources
                    onToggled: Flags.archiveTrashSources = !Flags.archiveTrashSources
                }
                Hint {
                    reserve: 130
                    clickable: true
                    onActivated: Flags.archiveTrashSources = !Flags.archiveTrashSources
                    text: !Flags.archiveTrashSources ? "Gardés à leur place"
                        : Archiver.extractMode ? "Archives à la corbeille une fois extraites"
                        : "À la corbeille une fois l'archive relue sans erreur"
                }
            }
            Sep { visible: !win.mat }

            // Mot de passe : 7z à créer, ou archive protégée à extraire
            Row {
                visible: Archiver.extractMode ? Archiver.needPassword : Archiver.format === "7z"
                spacing: 14 * win.s
                Label { width: win.lw; anchors.verticalCenter: parent.verticalCenter; text: "Mot de passe" }
                WinField {
                    s: win.s
                    focused: pwField.activeFocus
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(190 * win.s, optCol.width - win.lw - 14 * win.s)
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
                        width: 28 * win.s
                        height: 28 * win.s
                        GlyphIcon {
                            anchors.centerIn: parent
                            width: 16 * win.s
                            height: 16 * win.s
                            name: win.showPw ? "eye-off" : "eye"
                            color: eyeArea.containsMouse ? Theme.cream : Theme.subtle
                            stroke: 1.8
                        }
                        MouseArea { id: eyeArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.showPw = !win.showPw }
                    }
                }
                Hint {
                    reserve: 215
                    text: Archiver.extractMode ? "Puis Entrée pour réessayer"
                        : Archiver.password.length ? "AES-256, noms cachés · aucune récupération possible"
                                                   : "Vide = archive non chiffrée"
                    color: !Archiver.extractMode && Archiver.password.length ? Theme.vermLit : Theme.subtle
                }
            }
            Sep { visible: !win.mat && (Archiver.extractMode ? Archiver.needPassword : Archiver.format === "7z") }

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
        height: win.footerOn ? (win.mat ? 104 : 100) * win.s : 0
        visible: height > 1
        Behavior on height { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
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
                : Archiver.running && Archiver.paused ? "En pause · " + Archiver.currentName
                : Archiver.running ? (Archiver.phase === "checksum" ? "Calcul de l'empreinte…"
                    : Archiver.phase === "extract" ? "Extraction · " + Archiver.currentName : "Archivage…")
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
            WinField {
                s: win.s
                focused: nameField.activeFocus
                anchors.verticalCenter: parent.verticalCenter
                width: footer.width - 2 * win.pad - (win.narrow ? 0 : 110 * win.s) - actionBtn.width - 20 * win.s - (win.done ? win.btnStep : 0) - (pauseBtn.visible ? win.btnStep : 0)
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
                id: pauseBtn
                visible: Archiver.running && Archiver.lastExtract
                anchors.verticalCenter: parent.verticalCenter
                tipAt: "above"
                tip: Archiver.paused ? "Reprendre" : "Pause"
                keys: "Espace"
                icon: Archiver.paused ? "play" : "pause"
                onClicked: Archiver.togglePause()
            }
            WinPrimary {
                id: actionBtn
                s: win.s
                anchors.verticalCenter: parent.verticalCenter
                text: Archiver.running ? "Annuler" : Archiver.extractMode ? "Extraire" : "Archiver"
                tip: Archiver.running ? "Annuler l'opération en cours" : ""
                keys: Archiver.running ? "Échap deux fois" : "Entrée"
                icon: Archiver.running ? "close" : Archiver.extractMode ? "download" : "archive"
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
