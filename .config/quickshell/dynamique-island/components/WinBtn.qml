import QtQuick
import "../Singletons"

/**
 * Bouton rond à icône des fenêtres de l'île (Archiver, Fusion vidéo, Renommer une série) : bulle d'aide `tip` (+ raccourci `keys`),
 * `primary` = accent, `danger` = rouge au survol, `dim` = indisponible. `s` : échelle de la fenêtre qui l'utilise.
 * Deux visages : Material = rond « tonal » plein, sans bord (accent plein pour `primary`) ; verre liquide (iOS) = rond de verre
 * à bord fin. `bar` : placé dans une WinToolbar, il perd son fond et son bord en style iOS (la capsule les porte).
 */
Rectangle {
    id: b

    property real s: 1
    property string tip: ""
    property string keys: ""
    property string icon: ""
    property bool primary: false
    property bool danger: false
    property bool dim: false
    property bool bar: false
    property string tipAt: "below"
    signal clicked()

    readonly property bool mat: Ui.material
    readonly property bool lit: ba.containsMouse && !b.dim
    width: (b.mat ? 38 : (b.bar ? 30 : 32)) * b.s
    height: width
    radius: height / 2
    opacity: b.dim ? 0.35 : 1
    color: b.mat
        ? (b.primary ? (b.lit ? Ui.tileOnHover : Ui.tileOn)
                     : (b.danger && b.lit ? Ui.errorContainer : (b.lit ? Ui.tonalHover : Ui.tonal)))
        : (b.primary ? Qt.alpha(Theme.vermLit, b.lit ? 0.32 : 0.2)
                     : (b.lit ? Theme.frameBg : "transparent"))
    border.width: b.mat || (b.bar && !b.primary) ? 0 : 1
    border.color: b.primary ? Qt.alpha(Theme.vermLit, 0.6) : Theme.frameBorder
    Behavior on color { ColorAnimation { duration: Motion.fast } }
    GlyphIcon {
        anchors.centerIn: parent
        width: (b.mat ? 16 : 14) * b.s
        height: width
        name: b.icon
        color: b.danger && b.lit ? Theme.stateBad
             : b.mat ? (b.primary ? Ui.tileOnText : Theme.cream)
             : (b.primary ? Theme.vermLit : (b.lit ? Theme.cream : Theme.iconDim))
        stroke: 1.8
    }
    MouseArea {
        id: ba
        anchors.fill: parent
        hoverEnabled: true
        enabled: !b.dim
        cursorShape: Qt.PointingHandCursor
        onClicked: b.clicked()
    }
    HoverHandler { id: bh }
    Tooltip {
        s: b.s
        title: b.tip
        desc: b.keys
        show: bh.hovered && b.tip.length > 0
        placement: b.tipAt
        align: "right"
    }
}
