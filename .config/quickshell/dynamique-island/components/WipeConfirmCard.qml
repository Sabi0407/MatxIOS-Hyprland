import QtQuick
import "../Singletons"

/**
 * Confirmation « Tout vider ? » (Super+Alt+Suppr) : capsule qui sort de l'île comme une notification, avec deux boutons
 * Non / Oui. Clavier : O ou Y = oui, N ou Échap = non, Entrée = le bouton choisi (Non par défaut), ← → ou Tab pour
 * changer de bouton. Les touches encore enfoncées au déclenchement (Super, Alt, Suppr) sont ignorées 600 ms.
 */
CardFrame {
    id: wc

    level: 2
    baseRadius: 18
    animateHeight: false
    width: Math.max(250 * s, row.implicitWidth + 28 * s)
    height: 54 * s

    scale: shown ? 1 : 0.55
    Behavior on scale { NumberAnimation { duration: Motion.medium1; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }

    /** 0 = Non, 1 = Oui. Non par défaut : un appui distrait ne détruit rien. */
    property int choice: 0
    property bool armedKeys: false
    Timer { id: arm; interval: 600; onTriggered: wc.armedKeys = true }
    onShownChanged: {
        wc.armedKeys = false;
        wc.choice = 0;
        if (shown) { arm.restart(); wc.forceActiveFocus(); } else arm.stop();
    }

    focus: true
    Keys.onPressed: (e) => {
        if (!wc.shown) return;
        e.accepted = true;
        if (e.isAutoRepeat || !wc.armedKeys) return;
        switch (e.key) {
        case Qt.Key_O: case Qt.Key_Y: WipeConfirm.confirm(); break;
        case Qt.Key_N: case Qt.Key_Escape: WipeConfirm.cancel(); break;
        case Qt.Key_Return: case Qt.Key_Enter:
            if (wc.choice === 1) WipeConfirm.confirm(); else WipeConfirm.cancel();
            break;
        case Qt.Key_Left: case Qt.Key_Right: case Qt.Key_Tab: case Qt.Key_Backtab:
            wc.choice = 1 - wc.choice; break;
        default: break;
        }
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 14 * wc.s

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 1 * wc.s
            Text {
                text: "Tout vider ?"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 12.5 * wc.s
                font.weight: Font.DemiBold
            }
            Text {
                text: "Presse-papiers" + (WipeConfirm.clipCount > 0 ? " (" + WipeConfirm.clipCount + ")" : "")
                    + " + corbeille" + (WipeConfirm.trashCount > 0 ? " (" + WipeConfirm.trashCount + ")" : "")
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * wc.s
                font.features: { "tnum": 1 }
            }
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 6 * wc.s

            Repeater {
                model: [{ label: "Non", yes: false }, { label: "Oui", yes: true }]
                delegate: Rectangle {
                    id: btn
                    required property var modelData
                    required property int index
                    readonly property bool picked: wc.choice === index
                    width: 48 * wc.s
                    height: 28 * wc.s
                    radius: height / 2
                    color: modelData.yes
                        ? Qt.alpha(Theme.stateBad, picked ? 0.9 : (ma.containsMouse ? 0.45 : 0.28))
                        : Qt.alpha(Theme.cream, picked ? 0.24 : (ma.containsMouse ? 0.16 : 0.09))
                    border.width: picked ? 1.5 * wc.s : 0
                    border.color: modelData.yes ? Theme.stateBad : Qt.alpha(Theme.cream, 0.55)
                    Behavior on color { ColorAnimation { duration: Motion.fast } }

                    Text {
                        anchors.centerIn: parent
                        text: btn.modelData.label
                        color: btn.modelData.yes && btn.picked ? "#ffffff" : Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 12 * wc.s
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: ma
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onEntered: wc.choice = btn.index
                        onClicked: { if (btn.modelData.yes) WipeConfirm.confirm(); else WipeConfirm.cancel(); }
                    }
                }
            }
        }
    }
}
