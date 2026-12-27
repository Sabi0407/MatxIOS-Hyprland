import QtQuick
import Quickshell
import "../Singletons"

/**
 * Menu Arch dans l'île, au dessin de Super+Y : quatre cases (dotfiles, dépôt public, clé USB, mises à jour), chacune avec son état
 * (en cours : barre ; réussi : coche ; échec : alerte ; sauvegarde trop ancienne : point rouge), puis « Tout sauvegarder ».
 * « Mises à jour » ouvre son détail : Mettre à jour, Vérifier, Nettoyer.
 */
CardFrame {
    id: am

    width: 336 * s
    height: col.implicitHeight + 28 * s

    HoverHandler { onHoveredChanged: ArchMenu.hovered = hovered }

    /** Case d'une action : icône, nom, état. */
    component ArchTile: Case {
        id: at
        property string glyph: ""
        property string title: ""
        property string sub: ""
        property bool busy: false
        property bool bad: false
        property bool good: false
        /** Dernière sauvegarde trop ancienne : point rouge, état en rouge. */
        property bool stale: false
        property int badge: 0
        /** Second geste de la case, en haut à droite (vide = aucun). */
        property string link: ""
        signal linked()

        s: am.s
        width: (col.width - 8 * am.s) / 2
        height: 84 * am.s
        clickable: true

        GlyphIcon {
            x: 14 * am.s
            y: 13 * am.s
            width: 21 * am.s
            height: 21 * am.s
            name: at.glyph
            color: at.busy ? Theme.vermLit : Theme.cream
            stroke: 1.8
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 14 * am.s
            y: 13 * am.s
            height: 21 * am.s
            spacing: 7 * am.s

            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: at.link.length > 0 && !at.busy
                text: at.link
                color: linkArea.containsMouse ? Theme.cream : Theme.vermLit
                font.family: Theme.font
                font.pixelSize: 10 * am.s
                font.weight: Font.DemiBold
                MouseArea {
                    id: linkArea
                    anchors.fill: parent
                    anchors.margins: -5 * am.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { ArchMenu.touch(); at.linked(); }
                }
            }
            CountBadge {
                anchors.verticalCenter: parent.verticalCenter
                visible: count > 0 && !at.busy
                count: at.badge
                h: 17 * am.s
                px: 10 * am.s
                color: Theme.stateBad
                ink: "white"
            }
            GlyphIcon {
                anchors.verticalCenter: parent.verticalCenter
                visible: !at.busy && !at.stale && (at.good || at.bad)
                width: 14 * am.s
                height: 14 * am.s
                name: at.bad ? "alert" : "check"
                color: at.bad ? Theme.stateBad : Theme.stateGood
                stroke: 2.2
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: !at.busy && at.stale
                width: 8 * am.s
                height: width
                radius: width / 2
                color: Theme.stateBad
            }
        }
        Column {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14 * am.s
            anchors.rightMargin: 10 * am.s
            anchors.bottomMargin: 12 * am.s
            spacing: 2 * am.s

            Text {
                width: parent.width
                elide: Text.ElideRight
                text: at.title
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11.5 * am.s
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                elide: Text.ElideRight
                text: at.sub
                color: !at.busy && (at.bad || at.stale) ? Theme.stateBad : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * am.s
                font.weight: Font.Medium
            }
        }
        /** Durée inconnue : un trait qui passe, au pied de la case. */
        Item {
            id: track
            visible: at.busy
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 14 * am.s
            anchors.rightMargin: 14 * am.s
            anchors.bottomMargin: 5 * am.s
            height: 3 * am.s
            clip: true
            Rectangle { anchors.fill: parent; radius: height / 2; color: Ui.trackColor }
            Rectangle {
                id: seg
                width: track.width * 0.35
                height: track.height
                radius: height / 2
                color: Theme.vermLit
                SequentialAnimation on x {
                    running: at.busy
                    loops: Animation.Infinite
                    NumberAnimation { from: -seg.width; to: track.width; duration: 1100; easing.type: Easing.InOutCubic }
                }
            }
        }
    }

    /** Phrase centrée sous les cases, comme l'explication de Super+Y. */
    component Note: Text {
        width: parent ? parent.width : 0
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        color: Theme.subtle
        font.family: Theme.font
        font.pixelSize: 10.5 * am.s
        font.weight: Font.Medium
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 5 * am.s
        anchors.rightMargin: 5 * am.s
        anchors.topMargin: 15 * am.s
        spacing: 8 * am.s

        PageHead {
            s: am.s
            title: ArchMenu.view === "maj" ? "MISES À JOUR" : "SYSTÈME ET SAUVEGARDES"
            back: ArchMenu.view !== "menu"
            onBacked: { ArchMenu.view = "menu"; ArchMenu.touch(); }
        }

        // ── Menu
        Grid {
            visible: ArchMenu.view === "menu"
            columns: 2
            spacing: 8 * am.s

            ArchTile {
                glyph: "github"
                title: "dotfiles-hyprland"
                // Son propre dernier résultat (git-sync-prive.json) : une publication MatxIOS ne s'affiche pas ici.
                readonly property var etat: GitSync.lastPrive
                busy: GitSync.running && GitSync.repo !== GitSync.pubLabel
                stale: ArchMenu.gitStale
                bad: !busy && etat.ts > 0 && !etat.ok
                good: !busy && etat.ts > 0 && etat.ok
                sub: busy ? (GitSync.step || "Synchronisation…")
                    : etat.ts > 0 ? (etat.ok ? "" : "Échec · ") + ArchMenu.ago(etat.ts * 1000)
                    : "Perso, Cours, Dotfiles"
                onClicked: { ArchMenu.touch(); if (!GitSync.running) GitSync.sync([]); }
            }
            // Case à part : publier est un geste voulu, jamais dans « Tout sauvegarder ».
            // Export anonymisé + scan des dotfiles publics, puis un commit par fichier et l'envoi vers MatxIOS-Hyprland.
            ArchTile {
                glyph: "github"
                title: "MatxIOS"
                readonly property var etat: GitSync.lastPublic
                readonly property var pubInfo: GitSync.repos.find(function (r) { return r.key === "public"; }) || null
                busy: GitSync.running && GitSync.repo === GitSync.pubLabel
                bad: !busy && etat.ts > 0 && !etat.ok
                sub: busy ? (GitSync.step || "Publication…")
                    : bad ? "Échec · " + ArchMenu.ago(etat.ts * 1000)
                    : pubInfo && pubInfo.commits && pubInfo.commits.length > 0 ? "Publié " + pubInfo.commits[0].d : "Dépôt public"
                Component.onCompleted: GitSync.refresh()
                onClicked: { ArchMenu.touch(); if (!GitSync.running) GitSync.sync(["public"]); }
            }
            ArchTile {
                glyph: "usb"
                title: "Clé USB"
                link: "Backrest"
                busy: BackupUsb.running
                stale: ArchMenu.usbStale
                bad: !BackupUsb.running && BackupUsb.ok === 0
                good: !BackupUsb.running && BackupUsb.ok === 1
                sub: BackupUsb.running ? (BackupUsb.label || "Sauvegarde…")
                    : BackupUsb.lastTs.length > 0 ? (BackupUsb.ok === 0 ? "Échec · " : "") + ArchMenu.days(new Date(BackupUsb.lastTs).getTime()) + " · Backrest " + ArchMenu.days(BackupUsb.backrestTs)
                    : (BackupUsb.present ? "Prête" : "Clé absente")
                onClicked: { ArchMenu.touch(); ArchMenu.usbBackup(); }
                onLinked: { Quickshell.execDetached(["xdg-open", "https://backup.example.com"]); ArchMenu.hide(); }
            }
            ArchTile {
                glyph: "arch"
                title: "Mises à jour"
                busy: Updates.running
                good: !Updates.running && Updates.known && Updates.count === 0
                badge: Updates.known ? Updates.count : 0
                sub: Updates.running ? "Installation…" : (!Updates.known ? "Relevé en attente" : (Updates.count > 0 ? Updates.count + " en attente" : "À jour"))
                onClicked: { ArchMenu.touch(); ArchMenu.view = "maj"; }
            }
        }

        // Question de la sauvegarde USB : dans le menu, qui reste ouvert.
        Case {
            visible: ArchMenu.view === "menu" && BackupUsb.confirmPending
            s: am.s
            width: parent.width
            height: ask.implicitHeight + 20 * am.s

            Column {
                id: ask
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.leftMargin: 8 * am.s
                anchors.rightMargin: 8 * am.s
                anchors.topMargin: 12 * am.s
                spacing: 10 * am.s

                Text {
                    width: parent.width
                    leftPadding: 6 * am.s
                    rightPadding: 6 * am.s
                    wrapMode: Text.Wrap
                    text: BackupUsb.confirmMsg
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * am.s
                    font.weight: Font.Medium
                }
                Row {
                    id: answers
                    width: parent.width
                    spacing: 6 * am.s
                    CaseBouton { s: am.s; width: (answers.width - answers.spacing) / 2; label: "Annuler"; onClicked: { ArchMenu.touch(); BackupUsb.confirmNo(); } }
                    CaseBouton { s: am.s; width: (answers.width - answers.spacing) / 2; label: "Confirmer"; main: true; onClicked: { ArchMenu.touch(); BackupUsb.confirmYes(); } }
                }
            }
        }

        // Tout sauvegarder : GitHub (avec saveconfig), puis la clé USB.
        Case {
            id: allBtn
            readonly property bool running: GitSync.running || BackupUsb.running
            visible: ArchMenu.view === "menu" && !BackupUsb.confirmPending
            s: am.s
            width: parent.width
            height: 42 * am.s
            lit: !running
            clickable: !running
            onClicked: { ArchMenu.touch(); ArchMenu.saveAll(); }

            Row {
                anchors.centerIn: parent
                spacing: 8 * am.s
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 17 * am.s
                    height: 17 * am.s
                    name: "backup"
                    color: allBtn.running ? Theme.subtle : Theme.cream
                    stroke: 1.8
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ArchMenu.chain === "git" || GitSync.running ? "GitHub, puis la clé USB…" : (BackupUsb.running ? "Clé USB…" : "Tout sauvegarder")
                    color: allBtn.running ? Theme.subtle : Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * am.s
                    font.weight: Font.DemiBold
                }
            }
        }
        Note {
            visible: ArchMenu.view === "menu" && ArchMenu.hint.length > 0
            text: ArchMenu.hint
            color: Theme.stateBad
        }

        // ── Détail des mises à jour
        Case {
            visible: ArchMenu.view === "maj"
            s: am.s
            width: parent.width
            height: 64 * am.s

            Text {
                id: pending
                visible: Updates.known && Updates.count > 0 && !Updates.running
                anchors.left: parent.left
                anchors.leftMargin: 16 * am.s
                anchors.verticalCenter: parent.verticalCenter
                text: Updates.count
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 30 * am.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            GlyphIcon {
                id: settled
                visible: !pending.visible
                anchors.left: parent.left
                anchors.leftMargin: 16 * am.s
                anchors.verticalCenter: parent.verticalCenter
                width: 21 * am.s
                height: 21 * am.s
                name: Updates.running ? "download" : (Updates.known ? "check" : "clock")
                color: Updates.running ? Theme.vermLit : (Updates.known ? Theme.stateGood : Theme.subtle)
                stroke: 2
            }
            Column {
                anchors.left: pending.visible ? pending.right : settled.right
                anchors.leftMargin: 12 * am.s
                anchors.right: parent.right
                anchors.rightMargin: 14 * am.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * am.s

                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: Updates.running ? "Mise à jour en cours…"
                        : !Updates.known ? "Relevé en attente"
                        : Updates.count > 0 ? (Updates.count > 1 ? "paquets en attente" : "paquet en attente")
                        : "Le système est à jour"
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 12.5 * am.s
                    font.weight: Font.DemiBold
                }
                Text {
                    visible: Updates.running && text.length > 0
                    width: parent.width
                    elide: Text.ElideRight
                    text: Updates.line
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * am.s
                    font.weight: Font.Medium
                }
            }
        }
        Row {
            id: majRow
            visible: ArchMenu.view === "maj"
            width: parent.width
            spacing: 8 * am.s
            readonly property real tileW: (width - 2 * spacing) / 3

            CaseAction {
                s: am.s
                width: majRow.tileW
                glyph: "download"
                label: Updates.running ? "En cours…" : (Updates.runQueued ? "En attente…" : "Mettre à jour")
                main: true
                dim: Updates.running || Updates.runQueued || Updates.count === 0
                onClicked: { ArchMenu.touch(); Updates.run(); }
            }
            CaseAction {
                s: am.s
                width: majRow.tileW
                glyph: "refresh"
                label: Updates.checking ? "Vérification…" : "Vérifier"
                dim: Updates.busy
                onClicked: { ArchMenu.touch(); Updates.check(); }
            }
            CaseAction {
                s: am.s
                width: majRow.tileW
                glyph: "trash"
                label: Updates.cleaning ? "Nettoyage…" : "Nettoyer"
                dim: Updates.busy || Updates.cleaning
                onClicked: { ArchMenu.touch(); Updates.clean(); }
            }
        }
        Note {
            visible: ArchMenu.view === "maj" && Updates.runQueued
            text: "Vérification en cours : la mise à jour démarre ensuite"
        }
        Note {
            visible: ArchMenu.view === "maj" && Updates.cleanMsg.length > 0 && !Updates.cleaning
            text: Updates.cleanMsg
            color: Updates.cleanOk ? Theme.stateGood : Theme.stateBad
        }
    }
}
