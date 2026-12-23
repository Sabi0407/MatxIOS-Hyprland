import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

Item {
    id: rf
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property var clockSrc: null
    /** Quelque chose joue (lecteur multimédia, sinon Jellyfin) : pochette et barres autour de l'heure. */
    readonly property bool mediaOn: Players.has ? Players.playing : (JellyNow.active && !JellyNow.paused)
    property alias agendaTagItem: agendaTag
    property alias hiddenTagItem: hiddenTag
    property alias restKanjiItem: restKanji
    property alias restRowItem: restRow
    property alias specialTagItem: specialTag
    property alias stripArtItem: stripArt
    property alias stripBatItem: stripBat
    property alias stripDotsItem: stripDots
    property alias stripEtaItem: stripEta
    property alias stripFaceItem: stripFace
    property alias stripRecTimeItem: stripRecTime
    property alias stripSigItem: stripSig
    property alias stripKeyItem: stripKey
    property alias stripTimeItem: stripTime
    property alias stripTrayItem: stripTray
    property alias stripWsItem: stripWs
    property alias taskTagItem: taskTag
    anchors.fill: parent
    // Le contenu suit la forme : la porte se ferme vite dès qu'une carte s'ouvre, puis l'opacité colle à la taille de la
    // pilule (aucun fondu propre qui traînerait derrière elle).
    property real gate: (host.swallowing || host.expanded || host.dragActive || host.mode === "toast" || host.mode === "auth" || host.mode === "clip" || host.mode === "usbunlock" || host.mode === "archmenu" || host.mode === "keyring" || host.mode === "powercount" || host.mode === "wipeconfirm" || host.mode === "battalert" || host.mode === "jellychoose" || host.mode === "recrename" || host.mode === "quickChoose" || host.mode === "quickCount") ? 0 : 1
    Behavior on gate { NumberAnimation { duration: Motion.ms(90) } }
    opacity: (host.osdOverBody ? 0 : gate) * Math.pow(host.morphCloseness, 1.5)
    visible: opacity > 0.01

    /**
     * Strip face: one compact pill of status hanging from the top edge. A
     * live cava spark leads, then the red recording chip, and finally
     * weekday, time, workspace, layout and battery. The visualizer folds
     * away as the width budget tightens; the row is centred so the pill
     * hugs the screen top like a notch. Width is host.stripFaceW, not the
     * row's implicit width.
     *
     * The active-workspace number is served by the hover `ws` instance
     * (Phase 4 dedupe): it is always alive, so the number is current the
     * moment this mode is shown, and its `enabled: hover.live` only gates
     * the dot MouseAreas, never its hyprctl watcher.
     */
    Row {
        id: stripFace
        visible: host.faceFree && host.stripBar
        anchors.centerIn: parent
        spacing: host.stripGap

        /** Durée commune (ScreenRec.elapsed, figée pendant la pause). */
        readonly property int recSecs: ScreenRec.elapsed
        readonly property string recTime: {
            const m = Math.floor(recSecs / 60);
            const s = recSecs % 60;
            return (m < 10 ? "0" + m : "" + m) + ":" + (s < 10 ? "0" + s : "" + s);
        }

        Rectangle {
            id: stripArt
            anchors.verticalCenter: parent.verticalCenter
            visible: host.stripMedia
            width: host.stripArtW
            height: host.stripArtW
            radius: 5 * host.s
            color: Theme.tileBg
            clip: true
            // Logo de l'appli (jellyfin, youtube, mpv, telegram…) : plus lisible qu'une pochette minuscule.
            GlyphIcon {
                anchors.centerIn: parent
                forceMaterial: true
                visible: host.stripBrand !== ""
                width: parent.width - 6 * host.s
                height: parent.height - 6 * host.s
                name: host.stripBrand
                color: host.stripBrandColor
                stroke: 1.8
            }
            Image {
                id: stripArtImg
                anchors.fill: parent
                source: Players.has ? Players.artUrl : JellyNow.art
                sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: status === Image.Ready && host.stripBrand === ""
            }
            /** Pas de pochette : l'icône de l'appli qui joue la remplace. */
            Image {
                id: stripArtIcon
                anchors.centerIn: parent
                width: parent.width - 8 * host.s
                height: parent.height - 8 * host.s
                source: Players.appIconFor(Players.active)
                sourceSize: Qt.size(Math.ceil(width * 2), Math.ceil(height * 2))
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                visible: host.stripBrand === "" && stripArtImg.status !== Image.Ready && status === Image.Ready
            }
            // Clic sur le logo : ouvre la carte lecture (le TapHandler du pill s'en charge, pour ne pas la basculer deux fois).
            HoverHandler { cursorShape: Qt.PointingHandCursor }
        }


        Row {
            id: stripRec
            anchors.verticalCenter: parent.verticalCenter
            visible: ScreenRec.recording
            spacing: 6 * host.s

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 9 * host.s
                height: 9 * host.s
                radius: width / 2
                color: Theme.verm
            }

            Text {
                id: stripRecTime
                anchors.verticalCenter: parent.verticalCenter
                text: stripFace.recTime
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11.5 * host.s
                font.weight: Font.DemiBold
                font.features: ({ "tnum": 1 })
            }
        }

        RollText {
            id: stripTime
            anchors.verticalCenter: parent.verticalCenter
            text: rf.clockSrc.hhmm
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 17 * host.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        /** La clé attend un toucher : icône qui pulse comme sa LED. */
        Row {
            id: stripKey
            visible: YubiTouch.waiting
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6 * host.s
            GlyphIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * host.s
                height: width
                name: "key"
                color: Theme.stateGood
                stroke: 2
                SequentialAnimation on opacity {
                    running: stripKey.visible && !Flags.reduceMotion
                    loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.25; duration: 500 }
                    NumberAnimation { from: 0.25; to: 1; duration: 500 }
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Touche ta clé"
                color: Theme.stateGood
                font.family: Theme.font
                font.pixelSize: 11 * host.s
                font.weight: Font.DemiBold
            }
        }
        /** Transfert en cours : nom, pourcentage et minutes restantes, discret, juste après l'heure (Réglages › Apparence › « Transferts dans l'île »). */
        Text {
            id: stripEta
            visible: Flags.xferIsland && Activity.count > 0
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 190 * host.s)
            elide: Text.ElideRight
            text: Activity.line
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * host.s
            font.weight: Font.Medium
            font.features: { "tnum": 1 }
        }
        /** Espace actif en simple chiffre, comme la Bande de ukishima (pas les repères de l'île). */
        Workspaces {
            id: stripWs
            visible: !host.stripMin
            anchors.verticalCenter: parent.verticalCenter
            width: implicitWidth
            screenName: host.screenName
            s: host.s * 0.85
            enabled: false
        }
        SignalBars {
            id: stripSig
            visible: !host.stripMin
            anchors.verticalCenter: parent.verticalCenter
            s: host.s
            level: host.wifiLevel
            on: host.wifiOn && host.wifiActive !== null
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: host.requestSurface("wifi") }
        }
        Row {
            id: stripBat
            visible: !host.stripMin && Battery.present
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4 * host.s
            BatteryGlyph {
                s: host.s
                anchors.verticalCenter: parent.verticalCenter
            }
        }
        PrivacyDots {
            id: stripDots
            s: host.s
            visible: any
            anchors.verticalCenter: parent.verticalCenter
        }
        HiddenTray {
            id: stripTray
            visible: Flags.hiddenTray && count > 0
            anchors.verticalCenter: parent.verticalCenter
            s: host.s
            compact: host.stripMin
        }
    }



    // Batterie (Complet) : fine ligne sur le bord bas, seulement en charge (vert) ou à 20 % et moins (rouge).
    ProgressLine {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3 * host.s
        width: parent.width - 36 * host.s
        s: host.s
        clip: true
        frac: host.v2 && host.faceFree && Battery.present && Battery.low ? Battery.frac : -1
        tint: Theme.stateBad
    }

    Row {
        id: restRow
        visible: !host.stripBar
        anchors.centerIn: parent
        spacing: 9 * host.s
        Item {
            id: restKanji
            visible: host.faceFree && host.face === "minimal"
            anchors.verticalCenter: parent.verticalCenter
            // Largeur/hauteur a 0 : le glyphe 時 et le visualiseur audio qui
            // vivaient ici ont ete retires (plus utilises), ne reste que ce
            // point d'ancrage pour wakePoint (plus bas), qui vise le centre
            // de restKanji pour que le halo Ame s'y condense au repos.
            width: 0
            height: 0
        }
        /** Plante de révision (StudyPlant) : pousse avec le mode cours, fane après 3 jours sans. */
        PlantGlyph {
            visible: host.faceFree && Flags.studyPlant && (host.face === "minimal" || host.v2)
            anchors.verticalCenter: parent.verticalCenter
            s: host.s * 1.05
        }
        RestCover {
            visible: host.faceFree && host.v2 && rf.mediaOn
            anchors.verticalCenter: parent.verticalCenter
            s: host.s
        }
        RollText {
            visible: host.faceFree && (host.face === "minimal" || host.v2)
            anchors.verticalCenter: parent.verticalCenter
            text: rf.clockSrc.hhmm
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 16 * host.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }

            /** Notifications non lues : petite pastille discrète juste après l'heure (secondes comprises), comme sur Android,
             *  dans la couleur de l'appli. Posée sur l'espacement de la ligne : n'élargit pas l'île. Absente en « Ne pas déranger ». */
            Rectangle {
                readonly property bool on: false   // pastille de notifications non lues retirée à la demande de l'utilisateur
                x: parent.width + 3 * host.s
                y: 2 * host.s
                width: 4 * host.s
                height: width
                radius: width / 2
                color: Notifs.unreadApps.length && Notifs.unreadApps[0].color ? Notifs.unreadApps[0].color : Theme.vermLit
                opacity: on ? 0.9 : 0
                scale: on ? 1 : 0.3
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
            }
        }
        /** Transfert en cours : nom, pourcentage et minutes restantes, discret, juste après l'heure (Réglages › Apparence › « Transferts dans l'île »). */
        PrivacyDots {
            s: host.s
            visible: host.faceFree && any && host.face !== "minimal"
            anchors.verticalCenter: parent.verticalCenter
        }
        HiddenTray {
            id: restTray
            visible: host.faceFree && Flags.hiddenTray && count > 0
            anchors.verticalCenter: parent.verticalCenter
            s: host.s
            compact: host.face === "minimal" || host.v2
        }
    }

    PrivacyDots {
        s: host.s * 0.8
        visible: !host.faceFree && any && host.face !== "minimal"
        anchors.right: parent.right
        anchors.rightMargin: 7 * host.s
        anchors.verticalCenter: parent.verticalCenter
    }

    // Scratchpad affiché (tous les modes, bande comprise) : avertissement
    // bien visible à la place de l'heure (témoin lumineux qui pulse + nom de l'appli), avec un
    // petit rebond à l'ouverture.
    // Rendez-vous imminent (Agenda.soon) : titre + temps restant à la place
    // de l'heure, barre qui se remplit jusqu'au début.
    Row {
        id: agendaTag
        visible: host.agendaShown
        anchors.centerIn: parent
        spacing: 6 * host.s
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 14 * host.s
            height: 14 * host.s
            name: "clock"
            color: Theme.vermLit
            stroke: 1.8
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 190 * host.s)
            elide: Text.ElideRight
            text: Agenda.soon ? Agenda.soon.text : ""
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 13 * host.s
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "· " + Agenda.soonLabel(Agenda.soon)
            color: Theme.vermLit
            font.family: Theme.font
            font.pixelSize: 12 * host.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }
    Rectangle {
        visible: host.agendaShown
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.leftMargin: 18 * host.s
        anchors.bottomMargin: 5 * host.s
        width: (parent.width - 36 * host.s) * (Agenda.soon ? Agenda.soon.progress : 0)
        height: 2 * host.s
        radius: 1 * host.s
        color: Qt.alpha(Theme.vermLit, 0.7)
        Behavior on width { NumberAnimation { duration: Motion.standard } }
    }

    // Fenêtre masquée avec Mod : même témoin que le scratchpad ouvert (point
    // qui pulse + texte à la place de l'heure), pendant 3 s — à l'instant du
    // masquage, et au retour sur son espace après plus de 10 min.
    Row {
        id: hiddenTag
        visible: host.hiddenTagShown
        anchors.centerIn: parent
        spacing: 7 * host.s
        onVisibleChanged: if (visible) hiddenPop.restart()
        SequentialAnimation {
            id: hiddenPop
            NumberAnimation { target: hiddenTag; property: "scale"; from: 0.8; to: 1.08; duration: Motion.fast; easing.type: Easing.OutCubic }
            NumberAnimation { target: hiddenTag; property: "scale"; to: 1; duration: Motion.fast; easing.type: Easing.InOutSine }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 7 * host.s
            height: width
            radius: width / 2
            color: Theme.vermLit
            SequentialAnimation on opacity {
                running: hiddenTag.visible
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 0.35; duration: Motion.ms(900); easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.35; to: 1; duration: Motion.ms(900); easing.type: Easing.InOutSine }
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: HiddenWindows.tagMain
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 14 * host.s
            font.weight: Font.DemiBold
        }
    }

    // Action du menu Arch : logo + étape en cours (barre indéterminée en bas), puis « terminé » / « échec » 6 s.
    Row {
        id: taskTag
        visible: host.taskTagShown
        anchors.centerIn: parent
        spacing: 8 * host.s
        onVisibleChanged: if (visible) taskPop.restart()
        SequentialAnimation {
            id: taskPop
            NumberAnimation { target: taskTag; property: "scale"; from: 0.8; to: 1.06; duration: Motion.fast; easing.type: Easing.OutCubic }
            NumberAnimation { target: taskTag; property: "scale"; to: 1; duration: Motion.fast; easing.type: Easing.InOutSine }
        }
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 16 * host.s; height: 16 * host.s
            name: ArchMenu.tagState === 2 ? "check" : (ArchMenu.tagState === 3 ? "alert" : ArchMenu.tagGlyph)
            color: ArchMenu.tagState === 2 ? Theme.stateGood : (ArchMenu.tagState === 3 ? Theme.stateBad : Theme.vermLit)
            stroke: 1.9
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: ArchMenu.tagText
            color: ArchMenu.tagState === 3 ? Theme.stateBad : Theme.cream
            font.family: Theme.font
            font.pixelSize: 13 * host.s
            font.weight: Font.DemiBold
        }
    }
    /** Avancement connu (synchro GitHub : dépôt i sur n) : même ligne que les transferts. */
    ProgressLine {
        visible: host.taskTagLine && ArchMenu.tagState === 1 && ArchMenu.tagFrac >= 0
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.leftMargin: 18 * host.s; anchors.rightMargin: 18 * host.s; anchors.bottomMargin: 4 * host.s
        s: host.s
        frac: ArchMenu.tagFrac
    }
    Item {
        visible: host.taskTagLine && ArchMenu.tagState === 1 && ArchMenu.tagFrac < 0
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        anchors.leftMargin: 18 * host.s; anchors.rightMargin: 18 * host.s; anchors.bottomMargin: 5 * host.s
        height: 2 * host.s
        clip: true
        Rectangle { anchors.fill: parent; radius: height / 2; color: Qt.alpha(Theme.vermLit, 0.22) }
        Rectangle {
            id: taskSeg
            width: parent.width * 0.3; height: parent.height; radius: height / 2
            color: Qt.alpha(Theme.vermLit, 0.85)
            SequentialAnimation on x {
                running: host.taskTagLine && ArchMenu.tagState === 1; loops: Animation.Infinite
                NumberAnimation { from: -taskSeg.width; to: taskSeg.parent.width; duration: 1100; easing.type: Easing.InOutCubic }
            }
        }
    }

    Row {
        id: specialTag
        visible: host.specialView !== "" && !host.hiddenTagShown
        anchors.centerIn: parent
        spacing: 7 * host.s
        onVisibleChanged: if (visible) specialPop.restart()
        SequentialAnimation {
            id: specialPop
            NumberAnimation { target: specialTag; property: "scale"; from: 0.8; to: 1.08; duration: Motion.fast; easing.type: Easing.OutCubic }
            NumberAnimation { target: specialTag; property: "scale"; to: 1; duration: Motion.fast; easing.type: Easing.InOutSine }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 7 * host.s
            height: width
            radius: width / 2
            color: Theme.vermLit
            SequentialAnimation on opacity {
                running: specialTag.visible
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 0.35; duration: Motion.ms(900); easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.35; to: 1; duration: Motion.ms(900); easing.type: Easing.InOutSine }
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: host.specialView
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 15 * host.s
            font.weight: Font.DemiBold
        }
    }
}

