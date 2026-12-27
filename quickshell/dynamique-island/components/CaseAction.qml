import QtQuick
import "../Singletons"

/** Case d'action : icône au-dessus de son nom, comme dans le menu d'alimentation. Teinte d'accent au survol, ou en permanence si `main`. */
Case {
    id: tile

    property string glyph: ""
    property string label: ""
    /** Action principale de la page. */
    property bool main: false
    property bool dim: false

    height: 64 * s
    clickable: !dim
    lit: !dim && (hot || main)
    opacity: dim ? 0.4 : 1

    Column {
        anchors.centerIn: parent
        spacing: 7 * tile.s

        GlyphIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 21 * tile.s
            height: 21 * tile.s
            name: tile.glyph
            color: Theme.cream
            stroke: 1.9
        }
        Text {
            width: tile.width - 8 * tile.s
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: tile.label
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 10 * tile.s
            font.weight: Font.DemiBold
        }
    }
}
