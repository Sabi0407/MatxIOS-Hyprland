// État vide d'une liste (presse-papiers vide, aucun résultat…) : une icône dans sa tuile, un titre, une phrase d'aide.
import QtQuick
import "../Singletons"

Column {
    id: es

    property real s: 1
    property string glyph: "search"
    property string title: ""
    property string hint: ""
    property bool compact: false

    width: Math.min(parent ? parent.width : 260 * s, 260 * s)
    spacing: (compact ? 4 : 7) * s

    IconTile {
        anchors.horizontalCenter: parent.horizontalCenter
        s: es.s
        size: es.compact ? 28 : 40
        glyph: es.glyph
    }
    Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        text: es.title
        color: Ui.label2
        font.family: Theme.font
        font.pixelSize: (es.compact ? 11.5 : 12.5) * es.s
        font.weight: Font.DemiBold
        wrapMode: Text.WordWrap
    }
    Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        visible: es.hint.length > 0
        text: es.hint
        color: Ui.label3
        font.family: Theme.font
        font.pixelSize: 10.5 * es.s
        wrapMode: Text.WordWrap
    }
}
