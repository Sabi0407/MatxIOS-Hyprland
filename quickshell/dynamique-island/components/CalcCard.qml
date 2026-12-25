// Carte de résultat du lanceur (calcul, conversion d'unités ou de devises) : grand résultat, note, puce « Copier ».
import QtQuick
import "../Singletons"

/**
 * Material        conteneur tonal teinté d'accent, puce Copier tonale ;
 * verre liquide   carte de verre (voile clair, liseré), puce de verre.
 * `ok` faux : la carte reste affichée (mode calcul rapide) avec `hint` à la place du résultat.
 */
Item {
    id: card

    property real s: 1
    property bool ok: false
    property string display: ""
    property string note: ""
    property string hint: "Tapez un calcul"
    property bool copied: false
    signal copyClicked()

    implicitHeight: 64 * s

    Rectangle {
        anchors.fill: parent
        radius: Ui.shape(16) * card.s
        color: Ui.material ? Qt.alpha(Theme.vermLit, 0.13) : Qt.rgba(1, 1, 1, 0.09)
        border.width: Ui.material ? 0 : 1
        border.color: Ui.cardRim
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: card.ok ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (card.ok) card.copyClicked()
    }

    IconTile {
        id: tile
        anchors.left: parent.left
        anchors.leftMargin: 12 * card.s
        anchors.verticalCenter: parent.verticalCenter
        s: card.s
        size: 38
        glyph: "calculator"
        tint: Theme.vermLit
    }

    Column {
        anchors.left: tile.right
        anchors.leftMargin: 11 * card.s
        anchors.right: chip.visible ? chip.left : parent.right
        anchors.rightMargin: 10 * card.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1 * card.s

        Item {
            width: parent.width
            height: 30 * card.s
            RollText {
                visible: card.ok
                anchors.verticalCenter: parent.verticalCenter
                text: card.ok ? card.display : ""
                color: Theme.bright
                font.family: Theme.font
                font.pixelSize: Math.round(24 * card.s)
                font.weight: Font.Bold
                transformOrigin: Item.Left
                scale: implicitWidth > 0 ? Math.min(1, parent.width / implicitWidth) : 1
            }
            Text {
                visible: !card.ok
                anchors.verticalCenter: parent.verticalCenter
                text: card.hint
                color: Ui.label3
                font.family: Theme.font
                font.pixelSize: 14 * card.s
            }
        }
        Text {
            width: parent.width
            text: card.note
            color: Ui.label3
            font.family: Theme.font
            font.pixelSize: 10.5 * card.s
            elide: Text.ElideRight
        }
    }

    // Puce « Copier » : devient « Copié » avec une coche verte une fois la valeur dans le presse-papiers.
    Rectangle {
        id: chip
        visible: card.ok
        anchors.right: parent.right
        anchors.rightMargin: 12 * card.s
        anchors.verticalCenter: parent.verticalCenter
        height: 26 * card.s
        width: chipRow.implicitWidth + 20 * card.s
        radius: Ui.material ? Ui.shape(8) * card.s : height / 2
        color: card.copied ? Qt.alpha(Theme.stateGood, 0.26)
            : chipArea.containsMouse ? (Ui.material ? Ui.tonalHover : Qt.rgba(1, 1, 1, 0.22))
            : (Ui.material ? Ui.tonal : Qt.rgba(1, 1, 1, 0.12))
        border.width: Ui.material ? 0 : 1
        border.color: card.copied ? Qt.alpha(Theme.stateGood, 0.55) : Qt.rgba(1, 1, 1, 0.18)
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 5 * card.s
            GlyphIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: 12 * card.s
                height: 12 * card.s
                name: card.copied ? "check" : "clipboard"
                color: card.copied ? Theme.stateGood : Theme.cream
                stroke: 2
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: card.copied ? "Copié" : "Copier"
                color: card.copied ? Theme.stateGood : Theme.cream
                font.family: Theme.font
                font.pixelSize: 11 * card.s
                font.weight: Font.DemiBold
            }
        }
        transform: PressScale { item: chip; pressed: chipArea.pressed }
        MouseArea {
            id: chipArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: card.copyClicked()
        }
    }
}
