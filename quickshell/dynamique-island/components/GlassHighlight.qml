import QtQuick
import "../Singletons"

/**
 * Reflet du bord haut d'une carte en verre liquide : filet clair de 1 px qui
 * s'estompe vers les côtés, à poser comme enfant d'un Rectangle arrondi
 * (déclaré avant le contenu, donc sous lui). Invisible hors verre liquide.
 */
Rectangle {
    readonly property real inset: parent && parent.radius ? parent.radius * 0.7 : 0
    visible: Ui.liquid && width > 8
    anchors.top: parent.top
    anchors.topMargin: parent && parent.border ? parent.border.width : 0
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.leftMargin: inset
    anchors.rightMargin: inset
    height: 1
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: Qt.alpha(Ui.sheen, 0) }
        GradientStop { position: 0.5; color: Ui.sheen }
        GradientStop { position: 1.0; color: Qt.alpha(Ui.sheen, 0) }
    }
}
