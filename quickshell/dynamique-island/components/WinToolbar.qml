import QtQuick
import "../Singletons"

/**
 * Rangée de boutons ronds (WinBtn) à droite de l'en-tête des fenêtres de l'île. Material : boutons tonals séparés.
 * Verre liquide (iOS) : une seule capsule de verre qui les réunit (mettre `bar: true` sur chaque WinBtn). `s` : échelle de la fenêtre.
 */
Item {
    id: bar

    property real s: 1
    default property alias content: row.data

    width: row.implicitWidth + (Ui.material ? 0 : 8 * s)
    height: row.implicitHeight + (Ui.material ? 0 : 8 * s)

    Rectangle {
        visible: !Ui.material
        anchors.fill: parent
        radius: height / 2
        color: Ui.card
        border.width: 1
        border.color: Ui.cardRim
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: (Ui.material ? 8 : 2) * bar.s
    }
}
