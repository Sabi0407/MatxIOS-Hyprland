import QtQuick
import "../Singletons"

/** Flèche ronde « Actualiser » posée dans un titre de page : elle tourne, en accent, tant que `busy`. */
Item {
    id: btn

    property real s: 1
    property bool busy: false
    readonly property alias hot: area.containsMouse
    signal clicked()

    width: 14 * s
    height: 14 * s

    GlyphIcon {
        id: glyph
        anchors.fill: parent
        name: "refresh"
        color: btn.busy ? Theme.vermLit : (btn.hot ? Theme.cream : Theme.subtle)
        stroke: 1.9

        RotationAnimator {
            target: glyph
            running: btn.busy
            from: 0
            to: 360
            duration: Motion.ms(1000)
            loops: Animation.Infinite
            onRunningChanged: if (!running) glyph.rotation = 0
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        anchors.margins: -6 * btn.s
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: btn.clicked()
    }
}
