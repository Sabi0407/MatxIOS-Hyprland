import QtQuick
import "../Singletons"

/** Petit bouton d'action sur une ligne (épingler, aperçu, texte, supprimer). `active` : en accent. `danger` : rouge au survol. `tip` : infobulle. */
Rectangle {
    id: ra

    property real s: 1
    property string icon: ""
    property bool danger: false
    property bool active: false
    /** Posé sur une ligne en accent : icône claire. */
    property bool onAccent: false
    property string tip: ""
    readonly property alias hot: area.containsMouse
    signal clicked()

    width: 24 * s
    height: 24 * s
    radius: 8 * s
    color: danger && hot ? Qt.alpha(Theme.stateBad, 0.30) : Qt.alpha(active && !onAccent ? Theme.vermLit : Theme.cream, hot ? 0.24 : (active ? 0.30 : 0.11))
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    GlyphIcon {
        anchors.centerIn: parent
        width: 12 * ra.s
        height: 12 * ra.s
        name: ra.icon
        color: ra.active && !ra.onAccent ? Theme.vermLit : (ra.danger && area.containsMouse ? Theme.stateBad : Theme.cream)
        stroke: 1.9
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }
    transform: PressScale { item: ra; pressed: area.pressed }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -3 * ra.s
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: ra.clicked()
    }
    InfoTip { anchors.fill: parent; title: ra.tip; show: area.containsMouse && ra.tip.length > 0 }
}
