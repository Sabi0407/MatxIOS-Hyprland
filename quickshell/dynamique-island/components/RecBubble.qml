import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

/** Bulle d'enregistrement (à droite de la bulle wifi) : point rouge qui
 *  pulse (ambre fixe en pause), durée, taille du fichier, puis pause /
 *  reprise et stop. Même fond et même bord que les autres bulles. */
Rectangle {
    id: rb
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property string recTime: ""
    readonly property bool shown: !host.fullscreenMon && ScreenRec.recording
    readonly property bool capHovered: recHover.hovered
    property int row: host.flowRow("rec")
    HoverHandler { id: recHover }
    x: host.flowX("rec")
    anchors.top: parent.top
    anchors.topMargin: host.restH / 2 - height / 2 + row * 34 * host.s
    // Mêmes mesures que l'île à côté d'elle (en Barre, la bulle garde sa petite taille).
    height: host.stripBar ? (Ui.liquid ? 28 : 26) * host.s : host.restH
    width: recRow.implicitWidth + (host.stripBar ? 18 : 24) * host.s
    radius: height / 2
    visible: opacity > 0.01
    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.standard } }
    border.width: host.stripBar ? 1.5 : 0
    border.color: Ui.liquid ? "transparent" : Ui.edge
    GlassRim {}
    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.liquid ? Ui.glassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
        GradientStop { position: 1.0; color: Ui.liquid ? Ui.glassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
    }

    Row {
        id: recRow
        anchors.centerIn: parent
        spacing: 8 * host.s

        Rectangle {
            id: recDot
            anchors.verticalCenter: parent.verticalCenter
            width: 8 * host.s
            height: 8 * host.s
            radius: width / 2
            color: ScreenRec.paused ? Theme.stateMid : Theme.stateBad
            SequentialAnimation on opacity {
                running: rb.shown && !ScreenRec.paused
                loops: Animation.Infinite
                NumberAnimation { from: 1; to: 0.25; duration: Motion.ms(700); easing.type: Easing.InOutSine }
                NumberAnimation { from: 0.25; to: 1; duration: Motion.ms(700); easing.type: Easing.InOutSine }
                onRunningChanged: if (!running) recDot.opacity = 1
            }
        }
        RollText {
            anchors.verticalCenter: parent.verticalCenter
            text: rb.recTime
            color: ScreenRec.paused ? Theme.subtle : Theme.cream
            font.family: Theme.font
            font.pixelSize: Math.round((host.stripBar ? 11.5 : 15) * host.s)
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: host.fmtRecSize(ScreenRec.fileBytes)
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 10.5 * host.s
            font.features: { "tnum": 1 }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: (host.stripBar ? 16 : 24) * host.s
            height: width
            radius: width / 2
            color: Qt.alpha(Theme.cream, recPauseArea.containsMouse ? 0.2 : 0.09)
            GlyphIcon {
                anchors.centerIn: parent
                width: 11 * host.s
                height: 11 * host.s
                name: ScreenRec.paused ? "play-s" : "pause-s"
                color: recPauseArea.containsMouse ? Theme.cream : Theme.iconDim
                stroke: 1.8
            }
            MouseArea {
                id: recPauseArea
                anchors.fill: parent
                anchors.margins: -5 * host.s
                enabled: rb.shown
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ScreenRec.togglePause()
            }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: (host.stripBar ? 16 : 24) * host.s
            height: width
            radius: width / 2
            color: recStopArea.containsMouse ? Theme.stateBad : Qt.alpha(Theme.stateBad, 0.22)
            Rectangle {
                anchors.centerIn: parent
                width: 9 * host.s
                height: 9 * host.s
                radius: 2 * host.s
                color: recStopArea.containsMouse ? "white" : Theme.stateBad
            }
            MouseArea {
                id: recStopArea
                anchors.fill: parent
                anchors.margins: -5 * host.s
                enabled: rb.shown
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: ScreenRec.stop()
            }
        }
    }
}

