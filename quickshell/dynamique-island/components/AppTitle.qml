import QtQuick
import "../Singletons"

/**
 * Titre des applis de l'île (Archiver, Doublons, Git), même
 * DA que la fenêtre Réglages : icône dans une pastille d'accent, titre en
 * gras, phrase d'état en dessous. `large` (style iOS des fenêtres Archiver et
 * Fusion) : grand titre sans pastille d'icône.
 */
Row {
    id: t

    property real s: 1
    property string icon: ""
    property string title: ""
    property string subtitle: ""
    property real maxW: 0
    property bool large: false

    spacing: (t.large ? 0 : 12) * t.s

    Rectangle {
        visible: !t.large
        anchors.verticalCenter: parent.verticalCenter
        width: 38 * t.s
        height: width
        radius: Ui.shape(12) * t.s
        color: Qt.alpha(Ui.colorOf("outils"), 0.2)
        GlyphIcon {
            anchors.centerIn: parent
            width: 19 * t.s
            height: 19 * t.s
            name: t.icon
            color: Ui.colorOf("outils")
            stroke: 1.8
        }
    }
    Column {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 3 * t.s
        Text {
            text: t.title
            color: Theme.bright
            font.family: Theme.fontUi
            font.pixelSize: (t.large ? 26 : 19) * t.s
            font.weight: Font.Bold
        }
        Text {
            visible: t.subtitle.length > 0
            text: t.subtitle
            elide: Text.ElideRight
            width: t.maxW > 0 ? Math.min(implicitWidth, t.maxW) : implicitWidth
            color: Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 11 * t.s
        }
    }
}
