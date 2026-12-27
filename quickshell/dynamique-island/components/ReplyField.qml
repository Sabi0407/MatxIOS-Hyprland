import QtQuick
import QtQuick.Controls
import "../Singletons"

/** Réponse en ligne à une notification qui la propose (Telegram…), commune aux bulles et au centre de notifications. */
Item {
    id: root

    property real s: 1
    required property var notif
    readonly property bool typing: field.visible && field.activeFocus
    signal sent()

    function send() {
        if (field.text.length === 0) return;
        root.notif.sendInlineReply(field.text);
        field.text = "";
        root.sent();
    }

    visible: !!(notif && notif.hasInlineReply)
    height: visible ? 30 * s : 0

    TextField {
        id: field
        anchors.left: parent.left
        anchors.right: go.left
        anchors.rightMargin: 6 * root.s
        anchors.verticalCenter: parent.verticalCenter
        height: 26 * root.s
        placeholderText: (root.notif && root.notif.inlineReplyPlaceholder) || "Répondre…"
        placeholderTextColor: Theme.subtle
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 10.5 * root.s
        leftPadding: 10 * root.s
        rightPadding: 10 * root.s
        background: Rectangle {
            radius: 10 * root.s
            color: Qt.alpha(Theme.cream, field.activeFocus ? 0.16 : 0.11)
        }
        onAccepted: root.send()
    }
    RoundAct {
        id: go
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        s: root.s
        icon: "return"
        active: field.text.length > 0
        onClicked: root.send()
    }
}
