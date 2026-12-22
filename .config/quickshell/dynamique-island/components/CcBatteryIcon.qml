import QtQuick
import "../Singletons"


Item {
    id: cb
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property color battColor: Battery.pct >= 50 ? Theme.stateGood : (Battery.pct >= 30 ? Theme.stateMid : Theme.stateBad)
    Behavior on battColor { ColorAnimation { duration: Motion.standard } }
    visible: Battery.present
    Item {
        anchors.centerIn: parent
        width: 20 * host.s
        height: 17 * host.s
        Rectangle {
            id: cbBody
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: 16 * host.s
            height: 9 * host.s
            radius: 2 * host.s
            color: "transparent"
            border.width: 1.3
            border.color: cb.battColor
            Rectangle {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 1.6 * host.s
                width: Math.max(0, (parent.width - 3.2 * host.s) * Math.max(0, Math.min(1, Battery.pct / 100)))
                height: parent.height - 3.2 * host.s
                radius: 1 * host.s
                color: cb.battColor
                visible: !Battery.charging
            }
            GlyphIcon {
                anchors.centerIn: parent
                visible: Battery.charging
                width: 8 * host.s
                height: 8 * host.s
                name: "bolt"
                color: Theme.cream
                stroke: 1.8
            }
        }
        Rectangle {
            anchors.left: cbBody.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: 0.6 * host.s
            width: 1.6 * host.s
            height: 4 * host.s
            radius: 0.8 * host.s
            color: cb.battColor
        }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: host.setWifiCardView("battery")
    }
}
