import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

/**
 * Alerte batterie faible (voir batteryAlertPct plus haut) : l'île elle-même devient la carte (mode « battalert »), comme une
 * notification ; ne disparaît que sur un clic explicite sur OK — jamais de minuterie d'expiration.
 */
Item {
    id: ba
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    z: 10
    anchors.horizontalCenter: parent.horizontalCenter
    y: 0
    opacity: host.mode === "battalert" ? Math.pow(host.morphCloseness, 1.3) : 0
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    width: 260 * host.s
    height: batteryAlertContent.implicitHeight + 24 * host.s

    Column {
        id: batteryAlertContent
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12 * host.s
        spacing: 12 * host.s

        Row {
            width: parent.width
            spacing: 10 * host.s

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 30 * host.s
                height: 30 * host.s
                radius: width / 2
                color: Theme.vermLit

                GlyphIcon {
                    anchors.centerIn: parent
                    width: 16 * host.s
                    height: 16 * host.s
                    name: "battery-low"
                    color: Theme.cream
                    stroke: 1.9
                }
            }

            Column {
                width: parent.width - 40 * host.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * host.s

                Text {
                    text: host.batteryAlertTitle
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 12.5 * host.s
                    font.weight: Font.DemiBold
                }
                Text {
                    width: parent.width
                    text: host.batteryAlertPct + "% restant"
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * host.s
                    elide: Text.ElideRight
                }
            }
        }

        Rectangle {
            width: parent.width
            height: 30 * host.s
            radius: 12 * host.s
            color: batteryAlertOkArea.containsMouse ? Theme.frameBorder : Theme.frameBg
            border.width: 1
            border.color: Theme.frameBorder

            Text {
                anchors.centerIn: parent
                text: "OK"
                color: Theme.cream
                font.family: Theme.font
                font.weight: Font.DemiBold
                font.pixelSize: 11 * host.s
            }
            MouseArea {
                id: batteryAlertOkArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    host.ackFloor = host.batteryAlertPct;
                    host.batteryAlertPct = 0;
                }
            }
        }
    }
}

