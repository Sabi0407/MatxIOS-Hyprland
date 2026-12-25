// Petite touche de clavier (↵, ⌃1…) affichée sur la ligne sélectionnée ou au survol : rappelle quelle touche agit.
import QtQuick
import "../Singletons"

Rectangle {
    id: cap

    property real s: 1
    property string text: "↵"
    property bool accent: false

    implicitWidth: Math.max(height * 1.1, label.implicitWidth + 11 * s)
    implicitHeight: 18 * s
    width: implicitWidth
    height: implicitHeight
    radius: Ui.material ? 6 * s : 7 * s
    color: accent ? Qt.alpha(Theme.vermLit, 0.22) : (Ui.material ? Qt.alpha(Theme.cream, 0.14) : Qt.rgba(1, 1, 1, 0.14))
    border.width: Ui.material ? 0 : 1
    border.color: Qt.rgba(1, 1, 1, 0.22)

    Text {
        id: label
        anchors.centerIn: parent
        text: cap.text
        color: cap.accent ? Theme.vermLit : Theme.cream
        font.family: Theme.font
        font.pixelSize: 10.5 * cap.s
        font.weight: Font.DemiBold
    }
}
