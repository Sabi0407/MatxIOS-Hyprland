import QtQuick
import "../Singletons"

/** Puce d'une notification : pictogramme et / ou texte (« Répondre », « Ouvrir le lien », « 1 h »…). */
Rectangle {
    id: root

    property real s: 1
    property string label: ""
    property string icon: ""
    signal clicked()

    implicitHeight: Ui.chipH * s
    implicitWidth: label.length > 0 ? row.implicitWidth + 22 * s : implicitHeight
    radius: height / 2
    color: Qt.alpha(Theme.vermLit, area.containsMouse ? 0.25 : 0.14)
    border.width: 1
    border.color: Qt.alpha(Theme.vermLit, 0.45)
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 5 * root.s
        GlyphIcon {
            visible: root.icon.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: (root.label.length > 0 ? 10 : 12) * root.s
            height: width
            name: root.icon
            color: Theme.vermLit
            stroke: 1.8
        }
        Text {
            visible: root.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 10 * root.s
            font.weight: Font.DemiBold
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
