import QtQuick
import "../Singletons"

/**
 * Bloc « Système » du centre de contrôle : processeur (charge et température), mémoire, débit réseau et batterie, chacun
 * avec une fine barre. Le relevé (Sysmon) ne tourne que pendant que le bloc est visible.
 */
CcCard {
    id: blk

    title: "Système"
    glyph: "gauge"
    summary: (Sysmon.cpuTemp > 0 ? Sysmon.cpuTemp + "°C" : "") + (Sysmon.uptime.length > 0 ? "  ·  allumé " + Sysmon.uptime : "")

    // Le relevé n'est actif que si un utilisateur le demande : ce bloc le demande tant qu'il est visible.
    Binding { target: Sysmon; property: "widgetOpen"; value: true; when: blk.visible }

    component Meter: Item {
        id: m
        property string label: ""
        property string value: ""
        property real frac: 0
        property color tint: Theme.vermLit
        width: (parent.width - 3 * parent.spacing) / 4
        height: parent.height
        Row {
            anchors.top: parent.top
            spacing: 4 * blk.s
            Text {
                anchors.baseline: val.baseline
                text: m.label
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 8.5 * blk.s
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
            }
            Text {
                id: val
                text: m.value
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 10.5 * blk.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width - 4 * blk.s
            height: 3 * blk.s
            radius: height / 2
            color: Qt.alpha(Theme.cream, 0.14)
            Rectangle {
                width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, m.frac)))
                height: parent.height
                radius: height / 2
                color: m.tint
                Behavior on width { NumberAnimation { duration: Motion.fast } }
            }
        }
    }

    Row {
        anchors.fill: parent
        spacing: 10 * blk.s
        Meter {
            label: "CPU"
            value: Sysmon.cpu + " %"
            frac: Sysmon.cpu / 100
            tint: Sysmon.cpu >= 85 ? Theme.stateBad : (Sysmon.cpu >= 60 ? Theme.stateMid : Theme.vermLit)
        }
        Meter {
            label: "RAM"
            value: Sysmon.memPct + " %"
            frac: Sysmon.memPct / 100
            tint: Sysmon.memPct >= 90 ? Theme.stateBad : (Sysmon.memPct >= 75 ? Theme.stateMid : Theme.vermLit)
        }
        Meter {
            label: "Net"
            value: NetSpeed.downText
            frac: Math.min(1, NetSpeed.down / (12 * 1024 * 1024))
        }
        Meter {
            visible: Battery.present
            label: Battery.charging ? "Chg" : "Bat"
            value: Battery.pct + " %"
            frac: Battery.frac
            tint: Battery.critical ? Theme.stateBad : (Battery.low ? Theme.stateMid : (Battery.charging ? Theme.stateGood : Theme.vermLit))
        }
    }
}
