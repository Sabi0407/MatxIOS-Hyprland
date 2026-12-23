pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../lib/format.js" as Fmt

/**
 * Contenu de la grande fenêtre « Fusion vidéo » (Mod+Alt+F) : même logique
 * que la page des Réglages (VideoMerge), en version détaillée.
 *   en-tête : titre, résumé (nombre, durée, taille), Ajouter / Vider / Dossier ;
 *   tableau : aperçu, nom, durée, résolution, codecs, taille, état, ordre ;
 *   pied    : mode (copie / réencodage), nom de sortie, progression, Fusionner.
 * Onglet « Historique » : fusions réussies (date, morceaux, durée, taille),
 * avec lecture, ouverture du dossier et retrait de la liste.
 * Pendant une fusion, on prépare la suivante : Entrée l'ajoute à la file
 * d'attente (bandeau au-dessus du pied), lancée dès que la précédente finit.
 * Toute la fenêtre accepte le glisser-déposer depuis Thunar. Boutons en
 * icônes seules (infobulle = nom + raccourci) ; raccourcis plus bas.
 * Deux visages suivant l'interrupteur de style : Material (en-tête à pastille, boutons tonals, blocs tonals aux coins de 24,
 * bouton principal plein) et verre liquide / iOS (grand titre, capsule d'outils, cartes groupées à filets, bouton principal
 * en capsule). Briques : WinBtn, WinToolbar, WinCard, WinField, WinPrimary.
 */
