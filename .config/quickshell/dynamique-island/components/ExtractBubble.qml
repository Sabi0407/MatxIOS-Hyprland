import QtQuick
import "../Singletons"

/**
 * Bulle « Extraction » (Thunar → Extraire ici, voir Archiver) : une extraction d'archive en cours.
 * Repliée : boîte + nom (ou « N archives ») + « 42 % · 1 min ». Elle disparaît d'elle-même à la fin
 * (la notification « Extraction terminée » prend le relais). Au survol : barre de progression
 * (en onde en style Material), pause / reprise et annulation. Un clic ouvre la petite fenêtre
 * Extraction (mot de passe, détail).
 */
Capsule {
    id: eb

    signal openWindow()

    readonly property bool active: Archiver.running && Archiver.lastExtract
    waveAnimated: false
    readonly property bool expanded: hh.hovered && active
    readonly property real openW: 240 * s
    readonly property string label: Archiver.items.length > 1 ? Archiver.items.length + " archives"
        : (Archiver.currentName.length > 0 ? Archiver.currentName
        : (Archiver.items.length > 0 ? Archiver.items[0].name : "Extraction"))
    readonly property string info: Archiver.paused ? "En pause"
        : Archiver.pct + " %" + (Archiver.eta >= 0 ? " · " + Archiver.fmtDur(Archiver.eta) : "")

    width: expanded ? Math.max(openW, head.implicitWidth + 18 * s) : head.implicitWidth + 18 * s
    height: expanded ? baseH + detail.implicitHeight + 10 * s : baseH
    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    HoverHandler { id: hh }

    Row {
        id: head
        x: 9 * eb.s
        height: eb.baseH
        spacing: 7 * eb.s

        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 12 * eb.s
            height: 12 * eb.s
            name: "archive"
            color: Archiver.paused ? Theme.iconDim : Theme.vermLit
            stroke: 1.9
            // Icône fixe : plus de pulsation (demande du 31/10/2026).
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 140 * eb.s)
            elide: Text.ElideMiddle
            text: eb.label
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * eb.s
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: eb.info
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * eb.s
            font.features: { "tnum": 1 }
        }
    }
    /** Clic sur la ligne repliée : ouvre la fenêtre Extraction. */
    MouseArea {
        x: 0
        y: 0
        width: eb.width
        height: eb.baseH
        enabled: eb.shown
        cursorShape: Qt.PointingHandCursor
        onClicked: eb.openWindow()
    }

    // ── Détail au survol
    Column {
        id: detail
        y: eb.baseH
        x: 12 * eb.s
        width: eb.width - 24 * eb.s
        spacing: 6 * eb.s
        visible: opacity > 0.01
        opacity: eb.expanded ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Rectangle { width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }

        WavyBar {
            visible: Ui.material
            width: parent.width
            height: 10 * eb.s
            s: eb.s
            value: Math.min(1, Archiver.pct / 100)
            fill: Archiver.paused ? Theme.subtle : Theme.vermLit
            flowing: !Archiver.paused
            animated: false
        }
        Rectangle {
            visible: !Ui.material
            width: parent.width
            height: 3 * eb.s
            radius: height / 2
            color: Theme.cardBot
            Rectangle {
                width: parent.width * Math.min(1, Archiver.pct / 100)
                height: parent.height
                radius: parent.radius
                color: Archiver.paused ? Theme.subtle : Theme.vermLit
                Behavior on width { NumberAnimation { duration: Motion.standard } }
            }
        }

        Row {
            spacing: 6 * eb.s
            Repeater {
                model: [{ icon: Archiver.paused ? "play-s" : "pause-s", label: Archiver.paused ? "Reprendre" : "Pause", act: 0 },
                        { icon: "close", label: "Annuler", act: 1 }]
                delegate: Rectangle {
                    id: btn
                    required property var modelData
                    width: btnRow.implicitWidth + 12 * eb.s
                    height: 18 * eb.s
                    radius: height / 2
                    color: btnArea.containsMouse ? Theme.cardBot : "transparent"
                    border.width: Ui.flat ? 0 : 1
                    border.color: Theme.hair
                    Row {
                        id: btnRow
                        anchors.centerIn: parent
                        spacing: 4 * eb.s
                        GlyphIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 9 * eb.s
                            height: 9 * eb.s
                            name: btn.modelData.icon
                            color: Theme.cream
                            stroke: 2
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: btn.modelData.label
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 9.5 * eb.s
                        }
                    }
                    MouseArea {
                        id: btnArea
                        anchors.fill: parent
                        enabled: eb.shown
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: btn.modelData.act === 0 ? Archiver.togglePause() : Archiver.cancel()
                    }
                }
            }
        }
    }
}
