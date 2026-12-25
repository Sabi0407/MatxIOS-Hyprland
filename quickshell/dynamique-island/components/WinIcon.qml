import QtQuick
import "../Singletons"

/**
 * Pastille d'icône au début d'une ligne de liste (Archiver). Material : rond tonal ; verre liquide (iOS) : carré arrondi teinté
 * à la couleur d'accent, comme les icônes des Réglages iOS. `s` : échelle de la fenêtre.
 */
Rectangle {
    id: chip

    property real s: 1
    property string name: ""

    width: (Ui.material ? 36 : 30) * s
    height: width
    radius: Ui.material ? width / 2 : 8 * s
    color: Ui.material ? Ui.secondaryContainer : Qt.alpha(Theme.vermLit, 0.2)
    GlyphIcon {
        anchors.centerIn: parent
        width: (Ui.material ? 17 : 15) * chip.s
        height: width
        name: chip.name
        color: Ui.material ? Theme.cream : Theme.vermLit
        stroke: 1.7
    }
}