Rectangle {
    id: win

    // Échelle auto selon la taille de la fenêtre (redimensionnable)
    property real s: Math.max(0.8, Math.min(1.1, Math.min(width / 560, height / 560)))
    // Colonnes du tableau selon la largeur : large > moyen > étroit
    readonly property int tier: width >= 860 ? 2 : width >= 620 ? 1 : 0
    signal closeRequested()

    // Même fond que les cartes de l'île : dégradé cardTop → cardBot.
    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }
    readonly property real r: 10 * s
    /** Onglet affiché : liste à fusionner (false) ou historique (true). */
    property bool showHistory: false
    onVisibleChanged: if (visible) VideoMerge.refreshHistory()

    // ── Briques
    /** Bouton carré, icône seule ; l'infobulle donne le nom et le raccourci. */
    component Btn: WinBtn { s: win.s }

    component IconBtn: Item {
        id: ib
        property string icon: ""
        property bool danger: false
        property bool dim: false
        property bool free: false
        signal clicked()
        // Icônes d'action : 16 px dans une zone de 28, couleur lisible (22/12/2026).
        width: 28 * win.s
        height: 28 * win.s
        opacity: ib.dim ? 0.3 : 1
        Rectangle {
            anchors.fill: parent
            radius: width / 2
            color: iba.containsMouse && !ib.dim ? Theme.frameBg : "transparent"
        }
        GlyphIcon {
            anchors.centerIn: parent
            width: 16 * win.s
            height: 16 * win.s
            name: ib.icon
            color: iba.containsMouse && !ib.dim ? (ib.danger ? Theme.stateBad : Theme.cream) : Theme.subtle
            stroke: 1.9
        }
        MouseArea {
            id: iba
            anchors.fill: parent
            hoverEnabled: true
            enabled: !ib.dim
            cursorShape: Qt.PointingHandCursor
            onClicked: ib.clicked()
        }
    }

    component Cell: WinCell { s: win.s }

    /** Fin de ligne d'une liste ordonnée : monter, descendre, retirer (de droite à gauche). `count` : nombre de lignes. */
    component RowActions: Row {
        id: ra
        property int index: 0
        property int count: 0
        signal moveUp()
        signal moveDown()
        signal removed()
        layoutDirection: Qt.RightToLeft
        spacing: 2 * win.s
        IconBtn { anchors.verticalCenter: parent.verticalCenter; icon: "close"; danger: true; onClicked: ra.removed() }
        IconBtn { anchors.verticalCenter: parent.verticalCenter; icon: "chevron-down"; dim: ra.index >= ra.count - 1; onClicked: ra.moveDown() }
        IconBtn { anchors.verticalCenter: parent.verticalCenter; icon: "chevron-up"; dim: ra.index === 0; onClicked: ra.moveUp() }
    }

    // Colonnes du tableau (largeurs fixes, le nom prend le reste)
    readonly property real cNum: (tier ? 34 : 28) * s
    readonly property real cThumb: (tier ? 112 : 0) * s
    readonly property real cDur: (tier ? 78 : 0) * s
    readonly property real cRes: (tier === 2 ? 92 : 0) * s
    readonly property real cCodec: (tier === 2 ? 104 : 0) * s
    readonly property real cSize: (tier ? 78 : 0) * s
    readonly property real cState: (tier ? 104 : 72) * s
    readonly property real cAct: 92 * s
    readonly property bool mat: Ui.material
    readonly property real pad: (mat ? 24 : 18) * s
    /** Marge intérieure des lignes, dans les cartes. */
    readonly property real ip: 14 * s
    /** Début du contenu d'une ligne, depuis le bord d'une carte (la liste Material a en plus 8 de marge). */
    readonly property real rowX: ip + (mat ? 8 * s : 0)
    /** Largeur qu'un bouton rond ajoute à une rangée (bouton + espacement). */
    readonly property real btnStep: (mat ? 48 : 42) * s

    function addFiles() { if (!picker.running) { win.showHistory = false; picker.running = true; } }
    function openOutDir() {
        // Fusion finie : son dossier, vidéo sélectionnée ; sinon le dossier de sortie.
        if (VideoMerge.lastOut.length && !VideoMerge.running) { VideoMerge.show(VideoMerge.lastOut); return; }
        Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && thunar \"$1\"", "sh", VideoMerge.outDir]); }
    /** Tout supprimer : 1er clic arme (3 s), 2e clic confirme. Les vidéos restent. */
    property bool clearArmed: false
    Timer { id: disarm; interval: 3000; onTriggered: win.clearArmed = false }
    function clearHistory() {
        if (!VideoMerge.history.length) return;
        if (win.clearArmed) { VideoMerge.clearHistory(); win.clearArmed = false; disarm.stop(); }
        else { win.clearArmed = true; disarm.restart(); }
    }
    /** Bouton principal / Entrée : renommer, fusionner, mettre en file ou relancer la file. */
    function act() {
        if (footer.done) VideoMerge.rename(nameField.text);
        else if (VideoMerge.files.length) VideoMerge.start();
        else VideoMerge.runNext();
    }
    function chooseDest() { if (!destPicker.running) destPicker.running = true; }
    Process {
        id: destPicker
        command: ["zenity", "--file-selection", "--directory", "--title=Dossier de sortie des fusions", "--filename=" + VideoMerge.outDir + "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = this.text.trim();
                if (t.length) Flags.mergeOutDir = t === VideoMerge.defaultOutDir ? "" : t;
            }
        }
    }
    function toggleHistory() { win.showHistory = !win.showHistory; if (win.showHistory) VideoMerge.refreshHistory(); }

    // ── Raccourcis clavier
    //   Échap        fermer (pendant une fusion : 2× Échap = annuler)
    //   Ctrl+O       ajouter       Ctrl+Suppr  vider
    //   Ctrl+D       dossier       Ctrl+H      historique
    //   Entrée       fusionner (pendant une fusion : ajouter à la file ;
    //                une fois fini : renommer)
    property double escAt: 0
    focus: true
    Keys.onPressed: (e) => {
        var ctrl = e.modifiers & Qt.ControlModifier;
        if (e.key === Qt.Key_Escape) {
            if (VideoMerge.running) {
                if (Date.now() - win.escAt < 1500) VideoMerge.cancel();
                win.escAt = Date.now();
            } else if (nameField.activeFocus) {
                win.forceActiveFocus();
            } else {
                win.closeRequested();
            }
        } else if (ctrl && e.key === Qt.Key_O) win.addFiles();
        else if (ctrl && e.key === Qt.Key_H) win.toggleHistory();
        else if (ctrl && e.key === Qt.Key_D) win.openOutDir();
        else if (ctrl && e.key === Qt.Key_Delete) { if (win.showHistory) win.clearHistory(); else VideoMerge.clear(); }
        else if (!win.showHistory && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) {
            win.act();
        } else return;
        e.accepted = true;
    }

    Process {
        id: picker
        command: ["zenity", "--file-selection", "--multiple", "--separator=\n", "--title=Vidéos à fusionner",
            "--file-filter=Vidéos | *.mp4 *.mkv *.mov *.m4v *.webm *.avi *.ts *.wmv *.mpg *.mpeg"]
        stdout: StdioCollector {
            onStreamFinished: VideoMerge.add(this.text.split("\n").filter(function (l) { return l.length > 0; }))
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
            maxW: header.width - 2 * win.pad - 200 * win.s
            icon: "merge"
            title: win.showHistory ? "Fusion vidéo · historique" : "Fusion vidéo"
            subtitle: win.showHistory
                ? (win.clearArmed ? "Clique encore sur la corbeille pour vider l'historique (les vidéos restent)"
                   : VideoMerge.history.length ? VideoMerge.history.length + " fusion" + (VideoMerge.history.length > 1 ? "s" : "") + " réussie" + (VideoMerge.history.length > 1 ? "s" : "") : "Aucune fusion pour l'instant")
                : VideoMerge.files.length === 0 ? "Mises bout à bout, dans l'ordre de la liste"
                : VideoMerge.files.length + " vidéo" + (VideoMerge.files.length > 1 ? "s" : "") + " · "
                  + VideoMerge.fmtDur(VideoMerge.totalDur) + " · " + VideoMerge.fmtSize(VideoMerge.totalSize)
        }

        WinToolbar {
            s: win.s
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            Btn { bar: true; visible: !win.showHistory; tip: "Ajouter des vidéos"; keys: "Ctrl + O"; icon: "plus"; onClicked: win.addFiles() }
            Btn { bar: true; visible: !win.showHistory; tip: "Vider la liste"; keys: "Ctrl + Suppr"; icon: "trash"; danger: true; dim: VideoMerge.files.length === 0; onClicked: VideoMerge.clear() }
            Btn {
                bar: true
                visible: win.showHistory
                tip: win.clearArmed ? "Cliquer encore pour tout supprimer" : "Tout supprimer l'historique"
                keys: "Ctrl + Suppr"
                icon: "trash"
                danger: true
                primary: win.clearArmed
                dim: VideoMerge.history.length === 0
                onClicked: win.clearHistory()
            }
            Btn { bar: true; tip: "Ouvrir le dossier de sortie"; keys: "Ctrl + D"; icon: "folder"; onClicked: win.openOutDir() }
            Btn {
                bar: true
                tip: win.showHistory ? "Retour à la fusion" : "Historique"
                keys: "Ctrl + H"
                icon: win.showHistory ? "merge" : "clock"
                primary: win.showHistory
                onClicked: win.toggleHistory()
            }
        }
    }

    // ── En-tête du tableau
    Row {
        id: thead
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.leftMargin: win.pad + win.rowX
        height: 28 * win.s
        visible: VideoMerge.files.length > 0 && !win.showHistory
        readonly property real nameW: win.width - 2 * win.pad - 2 * win.rowX - win.cNum - win.cThumb - win.cDur - win.cRes - win.cCodec - win.cSize - win.cState - win.cAct
        Cell { width: win.cNum; height: parent.height; text: "#"; color: Ui.faintText }
        Cell { width: win.cThumb; height: parent.height; text: "Aperçu"; color: Ui.faintText }
        Cell { width: thead.nameW; height: parent.height; text: "Nom"; color: Ui.faintText }
        Cell { width: win.cDur; height: parent.height; text: "Durée"; color: Ui.faintText }
        Cell { width: win.cRes; height: parent.height; text: "Résolution"; color: Ui.faintText }
        Cell { width: win.cCodec; height: parent.height; text: "Codecs"; color: Ui.faintText }
        Cell { width: win.cSize; height: parent.height; text: "Taille"; color: Ui.faintText }
        Cell { width: win.cState; height: parent.height; text: "État"; color: Ui.faintText }
        Cell { width: win.cAct; height: parent.height; text: "Ordre"; color: Ui.faintText; horizontalAlignment: Text.AlignRight }
    }

    // ── Liste : une carte (Material : bloc tonal, lignes qui s'arrondissent au survol ; iOS : carte groupée, lignes séparées par des filets)
    WinCard {
        id: listCard
        s: win.s
        anchors.top: thead.visible ? thead.bottom : header.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: win.pad
        anchors.rightMargin: win.pad
        // Hauteur des lignes, plafonnée par la place au-dessus de la file d'attente et du pied
        height: Math.min(queueBox.y - listCard.y - 10 * win.s, list.contentHeight)
        visible: VideoMerge.files.length > 0 && !win.showHistory
        // Material : pas de bloc autour, chaque ligne est sa propre carte (liste groupée d'Android 16).
        color: win.mat ? "transparent" : Ui.card
    ListView {
        id: list
        anchors.fill: parent
        clip: true
        spacing: win.mat ? 2 * win.s : 0
        boundsBehavior: Flickable.StopAtBounds
        // Défilement à la souris seulement si la liste dépasse : sinon le glisser d'une ligne reste libre.
        interactive: contentHeight > height
        model: VideoMerge.files

        delegate: Rectangle {
            id: rowItem
            required property var modelData
            required property int index
            width: list.width
            // Lignes compactes quand la vignette est masquée (fenêtre étroite), 22/12/2026.
            height: (win.cThumb > 0 ? 76 : 56) * win.s
            // Material : grands coins en haut et en bas du groupe, petits entre deux lignes (Android 16).
            readonly property bool firstRow: index === 0
            readonly property bool lastRow: index === VideoMerge.files.length - 1
            topLeftRadius: win.mat ? (firstRow ? 20 : 4) * win.s : 0
            topRightRadius: win.mat ? (firstRow ? 20 : 4) * win.s : 0
            bottomLeftRadius: win.mat ? (lastRow ? 20 : 4) * win.s : 0
            bottomRightRadius: win.mat ? (lastRow ? 20 : 4) * win.s : 0
            color: win.mat ? Qt.tint(Qt.color(Dyn.surfaceContainerHigh), Ui.stateLayer(Theme.cream, rowArea.containsMouse, false))
                : rowArea.containsMouse ? Qt.rgba(1, 1, 1, 0.06) : "transparent"
            readonly property bool sameFmt: !VideoMerge.files.length || modelData.sig === VideoMerge.files[0].sig

            MouseArea { id: rowArea; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

            // Glisser une ligne pour changer l'ordre (22/12/2026) ; les flèches restent pour le clavier.
            property real dragY: 0
            z: dragger.active ? 10 : 0
            transform: Translate { y: dragger.active ? rowItem.dragY : 0 }
            HoverHandler { cursorShape: dragger.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor }
            DragHandler {
                id: dragger
                target: null
                xAxis.enabled: false
                grabPermissions: PointerHandler.TakeOverForbidden
                onTranslationChanged: if (active) rowItem.dragY = translation.y
                onActiveChanged: {
                    if (active) { rowItem.dragY = 0; return; }
                    var to = Math.max(0, Math.min(VideoMerge.files.length - 1, rowItem.index + Math.round(rowItem.dragY / rowItem.height)));
                    rowItem.dragY = 0;
                    VideoMerge.moveTo(rowItem.index, to);
                }
            }
            // Pendant le glisser : la ligne est surlignée et une barre montre où elle va se poser.
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                visible: dragger.active
                color: Qt.alpha(Theme.vermLit, 0.14)
                border.width: 1
                border.color: Qt.alpha(Theme.vermLit, 0.5)
            }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: win.ip
                anchors.verticalCenter: parent.verticalCenter
                height: parent.height

                Cell { width: win.cNum; height: parent.height; text: (rowItem.index + 1) + "."; color: Theme.cream; font.weight: Font.DemiBold }
                Item {
                    width: win.cThumb
                    height: parent.height
                    clip: true
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 100 * win.s
                        height: 56 * win.s
                        radius: 8 * win.s
                        color: Theme.frameBg
                        border.width: 1
                        border.color: Theme.frameBorder
                        clip: true
                        Image {
                            anchors.fill: parent
                            anchors.margins: 1
                            source: rowItem.modelData.thumb ? "file://" + rowItem.modelData.thumb : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            sourceSize.width: 200
                            visible: status === Image.Ready
                        }
                        GlyphIcon {
                            anchors.centerIn: parent
                            visible: !rowItem.modelData.thumb
                            width: 16 * win.s
                            height: 16 * win.s
                            name: "video"
                            color: Theme.iconDim
                            stroke: 1.7
                        }
                    }
                }
                Cell { width: thead.nameW; height: parent.height; text: rowItem.modelData.name.replace(/\s*\n\s*/g, " "); color: Theme.cream; elide: Text.ElideMiddle; rightPadding: 10 * win.s }
                Cell { width: win.cDur; height: parent.height; text: rowItem.modelData.dur ? VideoMerge.fmtDur(rowItem.modelData.dur) : "—" }
                Cell { width: win.cRes; height: parent.height; text: rowItem.modelData.w ? rowItem.modelData.w + "×" + rowItem.modelData.h : "—" }
                Cell { width: win.cCodec; height: parent.height; text: rowItem.modelData.vcodec ? rowItem.modelData.vcodec + " · " + rowItem.modelData.acodec : "—" }
                Cell { width: win.cSize; height: parent.height; text: rowItem.modelData.size ? VideoMerge.fmtSize(rowItem.modelData.size) : "—" }
                Cell {
                    width: win.cState
                    height: parent.height
                    text: rowItem.modelData.probing ? "Analyse…"
                        : !rowItem.modelData.ok ? "Illisible"
                        : !rowItem.sameFmt ? "Format différent" : "Prête"
                    color: rowItem.modelData.probing ? Ui.faintText
                        : !rowItem.modelData.ok ? Theme.stateBad
                        : !rowItem.sameFmt ? Theme.vermLit : Theme.stateGood
                }
                RowActions {
                    width: win.cAct
                    height: parent.height
                    index: rowItem.index
                    count: VideoMerge.files.length
                    onMoveUp: VideoMerge.move(rowItem.index, -1)
                    onMoveDown: VideoMerge.move(rowItem.index, 1)
                    onRemoved: VideoMerge.remove(rowItem.index)
                }
            }
            // Filet iOS entre les lignes, sauf après la dernière
            Rectangle {
                visible: !win.mat && rowItem.index < VideoMerge.files.length - 1
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                // Filet en retrait façon iOS : il commence après le numéro et la vignette.
                anchors.leftMargin: win.ip + win.cNum + win.cThumb
                height: 1
                color: Qt.alpha(Theme.cream, 0.13)
            }
        }
    }
    }

    // ── Historique
    readonly property real hDate: (tier ? 118 : 72) * s
    readonly property real hMode: (tier === 2 ? 118 : 0) * s
    readonly property real hState: (tier ? 104 : 72) * s
    readonly property real hAct: 84 * s
    Row {
        id: hhead
        anchors.top: header.bottom
        anchors.left: parent.left
        anchors.leftMargin: win.pad + win.rowX
        height: 28 * win.s
        visible: win.showHistory && VideoMerge.history.length > 0
        readonly property real nameW: win.width - 2 * win.pad - 2 * win.rowX - win.hDate - win.cDur - win.cSize - win.hMode - win.hState - win.hAct
        Cell { width: win.hDate; height: parent.height; text: "Date"; color: Ui.faintText }
        Cell { width: hhead.nameW; height: parent.height; text: "Vidéo fusionnée"; color: Ui.faintText }
        Cell { width: win.cDur; height: parent.height; text: "Durée"; color: Ui.faintText }
        Cell { width: win.cSize; height: parent.height; text: "Taille"; color: Ui.faintText }
        Cell { width: win.hMode; height: parent.height; text: "Mode"; color: Ui.faintText }
        Cell { width: win.hState; height: parent.height; text: "Fichier"; color: Ui.faintText }
        Cell { width: win.hAct; height: parent.height; text: ""; }
    }
    WinCard {
        id: histCard
        s: win.s
        anchors.top: hhead.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: win.pad
        anchors.rightMargin: win.pad
        height: Math.min((footer.visible ? footer.y : win.height) - histCard.y - win.pad * 0.6, hlist.contentHeight + (win.mat ? 16 : 0) * win.s)
        visible: win.showHistory && VideoMerge.history.length > 0
    ListView {
        id: hlist
        anchors.fill: parent
        anchors.margins: win.mat ? 8 * win.s : 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: VideoMerge.history

        delegate: Rectangle {
            id: hrow
            required property var modelData
            required property int index
            readonly property string fname: Fmt.baseName(modelData.out).replace(/\s*\n\s*/g, " ")
            readonly property string dir: modelData.out.substring(0, modelData.out.lastIndexOf("/"))
            width: hlist.width
            height: 62 * win.s
            radius: win.mat ? 16 * win.s : 0
            color: hArea.containsMouse ? (win.mat ? Ui.stateLayer(Theme.cream, true, false) : Qt.rgba(1, 1, 1, 0.06)) : "transparent"
            MouseArea { id: hArea; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }

            Row {
                anchors.left: parent.left
                anchors.leftMargin: win.ip
                height: parent.height
                Cell { width: win.hDate; height: parent.height; text: VideoMerge.fmtDate(hrow.modelData.date) }
                Column {
                    width: hhead.nameW
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3 * win.s
                    Cell { width: parent.width; rightPadding: 10 * win.s; text: hrow.fname; color: Theme.cream; elide: Text.ElideMiddle }
                    Cell {
                        width: parent.width
                        rightPadding: 10 * win.s
                        font.pixelSize: 10 * win.s
                        color: Ui.faintText
                        elide: Text.ElideRight
                        text: hrow.modelData.parts.length
                            ? hrow.modelData.parts.length + " morceaux : " + hrow.modelData.parts.join("  ·  ").replace(/\s*\n\s*/g, " ")
                            : "fusion faite avant l'historique · morceaux non enregistrés"
                    }
                    Cell {
                        width: parent.width
                        rightPadding: 10 * win.s
                        font.pixelSize: 10 * win.s
                        color: Ui.faintText
                        elide: Text.ElideMiddle
                        text: hrow.dir
                    }
                }
                Cell { width: win.cDur; height: parent.height; text: hrow.modelData.dur ? VideoMerge.fmtDur(hrow.modelData.dur) : "—" }
                Cell { width: win.cSize; height: parent.height; text: hrow.modelData.size ? VideoMerge.fmtSize(hrow.modelData.size) : "—" }
                Cell {
                    width: win.hMode
                    height: parent.height
                    text: hrow.modelData.mode === "copy" ? "Sans réencodage" : hrow.modelData.mode === "encode" ? "Réencodée" : "—"
                }
                Cell {
                    width: win.hState
                    height: parent.height
                    // Introuvable : déplacée, supprimée, ou disque débranché.
                    text: hrow.modelData.exists ? "Disponible" : "Introuvable"
                    color: hrow.modelData.exists ? Theme.stateGood : Ui.faintText
                }
                Row {
                    width: win.hAct
                    height: parent.height
                    layoutDirection: Qt.RightToLeft
                    spacing: 2 * win.s
                    IconBtn { anchors.verticalCenter: parent.verticalCenter; free: true; icon: "close"; danger: true; onClicked: VideoMerge.forget(hrow.modelData.out) }
                    IconBtn {
                        anchors.verticalCenter: parent.verticalCenter; free: true; icon: "folder"
                        onClicked: VideoMerge.show(hrow.modelData.out)
                    }
                    IconBtn {
                        anchors.verticalCenter: parent.verticalCenter; free: true; icon: "play"; dim: !hrow.modelData.exists
                        onClicked: Quickshell.execDetached(["xdg-open", hrow.modelData.out])
                    }
                }
            }
            Rectangle {
                visible: !win.mat && hrow.index < VideoMerge.history.length - 1
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: win.ip
                height: 1
                color: Qt.alpha(Theme.cream, 0.13)
            }
        }
    }
    }
    Column {
        anchors.centerIn: hhead
        visible: win.showHistory && VideoMerge.history.length === 0
        spacing: 8 * win.s
        GlyphIcon { anchors.horizontalCenter: parent.horizontalCenter; width: 30 * win.s; height: 30 * win.s; name: "clock"; color: Theme.iconDim; stroke: 1.5 }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: "Aucune fusion enregistrée"
            color: Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 12 * win.s
        }
    }

    // ── État vide
    WinCard {
        s: win.s
        anchors.top: header.bottom
        anchors.bottom: queueBox.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: win.pad
        visible: VideoMerge.files.length === 0 && !win.showHistory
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
                name: "video"
                color: drop.containsDrag ? Theme.vermLit : Theme.iconDim
                stroke: 1.5
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: drop.containsDrag ? "Lâche pour ajouter"
                    : VideoMerge.running ? "Prépare la fusion suivante" : "Glisse tes vidéos ici"
                color: Theme.cream
                font.family: Theme.fontUi
                font.pixelSize: 14 * win.s
                font.weight: Font.DemiBold
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: VideoMerge.running ? "glisse ses vidéos ici, puis Entrée : elle attendra son tour dans la file"
                    : "depuis Thunar, ou avec +  (Ctrl + O)"
                color: Ui.faintText
                font.family: Theme.fontUi
                font.pixelSize: 10.5 * win.s
                width: Math.min(implicitWidth, win.width - 4 * win.pad)
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }

    // ── File d'attente : fusions prêtes, lancées l'une après l'autre
    Item {
        id: queueBox
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: optBox.top
        readonly property bool shown: VideoMerge.queue.length > 0 && !win.showHistory
        height: shown ? 34 * win.s + Math.min(VideoMerge.queue.length, 3) * 44 * win.s : 0
        visible: shown
        Text {
            id: qTitle
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.top: parent.top
            height: 34 * win.s
            verticalAlignment: Text.AlignVCenter
            text: "File d'attente · " + VideoMerge.queue.length
                + (VideoMerge.running ? "" : "  —  en pause : ▶ pour lancer")
            color: win.mat ? Ui.faintText : Theme.cream
            font.family: Theme.fontUi
            font.pixelSize: (win.mat ? 10 : 12.5) * win.s
            font.weight: win.mat ? Font.DemiBold : Font.Medium
            font.letterSpacing: (win.mat ? 1.2 : 0) * win.s
        }
        ListView {
            anchors.top: qTitle.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: VideoMerge.queue
            delegate: Rectangle {
                id: qrow
                required property var modelData
                required property int index
                width: ListView.view.width
                height: 44 * win.s
                color: qArea.containsMouse ? (win.mat ? Ui.stateLayer(Theme.cream, true, false) : Qt.rgba(1, 1, 1, 0.06)) : "transparent"
                MouseArea { id: qArea; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.NoButton }
                Cell {
                    id: qNum
                    anchors.left: parent.left
                    anchors.leftMargin: win.pad
                    width: win.cNum
                    height: parent.height
                    text: (qrow.index + 1) + "."
                    color: Theme.cream
                    font.weight: Font.DemiBold
                }
                Column {
                    anchors.left: qNum.right
                    anchors.right: qAct.left
                    anchors.rightMargin: 10 * win.s
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2 * win.s
                    Cell {
                        width: parent.width
                        text: Fmt.baseName(qrow.modelData.out)
                        color: Theme.cream
                        elide: Text.ElideMiddle
                    }
                    Cell {
                        width: parent.width
                        font.pixelSize: 10 * win.s
                        color: Ui.faintText
                        text: qrow.modelData.files.length + " vidéos · " + VideoMerge.fmtDur(qrow.modelData.dur)
                            + " · " + (qrow.modelData.mode === "copy" ? "sans réencodage" : "réencodage")
                            + "  —  " + qrow.modelData.files.map(Fmt.baseName).join("  ·  ")
                    }
                }
                RowActions {
                    id: qAct
                    anchors.right: parent.right
                    anchors.rightMargin: win.pad
                    height: parent.height
                    width: win.cAct
                    index: qrow.index
                    count: VideoMerge.queue.length
                    onMoveUp: VideoMerge.moveQueued(qrow.index, -1)
                    onMoveDown: VideoMerge.moveQueued(qrow.index, 1)
                    onRemoved: VideoMerge.unqueue(qrow.index)
                }
            }
        }
    }

    // ── Options (22/12/2026) : dossier de sortie au choix, originaux à la corbeille après une fusion vérifiée
    Item {
        id: optBox
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: footer.top
        readonly property bool shown: !win.showHistory && VideoMerge.files.length > 0
        height: shown ? 40 * win.s : 0
        visible: shown
        Row {
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * win.s
            GlyphIcon { anchors.verticalCenter: parent.verticalCenter; width: 14 * win.s; height: 14 * win.s; name: "folder"; color: Theme.iconDim; stroke: 1.7 }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, optBox.width * 0.4)
                elide: Text.ElideMiddle
                text: VideoMerge.outDir.replace(Quickshell.env("HOME"), "~")
                color: Theme.subtle
                font.family: Theme.fontUi
                font.pixelSize: 11 * win.s
            }
            Btn { anchors.verticalCenter: parent.verticalCenter; width: 26 * win.s; height: 26 * win.s; tip: "Changer le dossier de sortie"; tipAt: "above"; icon: "pencil"; onClicked: win.chooseDest() }
            Btn { anchors.verticalCenter: parent.verticalCenter; width: 26 * win.s; height: 26 * win.s; visible: Flags.mergeOutDir.length > 0; tip: "Revenir à ~/Téléchargements/Vidéo fusion"; tipAt: "above"; icon: "undo"; onClicked: Flags.mergeOutDir = "" }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10 * win.s
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Originaux à la corbeille"
                color: Theme.subtle
                font.family: Theme.fontUi
                font.pixelSize: 11 * win.s
            }
            LinkToggle {
                anchors.verticalCenter: parent.verticalCenter
                s: win.s
                on: Flags.mergeTrashSources
                onToggled: Flags.mergeTrashSources = !Flags.mergeTrashSources
            }
        }
    }

    // ── Pied : mode, nom de sortie, progression, Fusionner
    Rectangle {
        id: footer
        // Vide : pas de pied (ni nom grisé, ni bouton). Historique : pied caché, sauf pour suivre une fusion en cours.
        readonly property bool on: (!win.showHistory || VideoMerge.running)
            && (VideoMerge.files.length > 0 || done || VideoMerge.running || VideoMerge.queue.length > 0 || VideoMerge.error.length > 0)
        visible: height > 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: on ? (win.mat ? 104 : 100) * win.s : 0
        Behavior on height { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
        color: Theme.sheen
        Rectangle { visible: !Ui.flat; anchors.top: parent.top; width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }

        readonly property bool done: VideoMerge.lastOut.length > 0 && !VideoMerge.running && VideoMerge.files.length === 0

        // Ligne 1 : message (mode / erreur / terminé) — à gauche ; progression — à droite
        Text {
            id: modeText
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.top: parent.top
            anchors.topMargin: 14 * win.s
            width: VideoMerge.running ? parent.width * 0.55 : parent.width - 2 * win.pad
            elide: Text.ElideRight
            text: VideoMerge.error.length ? VideoMerge.error
                : footer.done ? "✓ Terminé · " + Fmt.baseName(VideoMerge.lastOut)
                : VideoMerge.running ? (VideoMerge.phase === "final" ? "Finalisation…" : VideoMerge.mode === "encode" ? "Réencodage…" : "Fusion sans réencodage…")
                    + (VideoMerge.job ? " " + Fmt.baseName(VideoMerge.job.out) : "")
                : VideoMerge.files.length === 0 && VideoMerge.queue.length ? "File en pause · ▶ pour lancer la fusion suivante"
                : VideoMerge.files.length < 2 ? "Ajoute au moins deux vidéos"
                : !VideoMerge.allOk ? "Une vidéo est illisible : retire-la ou attends la fin de son téléchargement"
                : VideoMerge.canCopy ? "Même format : fusion sans réencodage, sans perte"
                : "Formats différents : réencodage H.264, environ " + VideoMerge.fmtDur(VideoMerge.totalDur / 1.8)
            color: VideoMerge.error.length || (!VideoMerge.allOk && VideoMerge.files.length) ? Theme.stateBad
                : footer.done ? Theme.stateGood : Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 11 * win.s
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: modeText.verticalCenter
            visible: VideoMerge.running
            text: VideoMerge.phase === "final" ? "presque fini"
                : VideoMerge.pct + " %" + (VideoMerge.eta >= 0 ? " · " + VideoMerge.fmtDur(VideoMerge.eta) + " restant" : "")
                  + (VideoMerge.speed > 0 ? " · ×" + VideoMerge.speed.toFixed(1).replace(".", ",") : "")
            color: Theme.cream
            font.family: Theme.fontUi
            font.pixelSize: 11 * win.s
            font.features: { "tnum": 1 }
        }

        // Barre de progression (fine, sous la ligne 1)
        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: win.pad
            anchors.rightMargin: win.pad
            anchors.top: modeText.bottom
            anchors.topMargin: 8 * win.s
            height: 3 * win.s
            radius: 1.5 * win.s
            color: Theme.threadBg
            visible: VideoMerge.running
            BarFill {
                width: parent.width * Math.min(1, VideoMerge.pct / 100)
                height: parent.height
                radius: parent.radius
                Behavior on width { NumberAnimation { duration: Motion.standard } }
            }
        }

        // Ligne 2 : nom du fichier de sortie + bouton
        Row {
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 14 * win.s
            spacing: 10 * win.s

            Text {
                visible: win.tier > 0
                anchors.verticalCenter: parent.verticalCenter
                text: footer.done ? "Renommer" : "Nom du fichier"
                color: Ui.faintText
                font.family: Theme.fontUi
                font.pixelSize: 10.5 * win.s
            }
            WinField {
                s: win.s
                focused: nameField.activeFocus
                anchors.verticalCenter: parent.verticalCenter
                width: footer.width - 2 * win.pad - (win.tier > 0 ? 100 * win.s : 0) - actionBtn.width - 20 * win.s - (footer.done || cancelBtn.visible ? win.btnStep : 0)
                opacity: VideoMerge.files.length || footer.done ? 1 : 0.45
                TextInput {
                    id: nameField
                    anchors.left: parent.left
                    anchors.right: extText.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 14 * win.s
                    anchors.rightMargin: 6 * win.s
                    clip: true
                    enabled: VideoMerge.files.length > 0 || footer.done
                    color: Theme.cream
                    selectByMouse: true
                    selectionColor: Qt.alpha(Theme.vermLit, 0.4)
                    font.family: Theme.fontUi
                    font.pixelSize: 11.5 * win.s
                    text: footer.done
                        ? Fmt.baseName(VideoMerge.lastOut).replace(/\.[^.]+$/, "")
                        : (VideoMerge.customName.length ? VideoMerge.customName : VideoMerge.defaultName)
                    onTextEdited: if (!footer.done) VideoMerge.customName = text
                    // Taper casse la liaison de « text » : on la remet à jour à la main
                    // quand la liste, le nom par défaut ou la fin de fusion changent.
                    function sync() {
                        if (activeFocus && !footer.done) return;
                        text = footer.done
                            ? Fmt.baseName(VideoMerge.lastOut).replace(/\.[^.]+$/, "")
                            : (VideoMerge.customName.length ? VideoMerge.customName : VideoMerge.defaultName);
                    }
                    Connections {
                        target: VideoMerge
                        function onDefaultNameChanged() { nameField.sync(); }
                        function onCustomNameChanged() { nameField.sync(); }
                        function onLastOutChanged() { nameField.sync(); }
                        function onFilesChanged() { nameField.sync(); }
                    }
                    Keys.onReturnPressed: win.act()
                    Keys.onEnterPressed: win.act()
                }
                Text {
                    id: extText
                    anchors.right: parent.right
                    anchors.rightMargin: 14 * win.s
                    anchors.verticalCenter: parent.verticalCenter
                    text: footer.done ? (VideoMerge.lastOut.match(/\.[^./]+$/) || [""])[0] : VideoMerge.outExt
                    color: Ui.faintText
                    font.family: Theme.fontUi
                    font.pixelSize: 11 * win.s
                }
            }
            Btn {
                visible: footer.done
                anchors.verticalCenter: parent.verticalCenter
                tipAt: "above"
                tip: "Afficher dans le dossier"
                keys: "Ctrl + D"
                icon: "folder"
                onClicked: VideoMerge.show(VideoMerge.lastOut)
            }
            // Une fusion tourne et une autre se prépare : Annuler à part.
            Btn {
                id: cancelBtn
                visible: VideoMerge.running && VideoMerge.files.length > 0
                anchors.verticalCenter: parent.verticalCenter
                tipAt: "above"
                tip: "Annuler la fusion en cours"
                keys: "Échap deux fois"
                icon: "close"
                danger: true
                onClicked: VideoMerge.cancel()
            }
            WinPrimary {
                id: actionBtn
                s: win.s
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool cancelMode: VideoMerge.running && VideoMerge.files.length === 0
                readonly property bool resume: !VideoMerge.running && !footer.done && VideoMerge.files.length === 0 && VideoMerge.queue.length > 0
                text: cancelMode ? "Annuler"
                    : VideoMerge.running ? "Ajouter à la file"
                    : footer.done ? "Renommer"
                    : resume ? "Lancer la file" : "Fusionner"
                tip: cancelMode ? "Annuler la fusion"
                    : VideoMerge.running ? "La fusion démarrera quand la précédente sera finie"
                    : resume ? "Lancer la file d'attente" : ""
                keys: cancelMode ? "Échap deux fois" : "Entrée"
                icon: cancelMode ? "close" : VideoMerge.running ? "plus" : footer.done ? "pencil" : resume ? "play" : "merge"
                danger: cancelMode
                dim: !cancelMode && !footer.done && !resume && !VideoMerge.canQueue
                onClicked: cancelMode ? VideoMerge.cancel() : win.act()
            }
        }
        Text {
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 2 * win.s
            visible: VideoMerge.renameError.length > 0
            text: VideoMerge.renameError
            color: Theme.stateBad
            font.family: Theme.fontUi
            font.pixelSize: 10 * win.s
        }
    }

    // ── Glisser-déposer sur toute la fenêtre
    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: (d) => { if (d.hasUrls) { VideoMerge.add(d.urls); win.showHistory = false; } }
    }
    Rectangle {
        anchors.fill: parent
        visible: drop.containsDrag && VideoMerge.files.length > 0
        color: Qt.alpha(Theme.vermLit, 0.06)
        border.width: 2
        border.color: Qt.alpha(Theme.vermLit, 0.6)
    }
}
