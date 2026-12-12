import QtQuick
import Quickshell
import "../Singletons"
import "../lib/format.js" as Fmt

/**
 * Bulle téléchargement (Downloads).
 * En cours, repliée : flèche qui descend + nom + « 45 % · 2 min » (ou taille
 * reçue · débit quand la taille totale est inconnue, Firefox) ; « N
 * téléchargements » s'il y en a plusieurs.
 * Au survol : la liste de tous les téléchargements — nom, temps restant,
 * « 1,2 / 3,4 Go · 5,1 Mo/s » et une fine barre de progression.
 * Terminé : coche verte + nom + Ouvrir / Dossier / Jellyfin (vidéo) /
 * Corbeille pendant quelques secondes.
 * Échec (annulé, réseau, disque plein…) : croix rouge + nom + raison.
 * Interrompu (plus de données depuis 20 s) : « Interrompu » en rouge.
 * Clic droit sur un téléchargement (liste dépliée) : Pause ou Reprendre,
 * Annuler, Ouvrir (à la fin), Dossier — Firefox via le module
 * firefox-island ; sinon seulement « Dossier ». Pictos repris de la bulle
 * « terminé » (chevron = ouvrir, boîte = dossier, croix = annuler).
 */
Capsule {
    id: db

    signal sendToJellyfin(string path)

    readonly property bool finished: !Downloads.busy && Downloads.done !== null
    readonly property bool failedNow: !Downloads.busy && !finished && Downloads.failed !== null
    /** Téléchargement en cours en échec / bloqué (ligne repliée, un seul). */
    readonly property bool curProblem: Downloads.active.length === 1 && Downloads.problem(cur)
    waveAnimated: false
    readonly property color problemColor: Theme.stateBad
    readonly property var cur: Downloads.busy ? Downloads.active[0] : null
    readonly property bool hovered: hh.hovered
    readonly property bool expanded: hovered && Downloads.busy
    readonly property real openW: 270 * s

    width: expanded ? Math.max(openW, head.implicitWidth + 18 * s) : head.implicitWidth + 18 * s
    height: expanded ? baseH + list.implicitHeight + 10 * s : baseH
    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    HoverHandler { id: hh; onHoveredChanged: Downloads.hovered = hovered }

    /** Téléchargement dont le menu du clic droit est ouvert (id ou nom). */
    property string menuFor: ""
    onExpandedChanged: if (!expanded) menuFor = ""
    function run(op, d) {
        Downloads.act(op, d);
        menuFor = "";
    }

    function fmtEta(sec) { return Fmt.fmtEta(sec); }
    /** Durée écoulée depuis le début observé : « 3 min », « 1 h 05 » (rien de connu sur la taille : on montre le réel). */
    function fmtSince(epoch) {
        var sec = Math.max(0, Math.round(Date.now() / 1000 - epoch));
        if (sec < 60) return sec + " s";
        if (sec < 3600) return Math.round(sec / 60) + " min";
        return Math.floor(sec / 3600) + " h " + ("0" + Math.round((sec % 3600) / 60)).slice(-2);
    }
    function pct(d) { return d.total > 0 ? Math.min(100, Math.floor(d.bytes / d.total * 100)) : -1; }
    /** Résumé court d'un téléchargement pour la ligne repliée. */
    function shortInfo(d) {
        if (!d) return "";
        if (d.paused) return "En pause" + (d.total > 0 ? " · " + pct(d) + " %" : "");
        if (d.total > 0)
            return pct(d) + " %" + (d.eta >= 0 ? " · " + fmtEta(d.eta) : "");
        return Downloads.fmtBytes(d.bytes) + (d.bps > 0 ? " · " + Downloads.fmtRate(d.bps) : "");
    }

    component IconBtn: Item {
        id: ib
        property string icon: ""
        property string tip: ""
        property bool danger: false
        signal clicked()
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: 16 * db.s
        height: 16 * db.s
        GlyphIcon {
            anchors.centerIn: parent
            width: 12 * db.s
            height: 12 * db.s
            name: ib.icon
            color: ibArea.containsMouse ? (ib.danger ? Theme.stateBad : Theme.cream) : Theme.iconDim
            stroke: 1.9
        }
        Tooltip {
            s: db.s
            placement: "below"
            title: ib.tip
            show: ibArea.containsMouse && ib.tip.length > 0
        }
        MouseArea {
            id: ibArea
            anchors.fill: parent
            anchors.margins: -4 * db.s
            enabled: db.shown
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ib.clicked()
        }
    }

    component MenuBtn: Rectangle {
        id: mb
        property string icon: ""
        property string label: ""
        property bool danger: false
        signal clicked()
        width: mbRow.implicitWidth + 12 * db.s
        height: 18 * db.s
        radius: height / 2
        color: mbArea.containsMouse ? Theme.cardBot : "transparent"
        border.width: Ui.flat ? 0 : 1
        border.color: Theme.hair
        Row {
            id: mbRow
            anchors.centerIn: parent
            spacing: 4 * db.s
            GlyphIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: 9 * db.s
                height: 9 * db.s
                name: mb.icon
                color: mb.danger && mbArea.containsMouse ? Theme.stateBad : Theme.cream
                stroke: 2
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: mb.label
                color: mb.danger && mbArea.containsMouse ? Theme.stateBad : Theme.cream
                font.family: Theme.font
                font.pixelSize: 9.5 * db.s
            }
        }
        MouseArea {
            id: mbArea
            anchors.fill: parent
            enabled: db.shown
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mb.clicked()
        }
    }

    // ── Ligne repliée
    Row {
        id: head
        x: 9 * db.s
        height: db.baseH
        spacing: 7 * db.s

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 12 * db.s
            height: 14 * db.s
            clip: true
            GlyphIcon {
                visible: !db.finished && !db.failedNow && !db.curProblem
                width: 12 * db.s
                height: 12 * db.s
                name: "download"
                color: Theme.vermLit
                stroke: 2
                // Icône fixe : plus de va-et-vient (demande du 31/10/2026).
            }
            GlyphIcon {
                visible: db.failedNow || db.curProblem
                anchors.centerIn: parent
                width: 12 * db.s
                height: 12 * db.s
                name: "close"
                color: db.failedNow ? Theme.stateBad : db.problemColor
                stroke: 2.2
            }
            GlyphIcon {
                visible: db.finished
                anchors.centerIn: parent
                width: 12 * db.s
                height: 12 * db.s
                name: "check"
                color: Theme.stateGood
                stroke: 2.2
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 160 * db.s)
            elide: Text.ElideMiddle
            text: db.finished ? Downloads.done.name
                : db.failedNow ? Downloads.failed.name
                : Downloads.active.length > 1 ? Downloads.active.length + " téléchargements"
                : (db.cur ? db.cur.name : "")
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * db.s
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: text.length > 0
            text: db.finished ? Downloads.fmtBytes(Downloads.done.bytes)
                : db.failedNow ? Downloads.failed.reason
                : db.curProblem ? Downloads.problemText(db.cur)
                : Downloads.active.length === 1 ? db.shortInfo(db.cur)
                : Downloads.stuck > 0 ? Downloads.stuck + (Downloads.stuck > 1 ? " interrompus" : " interrompu")
                : ""
            color: db.failedNow ? Theme.stateBad : db.curProblem ? db.problemColor
                : (Downloads.active.length > 1 && Downloads.stuck > 0) ? Theme.stateBad : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * db.s
            font.features: { "tnum": 1 }
        }

        Rectangle { visible: db.finished; anchors.verticalCenter: parent.verticalCenter; width: 1; height: 12 * db.s; color: Ui.flat ? "transparent" : Theme.hair }
        IconBtn { visible: db.finished; icon: "chevron-right"; tip: "Ouvrir"; onClicked: Downloads.openFile() }
        IconBtn { visible: db.finished; icon: "inbox"; tip: "Dossier"; onClicked: Downloads.openFolder() }
        IconBtn {
            visible: db.finished && Downloads.doneIsVideo
            icon: "tv"
            tip: "Envoyer à Jellyfin"
            onClicked: { db.sendToJellyfin(Downloads.done.path); Downloads.dismiss(); }
        }
        IconBtn { visible: db.finished; icon: "trash"; tip: "Corbeille"; danger: true; onClicked: Downloads.trash() }
        Rectangle { visible: db.failedNow; anchors.verticalCenter: parent.verticalCenter; width: 1; height: 12 * db.s; color: Ui.flat ? "transparent" : Theme.hair }
        IconBtn {
            visible: db.failedNow
            icon: "inbox"
            tip: "Dossier"
            onClicked: { Quickshell.execDetached(["thunar", Quickshell.env("HOME") + "/Téléchargements"]); Downloads.dismiss(); }
        }
        // Croix discrète : au survol, ferme la bulle à la main (même d'un téléchargement bloqué).
        IconBtn {
            visible: db.hovered || db.finished || db.failedNow
            icon: "close"
            tip: "Fermer"
            opacity: db.hovered ? 0.85 : 0.6
            onClicked: Downloads.ignoreAll()
        }
    }

    // ── Liste au survol
    Column {
        id: list
        y: db.baseH
        x: 12 * db.s
        width: db.width - 24 * db.s
        spacing: 8 * db.s
        visible: opacity > 0.01
        opacity: db.expanded ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Rectangle { width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }

        Repeater {
            model: Downloads.active
            delegate: Item {
                id: dl
                required property var modelData
                readonly property string key: modelData.id || modelData.name
                readonly property bool menuOpen: db.menuFor === key
                width: list.width
                height: dlCol.implicitHeight

                Column {
                    id: dlCol
                    width: parent.width
                    spacing: 3 * db.s
                    Item {
                        width: parent.width
                        height: Math.max(dlName.implicitHeight, 16 * db.s)
                        Text {
                            id: dlName
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - dlEta.implicitWidth - 8 * db.s
                            elide: Text.ElideMiddle
                            text: dl.modelData.name
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 10.5 * db.s
                            font.weight: Font.DemiBold
                        }
                        Text {
                            id: dlEta
                            anchors.right: parent.right
                            anchors.baseline: dlName.baseline
                            text: dl.modelData.failed ? "Échec" : dl.modelData.stalled ? "Interrompu"
                                : dl.modelData.paused ? "En pause"
                                : dl.modelData.eta >= 0 ? db.fmtEta(dl.modelData.eta) + " restant"
                                : (dl.modelData.total > 0 ? db.pct(dl.modelData) + " %"
                                   : (dl.modelData.since > 0 ? "depuis " + db.fmtSince(dl.modelData.since) : "taille inconnue"))
                            color: Downloads.problem(dl.modelData) ? Theme.stateBad : Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 10 * db.s
                            font.features: { "tnum": 1 }
                        }
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: Downloads.problem(dl.modelData) ? Downloads.problemText(dl.modelData)
                            : Downloads.fmtBytes(dl.modelData.bytes)
                            + (dl.modelData.total > 0 ? " / " + Downloads.fmtBytes(dl.modelData.total) : "")
                            + (dl.modelData.bps > 0 ? " · " + Downloads.fmtRate(dl.modelData.bps) : "")
                            + (dl.modelData.launch ? " · s'ouvrira à la fin" : "")
                        color: Downloads.problem(dl.modelData) ? Theme.stateBad : Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 9.5 * db.s
                        font.features: { "tnum": 1 }
                    }
                    // Style Material : barre en onde ; sinon la fine barre droite.
                    WavyBar {
                        visible: Ui.material && dl.modelData.total > 0
                        width: parent.width
                        height: 10 * db.s
                        s: db.s
                        value: Math.min(1, dl.modelData.bytes / Math.max(1, dl.modelData.total))
                        fill: Downloads.problem(dl.modelData) ? Theme.stateBad
                            : dl.modelData.paused ? Theme.subtle : Theme.vermLit
                        flowing: !dl.modelData.paused && !Downloads.problem(dl.modelData)
                        animated: false
                    }
                    Rectangle {
                        visible: !Ui.material && dl.modelData.total > 0
                        width: parent.width
                        height: 3 * db.s
                        radius: height / 2
                        color: Theme.cardBot
                        Rectangle {
                            width: parent.width * Math.min(1, dl.modelData.bytes / Math.max(1, dl.modelData.total))
                            height: parent.height
                            radius: parent.radius
                            color: Downloads.problem(dl.modelData) ? Theme.stateBad
                                : dl.modelData.paused ? Theme.subtle : Theme.vermLit
                            Behavior on width { NumberAnimation { duration: Motion.standard } }
                        }
                    }
                    // Menu du clic droit : Pause ou Reprendre, Annuler, Ouvrir
                    Flow {
                        visible: dl.menuOpen
                        width: parent.width
                        spacing: 4 * db.s
                        topPadding: 2 * db.s
                        MenuBtn {
                            visible: !!dl.modelData.ctl && !dl.modelData.paused && !dl.modelData.failed && !!dl.modelData.canPause
                            icon: "pause-s"; label: "Pause"
                            onClicked: db.run("pause", dl.modelData)
                        }
                        MenuBtn {
                            visible: !!dl.modelData.ctl && (!!dl.modelData.paused || !!dl.modelData.failed)
                            icon: "play-s"; label: "Reprendre"
                            onClicked: db.run("resume", dl.modelData)
                        }
                        MenuBtn {
                            visible: !!dl.modelData.ctl
                            icon: "close"; label: "Annuler"; danger: true
                            onClicked: db.run("cancel", dl.modelData)
                        }
                        MenuBtn {
                            visible: !!dl.modelData.ctl
                            icon: "chevron-right"
                            label: dl.modelData.launch ? "Ne pas ouvrir" : "Ouvrir"
                            onClicked: db.run("open", dl.modelData)
                        }
                        MenuBtn {
                            icon: "inbox"; label: "Dossier"
                            onClicked: db.run("folder", dl.modelData)
                        }
                    }
                }
                // Clic droit : ouvre / ferme le menu (le clic gauche passe aux boutons).
                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.RightButton
                    enabled: db.shown
                    onClicked: db.menuFor = dl.menuOpen ? "" : dl.key
                }
            }
        }
    }
}
