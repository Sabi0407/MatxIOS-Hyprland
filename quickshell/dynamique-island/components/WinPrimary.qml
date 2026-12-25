import QtQuick
import "../Singletons"

/**
 * Bouton principal des fenêtres de l'île (Archiver, Extraire, Fusionner, Annuler) : icône + texte, bulle d'aide `tip` (+ raccourci `keys`).
 * Material : bouton plein en pilule, la forme se resserre à l'appui. Verre liquide (iOS) : capsule à la couleur d'accent, texte gras,
 * qui s'enfonce légèrement à l'appui. `danger` : rouge (annuler). `dim` : indisponible. `s` : échelle de la fenêtre.
 */
Rectangle {
    id: p

    property real s: 1
    property string text: ""
    property string icon: ""
    property string tip: ""
    property string keys: ""
    property string tipAt: "above"
    property bool danger: false
    property bool dim: false
    signal clicked()

    readonly property bool mat: Ui.material
    readonly property bool lit: pa.containsMouse && !p.dim
    readonly property color accent: p.mat ? Ui.tileOn : Theme.vermLit
    readonly property color onAccent: p.mat ? Ui.tileOnText : (Theme.vermLit.hslLightness > 0.55 ? "#1d1814" : "#ffffff")
    readonly property color ink: p.danger ? (p.mat ? Qt.lighter(Theme.stateBad, 1.35) : Theme.stateBad) : p.onAccent

    width: row.implicitWidth + (p.mat ? 44 : 34) * p.s
    height: (p.mat ? 44 : 38) * p.s
    radius: p.mat ? height * (pa.pressed ? 0.3 : 0.5) : height / 2
    scale: !p.mat && pa.pressed && !p.dim ? 0.97 : 1
    opacity: p.dim ? 0.4 : 1
    color: p.danger ? (p.mat ? Ui.errorContainer : Qt.alpha(Theme.stateBad, p.lit ? 0.3 : 0.2))
                    : (p.lit ? Qt.lighter(p.accent, 1.1) : p.accent)
    Behavior on radius { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 8 * p.s
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: p.icon.length > 0
            width: 17 * p.s
            height: width
            name: p.icon
            color: p.ink
            stroke: 1.9
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: p.text
            color: p.ink
            font.family: Theme.fontUi
            font.pixelSize: 13.5 * p.s
            font.weight: p.mat ? Font.Medium : Font.DemiBold
        }
    }
    MouseArea {
        id: pa
        anchors.fill: parent
        hoverEnabled: true
        enabled: !p.dim
        cursorShape: Qt.PointingHandCursor
        onClicked: p.clicked()
    }
    HoverHandler { id: ph }
    Tooltip {
        s: p.s
        title: p.tip
        desc: p.keys
        show: ph.hovered && p.tip.length > 0
        placement: p.tipAt
        align: "right"
    }
}
