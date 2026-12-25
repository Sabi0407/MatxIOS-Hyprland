// Petit bouton rond d'action sur une ligne (épingler, aperçu, texte, supprimer) : apparaît au survol de la ligne.
import QtQuick
import "../Singletons"

/**
 * `active` : état « activé » (épingle posée), teinté d'accent. `danger` : rouge au survol. `tip` : infobulle.
 * Material = pastille tonale ; verre liquide = pastille de verre avec liseré clair, qui s'enfonce à l'appui.
 */
Rectangle {
    id: ra

    property real s: 1
    property string icon: ""
    property bool danger: false
    property bool active: false
    property string tip: ""
    readonly property alias hot: area.containsMouse
    signal clicked()

    width: 22 * s
    height: 22 * s
    radius: width / 2
    color: active ? Qt.alpha(Theme.vermLit, 0.26)
        : area.containsMouse ? (danger ? Qt.alpha(Theme.stateBad, 0.24) : (Ui.material ? Ui.tonalHover : Qt.rgba(1, 1, 1, 0.22)))
        : (Ui.material ? Ui.tonal : Qt.rgba(1, 1, 1, 0.11))
    border.width: Ui.material ? 0 : 1
    border.color: active ? Qt.alpha(Theme.vermLit, 0.5) : Qt.rgba(1, 1, 1, 0.16)
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    GlyphIcon {
        anchors.centerIn: parent
        width: 12 * ra.s
        height: 12 * ra.s
        name: ra.icon
        color: ra.active ? Theme.vermLit : (ra.danger && area.containsMouse ? Theme.stateBad : (area.containsMouse ? Theme.cream : Ui.label2))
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
