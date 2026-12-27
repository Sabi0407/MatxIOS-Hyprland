pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import Quickshell.Widgets
import "../Singletons"
import "../components"

/**
 * Notification de la Bande (reprise de ukishima) : tuile d'icône, nom de l'appli en petites capitales, résumé,
 * texte, boutons d'action ; ni heure, ni croix, ni barre de durée. Toast content for the morphing pill body: icon tile, app eyebrow, summary
 * with critical ember dot, optional body text and action pills. Draws no
 * background of its own; the pill body behind it provides the washi material.
 * Clicking anywhere dismisses the toast (the notification stays in the inbox);
 * a homelab alert opens its service first. Action pills consume their own clicks.
 * Auto-expires after Notifs.toastSec, counted again for each new notification.
 */
Item {
    id: root

    property real s: 1
    property bool live: true
    required property var notif

    readonly property bool critical: notif.urgency === NotificationUrgency.Critical
    readonly property var acts: notif.actions.filter(function(a) { return a.text.length > 0; })
    /** Doublons absorbés (même incident vu par plusieurs sources) et couleur de la marque. */
    readonly property var dup: Notifs.dupInfo[notif.id]
    /** Messages d'affilée de la même conversation, réunis dans cette bulle. */
    readonly property int burst: Notifs.burstCount(notif)
    readonly property string brand: Notifs.colorFor(notif.appName, notif.desktopEntry)

    // ── Entrée dans la Barre : le contenu descend du bord de l'écran (la forme s'ouvre vers le bas, voir Pill.qml), l'icône d'abord, le texte juste après.
    property real iconIn: 0
    property real textIn: 0
    property int shownId: -1
    function playIn() {
        if (!notif) return;
        deadline = Date.now() + Notifs.toastSec(notif) * 1000;
        if (lifeTimer.running) lifeTimer.restart();
        if (notif.id === shownId) return;
        shownId = notif.id;
        enterAnim.restart();
    }
    onNotifChanged: playIn()
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: root; property: "iconIn"; from: 0; to: 1; duration: Motion.ms(420); easing.type: Easing.OutCubic }
        SequentialAnimation {
            PauseAnimation { duration: Motion.ms(80) }
            NumberAnimation { target: root; property: "textIn"; from: 0; to: 1; duration: Motion.ms(360); easing.type: Easing.OutCubic }
        }
    }

    implicitHeight: Math.max(iconTile.height, col.implicitHeight)

    /** Heure de fin d'affichage, posée par playIn(). */
    property double deadline: 0
    Component.onCompleted: playIn()
    readonly property bool holding: extras.replying || keepHover.hovered
    onHoldingChanged: if (holding) Notifs.toastHolder = root; else if (Notifs.toastHolder === root) Notifs.toastHolder = null
    Component.onDestruction: if (Notifs.toastHolder === root) Notifs.toastHolder = null

    Timer {
        id: lifeTimer
        interval: Math.max(300, root.deadline - Date.now())
        running: root.deadline > 0 && root.live && !Notifs.toastStays(root.notif) && !Notifs.toastHolder
        onTriggered: Notifs.removePopup(root.notif)
    }

    /** Survol : la carte reste affichée, le minuteur repart 2 s après la sortie (pour atteindre un bouton). */
    HoverHandler {
        id: keepHover
        onHoveredChanged: if (!hovered) root.deadline = Date.now() + 2000
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        // Clic droit : copie le texte sans fermer (24/12/2026).
        onClicked: (mouse) => { if (mouse.button === Qt.RightButton) Notifs.copyText(root.notif); else { Notifs.openTarget(root.notif); Notifs.burstEnd(root.notif); Notifs.removePopup(root.notif); } }
    }

    ClippingRectangle {
        id: iconTile
        anchors.left: parent.left
        anchors.top: parent.top
        width: 28 * root.s
        height: 28 * root.s
        radius: width / 2
        opacity: root.iconIn
        transform: Translate { y: (root.iconIn - 1) * 10 * root.s }
        readonly property bool glyphTile: Notifs.glyphFor(root.notif).length > 0
        color: glyphTile ? Qt.alpha(Theme.vermLit, 0.16) : Ui.slab(1)
        border.width: 1
        border.color: Ui.flat ? ("transparent") : (glyphTile ? Qt.alpha(Theme.vermLit, 0.3) : Theme.border)

        Image {
            id: toastImg
            anchors.fill: parent
            anchors.margins: root.notif.image ? 0 : 6 * root.s
            source: Notifs.iconFor(root.notif)
            sourceSize.width: 56
            sourceSize.height: 56
            fillMode: Image.PreserveAspectCrop
            smooth: true
            visible: source.toString().length > 0
        }

        GlyphIcon {
            forceMaterial: true
            anchors.centerIn: parent
            visible: !toastImg.visible
            width: 15 * root.s
            height: width
            name: Notifs.appGlyph(root.notif)
            color: root.critical ? Theme.vermLit : Theme.vermLit
            stroke: 1.8
        }
    }

    // Photo de profil (Signal) : petit logo de l'appli en bas à droite de l'avatar.
    Rectangle {
        visible: Notifs.avatarOf(root.notif).length > 0 && Notifs.brandIcon(root.notif).length > 0
        x: iconTile.x + iconTile.width - width * 0.75
        y: iconTile.y + iconTile.height - height * 0.75
        width: 13 * root.s
        height: width
        radius: width / 2
        color: Theme.cardBot
        Image {
            anchors.fill: parent
            anchors.margins: 1.5 * root.s
            source: Notifs.brandIcon(root.notif)
            sourceSize.width: 26
            sourceSize.height: 26
            smooth: true
        }
    }

    Column {
        id: col
        opacity: root.textIn
        transform: Translate { y: (root.textIn - 1) * 8 * root.s }
        anchors.left: iconTile.right
        anchors.leftMargin: 10 * root.s
        anchors.right: parent.right
        anchors.rightMargin: 8 * root.s
        anchors.top: parent.top
        spacing: 3 * root.s

        Row {
            width: parent.width
            spacing: 5 * root.s
            Rectangle {
                visible: root.brand.length > 0
                anchors.verticalCenter: parent.verticalCenter
                width: 6 * root.s
                height: width
                radius: width / 2
                color: root.brand
            }
            Text {
                width: parent.width - (root.brand.length > 0 ? 11 * root.s : 0)
                text: ((root.notif.appName && root.notif.appName.length) ? root.notif.appName : "System")
                    + (root.dup ? "  ·  " + (root.dup.resolved ? "RÉSOLU" : "×" + root.dup.count)
                        + (root.dup.sources.length > 1 ? "  ·  " + root.dup.sources.join(" + ") : "") : "")
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.4 * root.s
                elide: Text.ElideRight
            }
        }

        Row {
            width: parent.width
            spacing: 5 * root.s

            Item {
                visible: root.critical
                anchors.verticalCenter: parent.verticalCenter
                width: 8 * root.s
                height: 8 * root.s

                Rectangle {
                    anchors.centerIn: parent
                    width: 8 * root.s
                    height: 8 * root.s
                    radius: 999
                    color: Theme.flameGlow
                    opacity: 0.3
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 4 * root.s
                    height: 4 * root.s
                    radius: 999
                    color: Theme.flameGlow
                }
            }

            Text {
                width: parent.width - (root.critical ? 13 * root.s : 0)
                text: Notifs.hiddenFor(root.notif.appName) ? (root.burst > 1 ? root.burst + " nouveaux messages" : Notifs.isMessenger(root.notif) ? "Nouveau message" : "Nouvelle notification")
                    : root.burst > 1 ? Notifs.convOf(root.notif) + "  ·  " + root.burst + " messages" : root.notif.summary
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11.5 * root.s
                font.weight: Font.DemiBold
                maximumLineCount: 1
                elide: Text.ElideRight
            }
        }

        Text {
            width: parent.width
            visible: root.notif.body.length > 0
            text: Notifs.hiddenFor(root.notif.appName) ? "Contenu masqué" : Notifs.burstBody(root.notif)
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        ToastActions { s: root.s; notif: root.notif; acts: root.acts; onDone: Notifs.removePopup(root.notif) }

        ToastExtras {
            id: extras
            width: parent.width
            s: root.s
            notif: root.notif
            onDone: Notifs.removePopup(root.notif)
        }
    }
}
