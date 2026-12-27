pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"
import "../components"

/**
 * Page Batterie, au dessin de Super+Y : niveau et durée dans une grande case (CaseBatterie), puis les mesures (UPower) et la limite de
 * charge (ChargeLimit, 80 à 100 %) dans de petites. La largeur vient de l'hôte : l'île ou la carte du centre de contrôle.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true

    implicitHeight: content.implicitHeight

    onActiveChanged: if (active) ChargeLimit.refresh()

    readonly property real gap: 8 * s
    readonly property bool hasRate: Math.abs(Battery.rateW) >= 0.05
    readonly property bool hasCapacity: Battery.capacityWh >= 1
    readonly property bool hasHealth: hasCapacity && Battery.designSupported
    readonly property real measureW: {
        const n = (hasRate ? 1 : 0) + (hasCapacity ? 1 : 0) + (hasHealth ? 1 : 0);
        return (content.width - (n - 1) * gap) / Math.max(1, n);
    }

    /** La lueur de l'île se pose au bout de la partie remplie de la barre. mapToItem n'étant pas réactif, les `void` relancent le calcul. */
    readonly property point chargeHead: {
        void root.width;
        void root.height;
        void Battery.frac;
        void level.meter.width;
        return level.meter.mapToItem(root, level.meter.width * Battery.frac, level.meter.height / 2);
    }
    ameForm: "seam"
    amePoint: chargeHead

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: root.gap

        PageHead {
            s: root.s
            title: "BATTERIE"
            back: root.inCard
            onBacked: root.requestBack()
            info: Battery.stateLabel
        }

        CaseBatterie { id: level; s: root.s; width: parent.width }

        Row {
            visible: root.hasRate || root.hasCapacity
            spacing: root.gap

            CaseMesure {
                visible: root.hasRate
                s: root.s
                width: root.measureW
                value: Math.abs(Battery.rateW).toFixed(1).replace(".", ",") + " W"
                label: Battery.charging ? "Recharge" : "Consommation"
            }
            CaseMesure {
                visible: root.hasCapacity
                s: root.s
                width: root.measureW
                value: Math.round(Battery.capacityWh) + (Battery.designSupported ? "/" + Math.round(Battery.energyFullDesign) : "") + " Wh"
                label: "Capacité"
            }
            CaseMesure {
                visible: root.hasHealth
                s: root.s
                width: root.measureW
                value: Math.round(100 * Battery.capacityWh / Math.max(1, Battery.energyFullDesign)) + " %"
                label: "Santé"
            }
        }

        Column {
            id: limit
            width: parent.width
            visible: ChargeLimit.supported || ChargeLimit.error.length > 0
            topPadding: 6 * root.s
            spacing: root.gap

            /** Case survolée (0 = aucune) : son explication remplace celle du choix en vigueur, comme dans Super+Y. */
            property int hovered: 0
            readonly property int shown: hovered > 0 ? hovered : ChargeLimit.value

            PageHead { s: root.s; title: "LIMITE DE CHARGE" }

            Row {
                id: choices
                width: parent.width
                spacing: 6 * root.s

                Repeater {
                    model: ChargeLimit.choices

                    delegate: CaseChoix {
                        id: choice
                        required property int modelData
                        s: root.s
                        width: (choices.width - (ChargeLimit.choices.length - 1) * choices.spacing) / ChargeLimit.choices.length
                        label: choice.modelData + " %"
                        lit: ChargeLimit.value === choice.modelData
                        clickable: ChargeLimit.supported
                        onClicked: ChargeLimit.set(choice.modelData)
                        onHotChanged: {
                            if (choice.hot) limit.hovered = choice.modelData;
                            else if (limit.hovered === choice.modelData) limit.hovered = 0;
                        }
                    }
                }
            }

            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: ChargeLimit.error.length ? ChargeLimit.error
                    : limit.shown <= 80 ? "Le mieux pour un PC souvent branché"
                    : limit.shown < 100 ? "Entre autonomie et usure"
                    : "Autonomie maximale, usure plus rapide"
                color: ChargeLimit.error.length ? Theme.stateBad : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * root.s
                font.weight: Font.Medium
            }
        }
    }
}
