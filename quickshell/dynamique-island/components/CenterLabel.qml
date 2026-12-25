import QtQuick
import "../Singletons"

/** Intitulé de section des cartes du centre de l'île (petites capitales, discret). */
Item {
    id: lab

    property real s: 1
    property string text: ""

    width: parent ? parent.width : 0
    height: 24 * lab.s

    Text {
        anchors.left: parent.left
        anchors.leftMargin: 14 * lab.s
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 3 * lab.s
        text: lab.text
        color: Theme.faint
        font.family: Theme.font
        font.pixelSize: 10 * lab.s
        font.weight: Font.Medium
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 1 * lab.s
    }
}
