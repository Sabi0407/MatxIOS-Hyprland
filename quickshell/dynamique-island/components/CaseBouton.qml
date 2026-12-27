import QtQuick
import "../Singletons"

/** Bouton posé dans une case (Déconnecter, Confirmer…) : voile clair sans contour, ou couleur d'accent pour l'action principale (`main`). */
Rectangle {
    id: btn

    property real s: 1
    property string label: ""
    property bool main: false
    property bool dim: false
    signal clicked()

    height: 32 * s
    radius: 10 * s
    opacity: dim ? 0.4 : 1
    color: main ? (area.containsMouse ? Qt.lighter(Ui.activeFill, 1.15) : Ui.activeFill) : Qt.alpha(Theme.cream, area.containsMouse ? 0.20 : 0.11)
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    Text {
        anchors.centerIn: parent
        text: btn.label
        color: btn.main ? Ui.activeText : Theme.cream
        font.family: Theme.font
        font.pixelSize: 11 * btn.s
        font.weight: Font.DemiBold
    }
    transform: PressScale { item: btn; pressed: area.pressed && !btn.dim }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: !btn.dim
        cursorShape: btn.dim ? Qt.ArrowCursor : Qt.PointingHandCursor
        // Grisé, il garde le clic pour lui : la case dessous ne doit pas réagir à sa place.
        onClicked: if (!btn.dim) btn.clicked()
    }
}
