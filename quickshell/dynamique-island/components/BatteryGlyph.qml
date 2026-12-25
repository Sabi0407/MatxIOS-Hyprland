import QtQuick
import "../Singletons"

/**
 * Logo de batterie dynamique (remplace le pourcentage dans la barre) : la pile se remplit selon le niveau,
 * change de couleur (vert dès 50 %, orange dès 30 %, rouge en dessous, même échelle que la carte batterie)
 * et affiche un éclair en charge. Le détail (pourcentage, durée) reste dans la carte batterie, au clic.
 */
Item {
    id: bg
    property real s: 1
    readonly property real frac: Math.max(0, Math.min(1, Battery.pct / 100))
    readonly property color col: Battery.pct >= 50 ? Theme.stateGood : (Battery.pct >= 30 ? Theme.stateMid : Theme.stateBad)

    implicitWidth: 20 * s
    implicitHeight: 11 * s
    width: implicitWidth
    height: implicitHeight
    visible: Battery.present

    Rectangle {
        id: body
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        width: 17 * bg.s
        height: 10 * bg.s
        radius: 2.5 * bg.s
        color: "transparent"
        border.width: 1.3
        border.color: bg.col
        Behavior on border.color { ColorAnimation { duration: Motion.standard } }

        // Remplissage : suit le niveau, reste visible (légèrement estompé) en charge pour que l'éclair se lise.
        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 1.8 * bg.s
            width: Math.max(1.5 * bg.s, (parent.width - 3.6 * bg.s) * bg.frac)
            height: parent.height - 3.6 * bg.s
            radius: 1.2 * bg.s
            color: bg.col
            opacity: Battery.charging ? 0.45 : 1
            Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: Motion.standard } }
        }

        GlyphIcon {
            visible: Battery.charging
            anchors.centerIn: parent
            width: 8 * bg.s
            height: 8 * bg.s
            name: "bolt"
            color: Theme.cream
            stroke: 1.8
        }
    }
    // Téton
    Rectangle {
        anchors.left: body.right
        anchors.leftMargin: 0.7 * bg.s
        anchors.verticalCenter: parent.verticalCenter
        width: 1.8 * bg.s
        height: 4.5 * bg.s
        radius: 1 * bg.s
        color: bg.col
        opacity: 0.8
    }
}
