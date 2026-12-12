pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../Singletons"
import "../components"

/**
 * Centre de notifications : historique consultable au-dessus du simple toast
 * de 3s (Toast.qml). Toute la logique (groupement par app, coalescing des
 * doublons, dismiss, unread) vit déjà dans Notifs (groups/history/tracked) —
 * cette surface ne fait qu'afficher Notifs.groups et appeler ses méthodes.
 * L'affichage (cartes par appli, dépliées par défaut, critiques en tête)
 * est dans le composant partagé NotifGroupList.
 */
PillSurface {
    id: root

    mTop: 13
    mLeft: 16
    mRight: 16
    mBottom: 13

    implicitWidth: 320 * root.s
    implicitHeight: Notifs.groups.length > 0 ? listFrame.y + listFrame.height : header.y + header.height

    // Le journal (7 jours, recherche, filtre par appli) vit dans Réglages › Notifications › Journal.
    onActiveChanged: if (active) Notifs.markAllSeen()

    Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 24 * root.s

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8 * root.s

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "NOTIFICATIONS"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.6 * root.s
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: Notifs.count > 0
                text: "· " + Notifs.count
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 9.5 * root.s
                font.weight: Font.Medium
            }
        }

        GlyphIcon {
            id: clearIcon
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            visible: Notifs.count > 0
            width: 15 * root.s
            height: 15 * root.s
            name: "trash"
            color: clearArea.containsMouse ? Theme.vermLit : Theme.subtle
            stroke: 1.8
            Tooltip { s: root.s; placement: "below"; title: "Tout marquer lu"; show: clearArea.containsMouse }

            MouseArea {
                id: clearArea
                anchors.fill: parent
                anchors.margins: -6 * root.s
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Notifs.clearAll()
            }
        }
    }

    Rectangle {
        id: divider
        anchors.top: header.bottom
        anchors.topMargin: 9 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        // Filet retiré (Glass) : il restait comme un tiret sous l'en-tête ; l'élément garde sa place pour l'ancrage de la liste.
        visible: false
    }

    Item {
        id: listFrame
        anchors.top: divider.bottom
        anchors.topMargin: 8 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        height: Notifs.groups.length > 0 ? groupList.height : 0

        NotifGroupList {
            id: groupList
            visible: Notifs.groups.length > 0
            anchors.left: parent.left
            anchors.right: parent.right
            s: root.s
            maxHeight: 380 * root.s
        }
    }
}
