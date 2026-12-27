import QtQuick
import "../Singletons"

/** Case du niveau de batterie : pourcentage, durée et barre (en rouge quand elle est faible). Page Batterie et alerte de batterie faible. */
Case {
    id: tile

    /** La barre : la lueur de l'île se pose au bout de sa partie remplie. */
    property alias meter: meter
    readonly property bool limited: ChargeLimit.supported && ChargeLimit.value < 100

    /** Durée et explication. La charge s'arrête à la limite choisie : la durée d'UPower, elle, va jusqu'à 100 %. */
    readonly property var status: {
        if (Battery.charging) {
            if (limited && Battery.rateW >= 0.5 && Battery.pct < ChargeLimit.value)
                return [Battery.fmt((ChargeLimit.value / 100 - Battery.frac) * Battery.capacityWh / Battery.rateW * 3600), "avant " + ChargeLimit.value + " %"];
            return Battery.hasTime ? [Battery.timeStr, "avant la charge complète"] : ["En charge", ""];
        }
        if (Battery.discharging)
            return Battery.hasTime ? [Battery.timeStr, "d'autonomie"] : ["", ""];
        if (Battery.full)
            return ["Pleine", "branchée au secteur"];
        if (limited && Battery.pct >= ChargeLimit.value - 1)
            return ["Protégée", "arrêt à " + ChargeLimit.value + " %"];
        return ["Branchée", "ne charge pas"];
    }

    height: 86 * s

    Text {
        id: level
        anchors.left: parent.left
        anchors.leftMargin: 14 * tile.s
        anchors.top: parent.top
        anchors.topMargin: 11 * tile.s
        text: Battery.pct
        color: Battery.low ? Theme.stateBad : Theme.cream
        font.family: Theme.font
        font.pixelSize: 36 * tile.s
        font.weight: Font.DemiBold
        font.letterSpacing: -0.5 * tile.s
        font.features: { "tnum": 1 }
    }
    Text {
        anchors.left: level.right
        anchors.leftMargin: 4 * tile.s
        anchors.baseline: level.baseline
        text: "%"
        color: Theme.subtle
        font.family: Theme.font
        font.pixelSize: 15 * tile.s
        font.weight: Font.DemiBold
    }

    Column {
        anchors.right: parent.right
        anchors.rightMargin: 14 * tile.s
        anchors.verticalCenter: level.verticalCenter
        spacing: 2 * tile.s

        Text {
            anchors.right: parent.right
            text: tile.status[0]
            visible: text.length > 0
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 13 * tile.s
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
        Text {
            anchors.right: parent.right
            text: tile.status[1]
            visible: text.length > 0
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10 * tile.s
            font.weight: Font.Medium
        }
    }

    Jauge {
        id: meter
        s: tile.s
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 14 * tile.s
        anchors.rightMargin: 14 * tile.s
        anchors.bottomMargin: 14 * tile.s
        frac: Battery.frac
        bad: Battery.low
    }
}
