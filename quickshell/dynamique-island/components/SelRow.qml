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
    /** Rayon exact (avant échelle `s`), sans passer par l'échelle de formes : coins concentriques avec la carte qui
     *  contient la liste (lanceur, presse-papiers : 22 − 12 de marge = 10). -1 = radiusPx sur l'échelle du style. */
    property real exactRadius: -1
    readonly property real r: (sr.exactRadius >= 0 ? sr.exactRadius : Ui.shape(sr.radiusPx)) * sr.s

    Rectangle {
        anchors.fill: parent
        radius: sr.r
        // Verre liquide : voile clair comme les sélections d'iOS (22/12/2026) ; l'ancienne teinte foncée faisait une ombre sur le verre.
        color: sr.selected ? (Ui.material ? Ui.deepOn : Qt.rgba(1, 1, 1, 0.16))
            : sr.hovered ? (Ui.material ? Ui.stateLayer(Theme.cream, true, false) : Qt.rgba(1, 1, 1, 0.08))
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
        anchors.leftMargin: sr.r * 0.7
        anchors.rightMargin: sr.r * 0.7
        height: 1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 0.5; color: Qt.rgba(1, 1, 1, 0.38) }
            GradientStop { position: 1.0; color: "transparent" }
        }
    }
}
