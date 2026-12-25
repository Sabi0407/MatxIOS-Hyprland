pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "../Singletons"

/** Sorti de Pill.qml (composant inline). `host` = l'île (Pill), donné par chaque utilisation : host: pill. */
Rectangle {
    id: notifPanelRoot
    property var host: null
    /** Hauteur max de la liste (le Centre de contrôle l'ajuste à la taille de la case). */
    property real listMax: 300 * host.s
    /** Hauteur que prend le bloc avec son contenu actuel. */
    readonly property real pad: (width < 200 * host.s ? 8 : 14) * host.s
    readonly property real naturalH: notifBody.implicitHeight + 2 * pad
    width: parent.width
    visible: opacity > 0.01
    opacity: 1
    height: notifBody.implicitHeight + 2 * pad
    radius: Ui.shape(20) * host.s
    // Même surface tonale que les tuiles et les curseurs, sans liseré ; verre liquide : même voile clair et même liseré que les tuiles.
    color: Ui.material ? (Qt.alpha(Theme.cream, 0.07)) : (Ui.liquid ? Ui.tileOff : Ui.slab(0.55))
    border.width: Ui.flat ? (0) : (1)
    border.color: Ui.liquid ? Ui.tileEdge : Theme.frameBorder
    clip: true

    /** Désactivées pendant un "Tout effacer" (voir Notifs.clearing) :
     *  chaque notification ferme séparément (aller-retour avec le
     *  démon), donc Notifs.groups changeait une fois par notif —
     *  sans ce garde-fou, la tuile rejouait l'animation de hauteur
     *  à chaque suppression et tremblait au lieu de disparaître net. */
    Behavior on opacity { NumberAnimation { duration: Notifs.clearing ? 0 : Motion.fast } }
    Behavior on height { NumberAnimation { duration: Notifs.clearing ? 0 : Motion.fast; easing.type: Motion.easeStandard } }

    MouseArea {
        id: notifArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.requestSurface("notif")
    }

    Column {
        id: notifBody
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: parent.pad
        spacing: 8 * host.s

        Item {
            width: parent.width
            height: 20 * host.s

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.right: clearAllTxt.visible ? clearAllTxt.left : parent.right
                anchors.rightMargin: 6 * host.s
                elide: Text.ElideRight
                text: "Notifications"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 11.5 * host.s
                font.weight: Font.DemiBold
            }
            GlyphIcon {
                id: clearAllTxt
                transform: PressScale { item: clearAllTxt; depth: 0.2; pressed: clearAllArea.pressed }
                visible: Notifs.groups.length > 0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * host.s
                height: 14 * host.s
                name: "trash"
                color: clearAllArea.containsMouse ? Theme.vermLit : Theme.subtle
                stroke: 1.8
                Tooltip { s: host.s; placement: "below"; title: "Tout effacer"; show: clearAllArea.containsMouse }
                MouseArea {
                    id: clearAllArea
                    hoverEnabled: true
                    anchors.fill: parent
                    anchors.margins: -6 * host.s
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        host.wifiCardOpen = false;
                        Notifs.clearAll();
                    }
                }
            }
        }

        /** Liste complète partagée (NotifGroupList), version épurée. */
        NotifGroupList {
            width: parent.width
            s: host.s
            maxHeight: listMax
            showMute: false
            flat: true
            onEntryActivated: host.wifiCardOpen = false
        }
    }
}
