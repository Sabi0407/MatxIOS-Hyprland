import QtQuick
import "../Singletons"

/** Résultat du lanceur (calcul, conversion d'unités ou de devises) : grand résultat, note, bouton « Copier ». `ok` faux : la phrase `hint` à la place. */
Case {
    id: card

    property bool ok: false
    property string display: ""
    property string note: ""
    property string hint: "Tapez un calcul"
    property bool copied: false
    signal copyClicked()

    implicitHeight: 64 * s
    clickable: ok
    onClicked: copyClicked()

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
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 14 * card.s
            }
        }
        Text {
            width: parent.width
            text: card.note
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * card.s
            elide: Text.ElideRight
        }
    }

    CaseBouton {
        id: chip
        visible: card.ok
        s: card.s
        anchors.right: parent.right
        anchors.rightMargin: 12 * card.s
        anchors.verticalCenter: parent.verticalCenter
        width: 66 * card.s
        label: card.copied ? "Copié" : "Copier"
        main: card.copied
        onClicked: card.copyClicked()
    }
}
