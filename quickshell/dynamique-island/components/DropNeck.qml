// Effet goutte (Bubble) : un col qui relie la pilule à la bulle pendant qu'elle s'en détache ou s'y refond.
import QtQuick
import "../Singletons"

Rectangle {
    id: neck

    property var host: null
    property var bubble: null
    property bool leftSide: false

    readonly property real p: bubble ? Math.max(0, Math.min(1, bubble.pop)) : 0
    readonly property real centre: bubble ? bubble.x + bubble.width / 2 : 0

    visible: p > 0.02 && p < 0.97
    x: leftSide ? centre : host.width - 8 * host.s
    width: Math.max(0, leftSide ? 8 * host.s - centre : centre - host.width + 8 * host.s)
    height: 20 * host.s * Math.sin(p * Math.PI)
    y: host.restH / 2 - height / 2
    color: Theme.cardTop
}
