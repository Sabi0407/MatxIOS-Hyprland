import QtQuick
import "../Singletons"

/**
 * Qui regarde Jellyfin : capsule "▶ Kai · Breaking Bad S2E3" (+N si
 * plusieurs). Au survol, elle se déplie vers le bas en liste : utilisateur,
 * titre, appareil, Direct / Transcodage, progression.
 */
Capsule {
    id: wb

    shown: JellyWatch.count > 0
    readonly property var first: JellyWatch.count > 0 ? JellyWatch.sessions[0] : null
    readonly property bool hovered: area.containsMouse
    readonly property real openW: 250 * s

    width: hovered ? Math.max(openW, head.implicitWidth + 18 * s) : head.implicitWidth + 18 * s
    height: hovered ? baseH + list.implicitHeight + 8 * s : baseH
    clip: true
    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: wb.shown
    }

    Row {
        id: head
        x: 9 * wb.s
        height: wb.baseH
        spacing: 6 * wb.s
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 10 * wb.s
            height: 10 * wb.s
            name: wb.first && wb.first.paused ? "pause-s" : "play-s"
            color: Theme.vermLit
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: wb.first ? wb.first.user : ""
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * wb.s
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 150 * wb.s)
            elide: Text.ElideRight
            text: wb.first ? (wb.first.sub || wb.first.title) : ""
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * wb.s
        }
        Text {
            visible: JellyWatch.count > 1
            anchors.verticalCenter: parent.verticalCenter
            text: "+" + (JellyWatch.count - 1)
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 10 * wb.s
            font.weight: Font.DemiBold
        }
    }

    // ── Détail au survol
    Column {
        id: list
        y: wb.baseH
        x: 10 * wb.s
        width: wb.width - 20 * wb.s
        spacing: 8 * wb.s
        opacity: wb.hovered ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Rectangle { width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }
        Repeater {
            model: JellyWatch.sessions
            delegate: Column {
                required property var modelData
                width: list.width
                spacing: 3 * wb.s
                Item {
                    width: parent.width
                    height: tTitle.implicitHeight
                    Text {
                        id: tTitle
                        width: parent.width - tag.width - 6 * wb.s
                        elide: Text.ElideRight
                        text: modelData.user + " · " + modelData.title
                        color: Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 10.5 * wb.s
                        font.weight: Font.DemiBold
                    }
                    Text {
                        id: tag
                        anchors.right: parent.right
                        anchors.baseline: tTitle.baseline
                        text: modelData.transcode ? "TRANSCODAGE" : "DIRECT"
                        color: modelData.transcode ? Theme.stateMid : Theme.stateGood
                        font.family: Theme.font
                        font.pixelSize: 10 * wb.s
                        font.weight: Font.DemiBold
                        font.letterSpacing: 0.6 * wb.s
                    }
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    text: (modelData.sub ? modelData.sub + " · " : "") + modelData.device
                        + (modelData.paused ? " · en pause" : "")
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 10 * wb.s
                }
                Rectangle {
                    width: parent.width
                    height: 3 * wb.s
                    radius: height / 2
                    color: Theme.cardBot
                    Rectangle {
                        width: parent.width * modelData.pct / 100
                        height: parent.height
                        radius: parent.radius
                        color: modelData.paused ? Theme.subtle : Theme.vermLit
                    }
                }
            }
        }
    }
}
