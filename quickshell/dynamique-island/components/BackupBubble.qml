import QtQuick
import "../Singletons"

/**
 * Rappel de sauvegarde USB : plus de 7 jours depuis la dernière sauvegarde
 * réussie (BackupUsb.lastOk) → « Sauvegarde : 9 j ». Clic : ouvre la page
 * Sauvegarde USB de l'île.
 */
Capsule {
    id: bb

    signal activated()
    width: row.implicitWidth + 18 * s

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 6 * bb.s
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 11 * bb.s
            height: 11 * bb.s
            name: "usb"
            color: Theme.stateMid
            stroke: 1.8
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: BackupUsb.lastOk ? "Sauvegarde : " + Math.floor(BackupUsb.ageDays) + " j" : "Aucune sauvegarde"
            color: area.containsMouse ? Theme.cream : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * bb.s
            font.weight: Font.DemiBold
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: bb.shown
        cursorShape: Qt.PointingHandCursor
        onClicked: bb.activated()
    }
}
