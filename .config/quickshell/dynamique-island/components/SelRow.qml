// Fond d'une ligne de liste de l'île (lanceur, presse-papiers) : un seul dessin pour la ligne sélectionnée et la ligne survolée.
import QtQuick
import "../Singletons"

/**
 * Material        sélection = aplat de la palette (deepOn), survol = couche d'état de 8 % ;
 * verre liquide   sélection = verre teinté d'accent, liseré clair et reflet fin en haut ; survol = voile clair.
 * Même rayon (Ui.rRow) pour toutes les listes : plus de rayon 8 d'un côté et 16 de l'autre, plus de barre d'accent
 * dans l'une et de remplissage plein dans l'autre.
 */
Item {
    id: sr

    property real s: 1
    property bool selected: false
    property bool hovered: false
    /** Rayon avant échelle `s` (suit l'échelle de formes du style). */
    property real radiusPx: Ui.rRow

    Rectangle {
        anchors.fill: parent
        radius: Ui.shape(sr.radiusPx) * sr.s
        color: sr.selected ? (Ui.material ? Ui.deepOn : Ui.tileOn)
            : sr.hovered ? (Ui.material ? Ui.stateLayer(Theme.cream, true, false) : Qt.rgba(1, 1, 1, 0.07))
            : "transparent"
        border.width: !Ui.material && sr.selected ? 1 : 0
        border.color: Ui.tileOnEdge
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }
    // Verre : reflet fin sur le bord haut de la ligne sélectionnée.
    Rectangle {
        visible: !Ui.material && sr.selected
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: Ui.shape(sr.radiusPx) * sr.s * 0.7
        anchors.rightMargin: Ui.shape(sr.radiusPx) * sr.s * 0.7
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.38) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
}
