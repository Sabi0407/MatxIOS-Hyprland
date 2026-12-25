pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Notifications
import "../Singletons"

/**
 * Compléments d'un toast, communs aux deux toasts (Toast et ToastStrip) : barre de progression (hint « value »), aperçu d'image,
 * « Copier le code », « Répondre », boutons d'alerte homelab et champ de réponse en ligne. Ne dessine aucun fond.
 */
Column {
    id: root

    property real s: 1
    required property var notif
    /** Vrai quand le champ de réponse a le focus : le toast ne doit pas disparaître pendant la frappe. */
    readonly property bool replying: replyField.visible && replyField.activeFocus
    signal done()

    spacing: 4 * s

    readonly property bool hidden: Notifs.hiddenFor(notif.appName)
    readonly property bool isMessenger: Notifs.isMessenger(notif)
    readonly property bool openReply: isMessenger && !notif.hasInlineReply
    readonly property real progress: Notifs.progressOf(notif)
    readonly property string imgUrl: Notifs.previewUrl(notif)
    /** Adresse web du texte : pastille « Ouvrir le lien » (24/12/2026). */
    readonly property string link: Notifs.linkOf(notif)
    /** Grand aperçu d'image en bas du toast : désactivé à la demande (le logo de l'appli reste en tête). */
    readonly property bool bigImage: false
    /** Code de vérification (4 à 8 chiffres, ou 123-456) dans un message qui parle de code / connexion. */
    readonly property string otp: {
        var txt = (notif.summary || "") + " " + (notif.body || "");
        if (!/code|v[ée]rif|otp|2fa|connexion|login|s[ée]curit|confirm|pin|password|mot de passe/i.test(txt)) return "";
        var m = txt.match(/\b(\d{3}[- ]\d{3}|\d{4,8})\b/);
        return m ? m[1].replace(/[- ]/g, "") : "";
    }

    /** Barre de progression : l'appli remplace la notification (même id) à chaque étape, rien ne s'empile. */
    Item {
        visible: root.progress >= 0
        width: parent.width
        height: visible ? 16 * root.s : 0
        Rectangle {
            anchors.left: parent.left
            anchors.right: pct.left
            anchors.rightMargin: 8 * root.s
            anchors.verticalCenter: parent.verticalCenter
            height: 6 * root.s
            radius: height / 2
            color: Qt.alpha(Theme.cream, 0.14)
            Rectangle {
                width: Math.max(parent.height, parent.width * Math.max(0, root.progress) / 100)
                height: parent.height
                radius: height / 2
                color: Ui.sliderFill
                Behavior on width { NumberAnimation { duration: Motion.fast } }
            }
        }
        Text {
            id: pct
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: Math.round(Math.max(0, root.progress)) + " %"
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10 * root.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }

    /** Aperçu d'une image reçue (capture, photo, pochette) aux coins arrondis. */
    Item {
        visible: root.bigImage
        width: parent.width
        height: visible ? 92 * root.s : 0
        Image {
            id: previewImg
            anchors.fill: parent
            visible: false
            source: root.bigImage ? root.imgUrl : ""
            sourceSize.width: 520
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
        }
        Rectangle { id: previewMask; anchors.fill: parent; radius: 12 * root.s; visible: false; layer.enabled: true }
        MultiEffect {
            anchors.fill: parent
            source: previewImg
            maskEnabled: true
            maskSource: previewMask
            visible: previewImg.status === Image.Ready
        }
    }

    Row {
        id: chips
        visible: root.otp.length > 0 || root.openReply || root.link.length > 0
        spacing: 6 * root.s
        topPadding: 2 * root.s

        Rectangle {
            visible: root.otp.length > 0
            height: Ui.chipH * root.s
            width: otpLbl.implicitWidth + 22 * root.s
            radius: height / 2
            color: Qt.alpha(Theme.stateGood, otpArea.containsMouse ? 0.32 : 0.20)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Text {
                id: otpLbl
                anchors.centerIn: parent
                text: "Copier " + root.otp
                color: Theme.stateGood
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
            }
            MouseArea {
                id: otpArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    // Copié, puis effacé du presse-papiers au bout de 30 s (seulement s'il contient encore ce code).
                    Quickshell.execDetached(["sh", "-c",
                        "printf '%s' \"$1\" | wl-copy; ( sleep 30; [ \"$(wl-paste -n 2>/dev/null)\" = \"$1\" ] && wl-copy --clear ) >/dev/null 2>&1 &", "sh", root.otp]);
                    root.done();
                }
            }
        }

        Rectangle {
            visible: root.link.length > 0
            height: Ui.chipH * root.s
            width: lkRow.implicitWidth + 22 * root.s
            radius: height / 2
            color: Qt.alpha(Theme.vermLit, lkArea.containsMouse ? 0.25 : 0.14)
            border.width: 1
            border.color: Qt.alpha(Theme.vermLit, 0.45)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Row {
                id: lkRow
                anchors.centerIn: parent
                spacing: 5 * root.s
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10 * root.s; height: 10 * root.s
                    name: "link"; color: Theme.vermLit; stroke: 1.8
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Ouvrir le lien"
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.DemiBold
                }
            }
            MouseArea {
                id: lkArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { Qt.openUrlExternally(root.link); root.done(); }
            }
        }

        Rectangle {
            visible: root.openReply
            height: Ui.chipH * root.s
            width: orRow.implicitWidth + 22 * root.s
            radius: height / 2
            color: Qt.alpha(Theme.vermLit, orArea.containsMouse ? 0.25 : 0.14)
            border.width: 1
            border.color: Qt.alpha(Theme.vermLit, 0.45)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Row {
                id: orRow
                anchors.centerIn: parent
                spacing: 5 * root.s
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10 * root.s; height: 10 * root.s
                    name: "return"; color: Theme.vermLit; stroke: 1.8
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Répondre"
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.DemiBold
                }
            }
            MouseArea {
                id: orArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                // Ouvre la conversation (Signal n'accepte pas la réponse en ligne) et met l'appli au premier plan.
                onClicked: { Notifs.activateNotif(root.notif); root.done(); }
            }
        }
    }

    HomelabActions { s: root.s; notif: root.notif; onUsed: root.done() }

    /** Réponse en ligne pour les applis qui l'annoncent (Telegram…). */
    Item {
        visible: !!root.notif.hasInlineReply
        width: parent.width
        height: visible ? 28 * root.s : 0

        TextField {
            id: replyField
            anchors.left: parent.left
            anchors.right: sendIcon.left
            anchors.rightMargin: 6 * root.s
            anchors.verticalCenter: parent.verticalCenter
            height: 26 * root.s
            visible: parent.visible
            placeholderText: root.notif.inlineReplyPlaceholder || "Répondre…"
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 10 * root.s
            background: Rectangle {
                radius: height / 2
                color: Ui.tileOff
                border.width: 1
                border.color: replyField.activeFocus ? Theme.vermDim : Theme.border
            }
            leftPadding: 10 * root.s
            rightPadding: 10 * root.s
            onAccepted: {
                if (text.length === 0) return;
                root.notif.sendInlineReply(text);
                text = "";
                root.done();
            }
        }
        GlyphIcon {
            id: sendIcon
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: 16 * root.s
            height: 16 * root.s
            name: "return"
            color: sendArea.containsMouse ? Theme.cream : Theme.vermLit
            stroke: 1.8
            MouseArea {
                id: sendArea
                anchors.fill: parent
                anchors.margins: -6 * root.s
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (replyField.text.length === 0) return;
                    root.notif.sendInlineReply(replyField.text);
                    replyField.text = "";
                    root.done();
                }
            }
        }
    }
}
