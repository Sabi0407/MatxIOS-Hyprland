import QtQuick
import Quickshell
import "../Singletons"

/**
 * Menu Arch dans l'île (Material 3) : cartes tonales (GitHub, Savpub, Clé USB, Mises à jour, Backrest), chacune avec
 * son conteneur d'icône, son état (en cours : barre de progression ; réussi : coche ; échec : conteneur d'erreur) et
 * une couche d'état au survol / à l'appui. « Mises à jour » ouvre le détail (Mettre à jour, Vérifier, Nettoyer).
 */
CardFrame {
    id: am

    width: 336 * s
    height: col.implicitHeight + 24 * s

    HoverHandler { onHoveredChanged: ArchMenu.hovered = hovered }

    /** Carte d'une action. */
    component ArchTile: Rectangle {
        id: at
        property string glyph: ""
        property string title: ""
        property string sub: ""
        property bool busy: false
        property bool bad: false
        property bool good: false
        /** Dernière sauvegarde trop ancienne : pastille rouge sur l'icône, état en rouge. */
        property bool stale: false
        property int badge: 0
        /** Tuile sur toute la largeur. */
        property bool wide: false
        /** Petit bouton en haut à droite (vide = aucun) : second geste de la tuile. */
        property string chip: ""
        signal clicked()
        signal chipClicked()

        width: wide ? col.width : (col.width - 8 * am.s) / 2
        height: 96 * am.s
        radius: Ui.shape(20) * am.s
        clip: true
        color: at.bad ? Ui.errorContainer : Ui.card
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        scale: atm.pressed ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: Motion.ms(120); easing.type: Easing.OutBack } }

        // Couche d'état M3 (survol 8 %, appui 12 %), arrondie comme la tuile : sans rayon, ses coins carrés dépassaient
        // de l'arrondi (clip ne suit pas le rayon) et dessinaient une ombre carrée au survol (26/12/2026).
        Rectangle {
            anchors.fill: parent
            radius: at.radius
            color: Qt.alpha(Theme.cream, atm.pressed ? Ui.stPress : (atm.containsMouse ? Ui.stHover : 0))
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }

        // Conteneur d'icône (cercle secondaire ; accent plein pendant l'exécution)
        Rectangle {
            id: ic
            anchors.left: parent.left; anchors.top: parent.top
            anchors.leftMargin: 12 * am.s; anchors.topMargin: 12 * am.s
            width: 38 * am.s; height: 38 * am.s; radius: width / 2
            color: at.busy ? Ui.activeFill : (at.bad ? Qt.alpha(Theme.stateBad, 0.35) : Ui.secondaryContainer)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            GlyphIcon {
                anchors.centerIn: parent
                width: 20 * am.s; height: 20 * am.s
                name: at.glyph
                color: at.busy ? Ui.activeText : Theme.cream
                stroke: 1.8
            }
            CountBadge {
                count: at.badge
                anchors.right: parent.right; anchors.top: parent.top
                anchors.rightMargin: -5 * am.s; anchors.topMargin: -4 * am.s
                h: 17 * am.s
                px: 10 * am.s
                color: Theme.stateBad
                ink: "white"
            }
            // Pastille rouge : sauvegarde trop ancienne
            Rectangle {
                visible: at.stale && at.badge === 0 && !at.busy
                anchors.right: parent.right; anchors.top: parent.top
                anchors.rightMargin: -2 * am.s; anchors.topMargin: -2 * am.s
                width: 12 * am.s; height: width; radius: width / 2
                color: Theme.stateBad
                border.width: 2 * am.s; border.color: at.bad ? Ui.errorContainer : Ui.card
            }
        }
        // Coche de réussite / alerte d'échec, en haut à droite
        GlyphIcon {
            visible: !at.busy && (at.good || at.bad)
            anchors.right: parent.right; anchors.top: parent.top
            anchors.rightMargin: (at.chip !== "" ? chipBtn.width + 20 * am.s : 12 * am.s); anchors.topMargin: 14 * am.s
            width: 16 * am.s; height: 16 * am.s
            name: at.bad ? "alert" : "check"
            color: at.bad ? Theme.stateBad : Theme.stateGood
            stroke: 2
        }
        Column {
            anchors.left: parent.left; anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.leftMargin: 12 * am.s; anchors.rightMargin: 10 * am.s; anchors.bottomMargin: 11 * am.s
            spacing: 1 * am.s
            Text { width: parent.width; elide: Text.ElideRight; text: at.title; color: Ui.label1; font.family: Theme.font; font.pixelSize: Ui.fs.labelL * am.s; font.weight: Font.Bold }
            Text {
                width: parent.width; elide: Text.ElideRight; text: at.sub
                color: (at.bad || at.stale) ? Theme.stateBad : (at.busy ? Dyn.primary : Ui.label3)
                font.family: Theme.font; font.pixelSize: Ui.fs.labelS * am.s
            }
        }
        // Indicateur linéaire indéterminé pendant l'exécution : pilule en retrait dans la tuile. Collé au bord bas sur toute
        // la largeur, ses bouts carrés dépassaient des coins arrondis (26/12/2026).
        Item {
            id: barre
            visible: at.busy
            anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
            anchors.leftMargin: 12 * am.s; anchors.rightMargin: 12 * am.s; anchors.bottomMargin: 5 * am.s
            height: 3 * am.s
            clip: true
            Rectangle { anchors.fill: parent; radius: height / 2; color: Qt.alpha(Theme.vermLit, 0.22) }
            Rectangle {
                id: seg
                width: barre.width * 0.35; height: barre.height; radius: height / 2
                color: Theme.vermLit
                SequentialAnimation on x {
                    running: at.busy; loops: Animation.Infinite
                    NumberAnimation { from: -seg.width; to: barre.width; duration: 1100; easing.type: Easing.InOutCubic }
                }
            }
        }
        MouseArea { id: atm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { ArchMenu.touch(); at.clicked(); } }
        Rectangle {
            id: chipBtn
            visible: at.chip !== "" && !at.busy
            anchors.right: parent.right; anchors.top: parent.top
            anchors.rightMargin: 10 * am.s; anchors.topMargin: 12 * am.s
            width: chipTxt.implicitWidth + 18 * am.s; height: 22 * am.s; radius: height / 2
            color: chipMa.containsMouse ? Ui.tonalHover : Ui.tonal
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Text { id: chipTxt; anchors.centerIn: parent; text: at.chip; color: Ui.label1; font.family: Theme.font; font.pixelSize: Ui.fs.labelS * am.s; font.weight: Font.Bold }
            MouseArea { id: chipMa; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { ArchMenu.touch(); at.chipClicked(); } }
        }
    }

    Column {
        id: col
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 12 * am.s
        spacing: 10 * am.s

        // ── En-tête : logo / retour, titre, fermer
        Item {
            width: parent.width
            height: 40 * am.s
            Rectangle {
                id: hIcon
                anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                width: 38 * am.s; height: 38 * am.s; radius: width / 2
                color: Ui.secondaryContainer
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 20 * am.s; height: 20 * am.s
                    forceMaterial: true
                    name: ArchMenu.view !== "menu" ? "chevron-left" : "arch"
                    color: Theme.cream; stroke: 1.8
                }
                MouseArea { anchors.fill: parent; enabled: ArchMenu.view !== "menu"; cursorShape: Qt.PointingHandCursor; onClicked: { ArchMenu.view = "menu"; ArchMenu.touch(); } }
            }
            Column {
                anchors.left: hIcon.right; anchors.leftMargin: 10 * am.s
                anchors.right: closeBtn.left; anchors.rightMargin: 8 * am.s
                anchors.verticalCenter: parent.verticalCenter
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: ArchMenu.view === "maj" ? "Mises à jour" : "Système et sauvegardes"
                    color: Ui.label1; font.family: Theme.font; font.pixelSize: Ui.fs.title * am.s; font.weight: Font.Bold
                }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: ArchMenu.view === "maj"
                        ? (Updates.running ? "Mise à jour en cours…" : (!Updates.known ? "Relevé en attente" : (Updates.count > 0 ? Updates.count + (Updates.count > 1 ? " paquets en attente" : " paquet en attente") : "Le système est à jour")))
                        : "Arch Linux"
                    color: Ui.label3; font.family: Theme.font; font.pixelSize: Ui.fs.labelS * am.s
                }
            }
            Rectangle {
                id: closeBtn
                visible: false   // croix retirée : la carte se referme seule quand la souris la quitte (ArchMenu.idle)
                anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
                width: 0; height: 32 * am.s; radius: height / 2
                color: cm.containsMouse ? Ui.tonalHover : Ui.tonal
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                GlyphIcon { anchors.centerIn: parent; width: 14 * am.s; height: 14 * am.s; name: "close"; color: Theme.cream; stroke: 2 }
                MouseArea { id: cm; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: ArchMenu.hide() }
            }
        }

        // ── Menu : trois cartes
        Grid {
            visible: ArchMenu.view === "menu"
            columns: 2
            spacing: 8 * am.s
            ArchTile {
                glyph: "github"; title: "dotfiles-hyprland"
                // Son propre dernier résultat (git-sync-prive.json) : une publication MatxIOS ne s'affiche plus ici.
                readonly property var etat: GitSync.lastPrive
                busy: GitSync.running && GitSync.repo !== GitSync.pubLabel
                stale: ArchMenu.gitStale
                bad: !busy && etat.ts > 0 && !etat.ok
                good: !busy && etat.ts > 0 && etat.ok
                sub: busy ? (GitSync.step || "Synchronisation…")
                    : etat.ts > 0 ? (etat.ok ? "" : "Échec · ") + ArchMenu.ago(etat.ts * 1000)
                    : "Perso, Cours, Dotfiles"
                onClicked: if (!GitSync.running) GitSync.sync([])
            }
            // Savpub : case à part (publier est un geste voulu, jamais dans « Tout sauvegarder »).
            // Export anonymisé + scan des dotfiles publics, puis un commit par fichier et l'envoi vers MatxIOS-Hyprland.
            ArchTile {
                glyph: "github"; title: "MatxIOS"
                // Son propre dernier résultat (git-sync-public.json).
                readonly property var etat: GitSync.lastPublic
                busy: GitSync.running && GitSync.repo === GitSync.pubLabel
                bad: !busy && etat.ts > 0 && !etat.ok
                sub: busy ? (GitSync.step || "Publication…")
                    : bad ? "Échec · " + ArchMenu.ago(etat.ts * 1000)
                    : pubInfo && pubInfo.commits && pubInfo.commits.length > 0 ? "Publié " + pubInfo.commits[0].d : "Dépôt public"
                readonly property var pubInfo: { var r = GitSync.repos; for (var k = 0; k < r.length; k++) if (r[k].key === "public") return r[k]; return null; }
                Component.onCompleted: GitSync.refresh()
                onClicked: if (!GitSync.running) GitSync.sync(["public"])
            }
            ArchTile {
                glyph: "usb"; title: "Clé USB"
                chip: "Backrest"
                busy: BackupUsb.running
                stale: ArchMenu.usbStale
                bad: !BackupUsb.running && BackupUsb.ok === 0
                good: !BackupUsb.running && BackupUsb.ok === 1
                sub: BackupUsb.running ? (BackupUsb.label || "Sauvegarde…")
                    : BackupUsb.lastTs.length > 0 ? (BackupUsb.ok === 0 ? "Échec · " : "") + ArchMenu.days(new Date(BackupUsb.lastTs).getTime()) + " · Backrest " + ArchMenu.days(BackupUsb.backrestTs)
                    : (BackupUsb.present ? "Prête" : "Clé absente")
                onClicked: ArchMenu.usbBackup()
                onChipClicked: { Quickshell.execDetached(["xdg-open", "https://backup.example.com"]); ArchMenu.hide(); }
            }
            ArchTile {
                visible: ArchMenu.view === "menu"
                glyph: "arch"; title: "Mises à jour"
                busy: Updates.running
                good: !Updates.running && Updates.known && Updates.count === 0
                badge: Updates.known ? Updates.count : 0
                sub: Updates.running ? "Installation…" : (!Updates.known ? "Relevé en attente" : (Updates.count > 0 ? Updates.count + " en attente" : "À jour"))
                onClicked: ArchMenu.view = "maj"
            }
        }
        // ── Question de la sauvegarde USB : dans le menu, qui reste ouvert
        Column {
            visible: ArchMenu.view === "menu" && BackupUsb.confirmPending
            width: parent.width
            spacing: 8 * am.s
            Text {
                width: parent.width; wrapMode: Text.Wrap
                text: BackupUsb.confirmMsg
                color: Ui.label1; font.family: Theme.font; font.pixelSize: Ui.fs.labelL * am.s
            }
            Row {
                spacing: 8 * am.s
                CardButton { s: am.s; variant: "filled"; icon: "check"; label: "Confirmer"; onClicked: { ArchMenu.touch(); BackupUsb.confirmYes(); } }
                CardButton { s: am.s; variant: "tonal"; icon: "close"; label: "Annuler"; onClicked: { ArchMenu.touch(); BackupUsb.confirmNo(); } }
            }
        }
        // ── Tout sauvegarder : GitHub (avec saveconfig), puis la clé USB
        Rectangle {
            id: allBtn
            visible: ArchMenu.view === "menu" && !BackupUsb.confirmPending
            width: parent.width; height: 42 * am.s; radius: height / 2
            readonly property bool running: GitSync.running || BackupUsb.running || BackupUsb.confirmPending
            color: running ? Ui.tonal : (abm.containsMouse ? Qt.lighter(Ui.activeFill, 1.12) : Ui.activeFill)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            scale: abm.pressed && !running ? 0.98 : 1
            Behavior on scale { NumberAnimation { duration: Motion.ms(120); easing.type: Easing.OutBack } }
            Row {
                anchors.centerIn: parent
                spacing: 8 * am.s
                GlyphIcon { anchors.verticalCenter: parent.verticalCenter; width: 18 * am.s; height: 18 * am.s; name: "backup"; color: allBtn.running ? Ui.label3 : Ui.activeText; stroke: 1.8 }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: ArchMenu.chain === "git" || GitSync.running ? "GitHub, puis la clé USB…" : (BackupUsb.running ? "Clé USB…" : "Tout sauvegarder")
                    color: allBtn.running ? Ui.label3 : Ui.activeText
                    font.family: Theme.font; font.pixelSize: Ui.fs.labelL * am.s; font.weight: Font.DemiBold
                }
            }
            MouseArea { id: abm; anchors.fill: parent; hoverEnabled: true; cursorShape: allBtn.running ? Qt.ArrowCursor : Qt.PointingHandCursor; onClicked: { ArchMenu.touch(); ArchMenu.saveAll(); } }
        }
        Text {
            visible: ArchMenu.view === "menu" && ArchMenu.hint.length > 0
            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: ArchMenu.hint
            color: Theme.stateBad; font.family: Theme.font; font.pixelSize: Ui.fs.labelM * am.s
        }

        // ── Détail des mises à jour
        Column {
            visible: ArchMenu.view === "maj"
            width: parent.width
            spacing: 10 * am.s
            Text {
                visible: Updates.running && Updates.line.length > 0
                width: parent.width; elide: Text.ElideRight
                text: Updates.line
                color: Ui.label2; font.family: Theme.font; font.pixelSize: Ui.fs.labelM * am.s
            }
            Row {
                spacing: 8 * am.s
                CardButton { s: am.s; variant: "filled"; icon: "download"; label: Updates.running ? "En cours…" : (Updates.runQueued ? "En attente…" : "Mettre à jour"); dim: Updates.running || Updates.runQueued || Updates.count === 0; onClicked: { ArchMenu.touch(); Updates.run(); } }
                CardButton { s: am.s; variant: "tonal"; icon: "refresh"; label: "Vérifier"; dim: Updates.busy; onClicked: { ArchMenu.touch(); Updates.check(); } }
                CardButton { s: am.s; variant: "tonal"; icon: "trash"; label: Updates.cleaning ? "Nettoyage…" : "Nettoyer"; dim: Updates.busy || Updates.cleaning; onClicked: { ArchMenu.touch(); Updates.clean(); } }
            }
            Text {
                visible: Updates.runQueued
                width: parent.width; elide: Text.ElideRight
                text: "Vérification en cours : la mise à jour démarre ensuite"
                color: Dyn.primary; font.family: Theme.font; font.pixelSize: Ui.fs.labelM * am.s
            }
            Text {
                visible: Updates.cleanMsg.length > 0 && !Updates.cleaning
                width: parent.width; elide: Text.ElideRight
                text: (Updates.cleanOk ? "✓ " : "") + Updates.cleanMsg
                color: Updates.cleanOk ? Theme.stateGood : Theme.stateBad
                font.family: Theme.font; font.pixelSize: Ui.fs.labelM * am.s
            }
        }
    }
}
