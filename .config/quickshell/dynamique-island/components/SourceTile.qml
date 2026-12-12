import QtQuick
import "../Singletons"

/**
 * Tuile de choix (enregistreur d'écran, capture) : icône dans une pastille
 * d'accent, titre et petite phrase. Au survol : fond teinté de l'accent,
 * pastille pleine, légère remontée. `vertical` : icône au-dessus du texte
 * (tuiles étroites de la capture) ; sinon icône à gauche.
 */
Rectangle {
    id: tile

    property real s: 1
    property string icon: ""
    property string label: ""
    property string sub: ""
    property bool vertical: false
    signal clicked()

    readonly property bool hot: area.containsMouse

    radius: (Ui.material ? Ui.shape(20) : Ui.shape(14)) * tile.s
    color: Ui.material ? (tile.hot ? Ui.tonalHover : Ui.tonal) : (tile.hot ? Qt.alpha(Theme.vermLit, 0.13) : Theme.frameBg)
    border.width: Ui.material ? 0 : 1
    border.color: tile.hot ? Qt.alpha(Theme.vermLit, 0.5) : Theme.frameBorder
    scale: area.pressed ? 0.97 : 1
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    Behavior on border.color { ColorAnimation { duration: Motion.fast } }
    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

    Rectangle {
        id: badge
        width: 34 * tile.s
        height: width
        radius: width / 2
        // Material : pastille pleine en couleur d'accent (conteneur primaire), qui se renforce au survol.
        color: Ui.material ? (tile.hot ? Qt.lighter(Ui.activeFill, 1.18) : Ui.activeFill) : (tile.hot ? Theme.vermLit : Qt.alpha(Theme.vermLit, 0.14))
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        x: tile.vertical ? (tile.width - width) / 2 : 12 * tile.s
        y: tile.vertical ? 11 * tile.s : (tile.height - height) / 2

        GlyphIcon {
            anchors.centerIn: parent
            width: 17 * tile.s
            height: 17 * tile.s
            name: tile.icon
            color: Ui.material ? Ui.activeText : (tile.hot ? Theme.cardBot : Theme.vermLit)
            stroke: 1.8
        }
    }

    Column {
        anchors.left: tile.vertical ? parent.left : badge.right
        anchors.leftMargin: tile.vertical ? 6 * tile.s : 11 * tile.s
        anchors.right: parent.right
        anchors.rightMargin: tile.vertical ? 6 * tile.s : 10 * tile.s
        anchors.top: tile.vertical ? badge.bottom : undefined
        anchors.topMargin: tile.vertical ? 7 * tile.s : 0
        anchors.verticalCenter: tile.vertical ? undefined : parent.verticalCenter
        spacing: 2 * tile.s

        Text {
            width: parent.width
            horizontalAlignment: tile.vertical ? Text.AlignHCenter : Text.AlignLeft
            text: tile.label
            elide: Text.ElideRight
            color: tile.hot ? Theme.bright : Theme.cream
            font.family: Theme.font
            font.pixelSize: (Ui.material ? 13 : 12) * tile.s
            font.weight: Font.Bold
        }
        Text {
            visible: tile.sub.length > 0
            width: parent.width
            horizontalAlignment: tile.vertical ? Text.AlignHCenter : Text.AlignLeft
            text: tile.sub
            elide: Text.ElideRight
            color: Ui.material ? Theme.subtle : Theme.faint
            font.family: Theme.font
            font.pixelSize: (Ui.material ? 10.5 : 9.5) * tile.s
        }
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: tile.clicked()
    }
}
