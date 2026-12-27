import QtQuick
import "../Singletons"

/**
 * Titre d'une page de l'île en petites capitales (comme « VUE D'ENSEMBLE »). À droite, dans l'ordre : `info` (texte), ce qu'on pose
 * dedans (boutons), puis `action` (texte cliquable : « Annuler », une ville…). `back` : flèche devant le titre, clic = retour.
 */
Item {
    id: head

    property real s: 1
    property string title: ""
    property string info: ""
    property color infoColor: Theme.subtle
    property string action: ""
    property bool back: false
    default property alias extra: slot.data
    signal acted()
    signal backed()

    width: parent ? parent.width : 0
    implicitHeight: 16 * s

    Row {
        id: lead
        anchors.left: parent.left
        anchors.leftMargin: 2 * head.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: 5 * head.s

        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: head.back
            width: 11 * head.s
            height: 11 * head.s
            name: "chevron-left"
            color: backArea.containsMouse ? Theme.cream : Theme.subtle
            stroke: 2
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: head.title
            color: backArea.containsMouse ? Theme.cream : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10 * head.s
            font.weight: Font.DemiBold
            font.letterSpacing: 1.4 * head.s
        }
    }
    MouseArea {
        id: backArea
        anchors.fill: lead
        anchors.margins: -6 * head.s
        enabled: head.back
        hoverEnabled: head.back
        cursorShape: head.back ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: head.backed()
    }

    Row {
        anchors.right: parent.right
        anchors.rightMargin: 2 * head.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: 8 * head.s

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: head.info.length > 0
            text: head.info
            color: head.infoColor
            font.family: Theme.font
            font.pixelSize: 10.5 * head.s
            font.weight: Font.Medium
        }
        Row {
            id: slot
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6 * head.s
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: head.action.length > 0
            width: Math.min(implicitWidth, head.width * 0.6)
            elide: Text.ElideRight
            text: head.action
            color: actionArea.containsMouse ? Theme.cream : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * head.s
            font.weight: Font.Medium
            Behavior on color { ColorAnimation { duration: Motion.fast } }

            MouseArea {
                id: actionArea
                anchors.fill: parent
                anchors.margins: -6 * head.s
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: head.acted()
            }
        }
    }
}
