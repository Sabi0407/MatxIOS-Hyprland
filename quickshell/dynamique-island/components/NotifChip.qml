import QtQuick
import "../Singletons"

/** Bouton d'une notification (« Répondre », « Ouvrir le lien », « 1 h »…) : pictogramme et / ou texte. `main` : action principale, en accent ; `warn` : à confirmer, en rouge. */
Rectangle {
    id: root

    property real s: 1
    property string label: ""
    property string icon: ""
    property bool main: false
    property bool warn: false
    signal clicked()

    readonly property color ink: warn ? Theme.stateBad : main ? Ui.activeText : Theme.cream

    implicitHeight: Ui.chipH * s
    implicitWidth: label.length > 0 ? row.implicitWidth + 22 * s : implicitHeight
    radius: 10 * s
    color: warn ? Qt.alpha(Theme.stateBad, area.containsMouse ? 0.34 : 0.22)
        : main ? (area.containsMouse ? Qt.lighter(Ui.activeFill, 1.15) : Ui.activeFill)
        : Qt.alpha(Theme.cream, area.containsMouse ? 0.20 : 0.11)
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
            color: root.ink
            stroke: 1.8
        }
        Text {
            visible: root.label.length > 0
            anchors.verticalCenter: parent.verticalCenter
            text: root.label
            color: root.ink
            font.family: Theme.font
            font.pixelSize: 10 * root.s
            font.weight: Font.DemiBold
        }
    }
    transform: PressScale { item: root; pressed: area.pressed }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
