pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Services.Notifications
import "../Singletons"
import "../components"

/**
 * Toast content for the morphing pill body: icon tile, app eyebrow, summary
 * with critical ember dot, optional body text and action pills. Draws no
 * background of its own; the pill body behind it provides the washi material.
 * Clicking anywhere dismisses the toast and the notification (messages stay in the inbox);
 * action pills consume their own clicks. Auto-expires via Notifs.expireAt
 * unless the notification is critical.
 */
Item {
    id: root

    property real s: 1
    property bool live: true
    required property var notif

    readonly property bool critical: notif.urgency === NotificationUrgency.Critical
    readonly property var acts: notif.actions.filter(function(a) { return a.text.length > 0; })
    readonly property bool isMessenger: Notifs.isMessenger(notif)
    readonly property bool hidden: Notifs.hiddenFor(notif.appName)
    /** Doublons absorbés (même incident vu par Kuma, Gotify et les alertes Proxmox) : ×N et sources. */
    readonly property var dup: Notifs.dupInfo[notif.id]
    /** Couleur de la marque (liseré devant le nom de l'appli). */
    readonly property string brand: Notifs.colorFor(notif.appName, notif.desktopEntry)
    /** Notification mineure (urgence basse, sans action) : une seule ligne. */
    readonly property bool compact: notif.urgency === NotificationUrgency.Low && acts.length === 0
        && !notif.hasInlineReply && !extras.openReply && extras.otp.length === 0 && !critical && extras.progress < 0 && !extras.bigImage && !dup
    /** Avatar de la personne (image) + pastille du logo de l'appli. */
    readonly property bool hasAvatar: !!notif.image && notif.image.length > 0 && notif.image.indexOf("image://icon/") !== 0
    readonly property string appBadge: Quickshell.iconPath(notif.desktopEntry || (notif.appName || "").toLowerCase(), true)

    // ── Entrée façon Dynamic Island : la forme de l'île s'ouvre d'abord (ressort, voir Pill.qml), puis l'icône se pose avec un petit
    //    rebond et le texte monte en fondu juste après. Rejoué seulement pour une NOUVELLE notification (pas à chaque mise à jour).
    property real iconIn: 0
    property real textIn: 0
    property int shownId: -1
    function playIn() {
        if (!notif || notif.id === shownId) return;
        shownId = notif.id;
        life = 1;
        Qt.callLater(lifeStart);
        enterAnim.restart();
    }
    onNotifChanged: playIn()
    ParallelAnimation {
        id: enterAnim
        NumberAnimation { target: root; property: "iconIn"; from: 0; to: 1; duration: Motion.ms(480); easing.type: Easing.OutBack; easing.overshoot: 2.0 }
        SequentialAnimation {
            PauseAnimation { duration: Motion.ms(90) }
            NumberAnimation { target: root; property: "textIn"; from: 0; to: 1; duration: Motion.ms(380); easing.type: Easing.OutCubic }
        }
    }

    /** Notification d'une ligne : la carte garde la hauteur de l'icône (pas de vide dessous), le texte est centré dessus. */
    implicitHeight: compact ? iconTile.height : Math.max(iconTile.height, col.implicitHeight)
    /** Largeur voulue par le texte d'une notification d'une ligne (0 = largeur standard) : la carte se resserre au lieu de rester large pour un mot. */
    readonly property real preferredW: compact
        ? iconTile.width + (10 + 22 + (critical ? 13 : 0)) * s + summaryText.implicitWidth : 0

    /**
     * Deadline is snapshotted once: binding the interval to Notifs.expireAt
     * restarts the timer (and drifts the lifetime) every time an unrelated
     * notification replaces the map.
     */
    property double deadline: 0
    Component.onCompleted: { deadline = Notifs.expireAt[notif.id] || (Date.now() + 5000); playIn(); }

    // ── Durée restante : fine ligne qui se vide, figée tant qu'on survole ou qu'on répond.
    property real life: 1
    readonly property bool lifeRuns: deadline > 0 && live && !Notifs.toastStays(notif) && !extras.replying && !keepHover.hovered
    function lifeStart() {
        lifeAnim.stop();
        if (!lifeRuns) return;
        lifeAnim.from = life;
        lifeAnim.duration = Math.max(300, deadline - Date.now());
        lifeAnim.start();
    }
    onLifeRunsChanged: lifeStart()
    onDeadlineChanged: Qt.callLater(lifeStart)
    NumberAnimation { id: lifeAnim; target: root; property: "life"; to: 0 }

    Rectangle {
        visible: !root.critical && root.live
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -8 * root.s
        x: (parent.width - width) / 2
        width: parent.width * root.life
        height: 2 * root.s
        radius: height / 2
        color: Qt.alpha(Theme.vermLit, 0.75)
    }

    Timer {
        /** En pause tant qu'on tape une réponse : sans ça, le toast (5 s par
         *  défaut) disparaissait sous les doigts avant d'avoir fini d'écrire. */
        interval: Math.max(300, root.deadline - Date.now())
        running: root.deadline > 0 && root.live && !Notifs.toastStays(root.notif)
            && !extras.replying && !keepHover.hovered
        onTriggered: Notifs.removePopup(root.notif)
    }

    /** Survol : la carte reste affichée (le minuteur repart à la sortie). */
    HoverHandler {
        id: keepHover
        onHoveredChanged: if (!hovered) root.deadline = Date.now() + 2000
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        // Clic droit : copie le texte sans fermer (24/12/2026).
        onClicked: (mouse) => { if (mouse.button === Qt.RightButton) Notifs.copyText(root.notif); else Notifs.dismissToast(root.notif); }
    }

    Rectangle {
        id: iconTile
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.topMargin: root.compact ? 0 : 1 * root.s
        width: (root.compact ? 20 : 32) * root.s
        height: width
        readonly property string glyph: Notifs.glyphFor(root.notif)
        radius: width / 2
        clip: true
        scale: 0.5 + 0.5 * root.iconIn
        opacity: Math.min(1, root.iconIn * 2)
        color: glyph.length ? Qt.alpha(Theme.vermLit, 0.16) : Ui.slab(1)
        border.width: 1
        border.color: glyph.length ? Qt.alpha(Theme.vermLit, 0.3) : Theme.border

        Image {
            id: toastImg
            anchors.fill: parent
            anchors.margins: root.hasAvatar ? 0 : 6 * root.s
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
            width: (root.compact ? 11 : 15) * root.s
            height: width
            name: iconTile.glyph.length ? iconTile.glyph : "bell"
            color: Theme.vermLit
            stroke: 1.8
        }
    }
    // Pastille du logo de l'appli sur l'avatar de la personne (messageries).
    Rectangle {
        visible: root.hasAvatar && root.appBadge.length > 0 && !root.compact
        x: iconTile.x + iconTile.width - width * 0.75
        y: iconTile.y + iconTile.height - height * 0.75
        width: 14 * root.s
        height: width
        radius: width / 2
        color: Theme.cardBot
        border.width: 1.5
        border.color: Theme.cardBot
        Image {
            anchors.fill: parent
            anchors.margins: 1.5 * root.s
            source: root.appBadge
            sourceSize.width: 28
            sourceSize.height: 28
            smooth: true
        }
    }

    Column {
        id: col
        opacity: root.textIn
        transform: Translate { y: (1 - root.textIn) * 8 * root.s }
        anchors.left: iconTile.right
        anchors.leftMargin: 10 * root.s
        anchors.right: parent.right
        anchors.rightMargin: (root.compact ? 22 : 8) * root.s
        anchors.top: parent.top
        anchors.topMargin: root.compact ? Math.max(0, (root.implicitHeight - col.implicitHeight) / 2) : 0
        spacing: 3 * root.s

        Row {
            visible: !root.compact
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
                    + "  ·  " + Qt.formatTime(new Date(), "HH:mm")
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
                id: summaryText
                width: parent.width - (root.critical ? 13 * root.s : 0)
                text: root.hidden ? (root.isMessenger ? "Nouveau message" : "Nouvelle notification")
                    : root.compact && root.notif.body.length ? root.notif.summary + "  ·  " + root.notif.body : root.notif.summary
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: (root.compact ? 10.5 : 11.5) * root.s
                font.weight: Font.DemiBold
                maximumLineCount: 1
                elide: Text.ElideRight
            }
        }

        Text {
            width: parent.width
            visible: root.notif.body.length > 0 && !root.compact
            text: root.hidden ? "Contenu masqué" : root.notif.body
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            textFormat: Text.PlainText
        }

        ToastActions { s: root.s; notif: root.notif; acts: root.acts; onDone: Notifs.removePopup(root.notif) }

        /** Progression, aperçu d'image, « Copier le code », « Répondre », alertes homelab et réponse en ligne : communs avec ToastStrip. */
        ToastExtras {
            id: extras
            width: parent.width
            s: root.s
            notif: root.notif
            onDone: Notifs.removePopup(root.notif)
        }
    }
}
