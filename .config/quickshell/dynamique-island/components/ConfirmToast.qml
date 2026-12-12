pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Question de la sauvegarde USB (BackupUsb.confirmMsg), dans l'île comme une notification : la forme s'ouvre au centre, sous l'heure,
 * avec le logo de la clé, la question et deux boutons. Elle reste jusqu'à la réponse (ou jusqu'à l'abandon du script, après 2 min).
 */
Item {
    id: root

    property real s: 1

    implicitHeight: Math.max(tile.height, col.implicitHeight)

    Rectangle {
        id: tile
        anchors.left: parent.left
        anchors.top: parent.top
        anchors.topMargin: 1 * root.s
        width: 28 * root.s
        height: width
        radius: width / 2
        color: Qt.alpha(Theme.vermLit, 0.16)
        border.width: 1
        border.color: Qt.alpha(Theme.vermLit, 0.3)
        GlyphIcon {
            forceMaterial: true
            anchors.centerIn: parent
            width: 15 * root.s
            height: width
            name: "usb"
            color: Theme.vermLit
            stroke: 1.8
        }
    }

    Column {
        id: col
        anchors.left: tile.right
        anchors.leftMargin: 10 * root.s
        anchors.right: parent.right
        anchors.rightMargin: 8 * root.s
        anchors.top: parent.top
        spacing: 4 * root.s

        Text {
            width: parent.width
            text: "Sauvegarde USB"
            color: Theme.dim
            font.family: Theme.font
            font.pixelSize: 8.5 * root.s
            font.weight: Font.DemiBold
            font.capitalization: Font.AllUppercase
            font.letterSpacing: 1.4 * root.s
        }

        Text {
            width: parent.width
            text: BackupUsb.confirmMsg
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11.5 * root.s
            font.weight: Font.DemiBold
            wrapMode: Text.WordWrap
            maximumLineCount: 4
            elide: Text.ElideRight
        }

        Row {
            topPadding: 6 * root.s
            spacing: 8 * root.s

            Rectangle {
                height: 26 * root.s
                width: yesLbl.implicitWidth + 30 * root.s
                radius: height / 2
                color: Qt.alpha(Theme.vermLit, yesArea.containsMouse ? 0.34 : 0.22)
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                Text {
                    id: yesLbl
                    anchors.centerIn: parent
                    text: "Confirmer"
                    color: Theme.vermLit
                    font.family: Theme.font
                    font.pixelSize: 10.5 * root.s
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: yesArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BackupUsb.confirmYes()
                }
            }

            Rectangle {
                height: 26 * root.s
                width: noLbl.implicitWidth + 30 * root.s
                radius: height / 2
                color: Ui.liquid ? (noArea.containsMouse ? Ui.tileOffHover : Ui.tileOff) : (noArea.containsMouse ? Theme.frameBorder : Theme.tileBg)
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                Text {
                    id: noLbl
                    anchors.centerIn: parent
                    text: "Annuler"
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 10.5 * root.s
                    font.weight: Font.DemiBold
                }
                MouseArea {
                    id: noArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: BackupUsb.confirmNo()
                }
            }
        }
    }
}
