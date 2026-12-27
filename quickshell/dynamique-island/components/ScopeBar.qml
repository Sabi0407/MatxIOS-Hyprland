import QtQuick
import "../Singletons"

/**
 * Préfixes du lanceur (#, @, >, /, !) en petites cases : icône et nom. `model` : [{ k: préfixe, t: nom, g: glyphe }].
 * Quand tout ne tient pas dans la largeur, seule la case survolée montre son nom.
 */
Item {
    id: bar

    property real s: 1
    property var model: []
    signal picked(string key)

    implicitHeight: 28 * s
    height: implicitHeight

    readonly property real iconW: 32 * s
    /** Marge, icône, nom, préfixe, marge ; une rangée invisible mesure le total. */
    function openWidth(labelW, prefixW) { return 26 * s + labelW + 5 * s + prefixW + 9 * s; }
    readonly property bool allOpen: measure.implicitWidth <= width

    component Label: Text {
        font.family: Theme.font
        font.pixelSize: 10.5 * bar.s
        font.weight: Font.DemiBold
    }

    Row {
        id: measure
        visible: false
        spacing: row.spacing
        Repeater {
            model: bar.model
            Item {
                required property var modelData
                width: bar.openWidth(name.implicitWidth, key.implicitWidth)
                height: 1
                Label { id: name; text: parent.modelData.t }
                Label { id: key; text: parent.modelData.k }
            }
        }
    }

    Row {
        id: row
        spacing: 6 * bar.s

        Repeater {
            model: bar.model

            Case {
                id: chip
                required property var modelData
                readonly property bool open: bar.allOpen || hot
                s: bar.s
                width: open ? bar.openWidth(name.implicitWidth, key.implicitWidth) : bar.iconW
                height: bar.height
                radius: 10 * bar.s
                clip: grow.running
                clickable: true
                onClicked: bar.picked(chip.modelData.k)
                Behavior on width { NumberAnimation { id: grow; duration: Motion.ms(180); easing.type: Easing.OutCubic } }

                GlyphIcon {
                    id: glyph
                    x: chip.open ? 9 * bar.s : (bar.iconW - width) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12 * bar.s
                    height: 12 * bar.s
                    name: chip.modelData.g
                    color: Theme.cream
                    stroke: 1.9
                    forceMaterial: true
                }
                Label {
                    id: name
                    x: 26 * bar.s
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: chip.open ? 1 : 0
                    text: chip.modelData.t
                    color: Theme.cream
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
                Label {
                    id: key
                    anchors.right: parent.right
                    anchors.rightMargin: 9 * bar.s
                    anchors.verticalCenter: parent.verticalCenter
                    opacity: chip.open ? 1 : 0
                    text: chip.modelData.k
                    color: Theme.subtle
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }
            }
        }
    }
}
