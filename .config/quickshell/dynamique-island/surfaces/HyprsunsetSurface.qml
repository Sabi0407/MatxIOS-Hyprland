pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"
import "../components"

/**
 * Filtre de nuit (hyprsunset) : sous-vue de la carte du centre de contrôle (clic droit sur la tuile « Filtre de nuit »).
 * Température (curseur), mode Coupé / Toujours / Programmé et, en mode programmé, heures de début et de fin.
 * Toute la logique reste dans NightLight.qml ; cette vue ne fait que la piloter.
 */
PillSurface {
    id: root

    mTop: 16
    mLeft: 19
    mRight: 19
    mBottom: 16

    implicitHeight: content.implicitHeight

    /** Température affichée : celle du curseur pendant le glisser, sinon celle enregistrée. */
    property real shownTemp: Flags.nightLightTemp
    readonly property bool usable: NightLight.available && !Cours.active

    /** Puce de choix (même dessin pour le mode et les heures). */
    component Chip: Rectangle {
        id: chip
        property string label: ""
        property bool picked: false
        signal clicked()
        implicitWidth: lab.implicitWidth + 18 * root.s
        implicitHeight: 24 * root.s
        radius: height / 2
        color: picked ? Qt.alpha(Theme.vermLit, 0.28) : (area.containsMouse ? Qt.alpha(Theme.cream, 0.12) : Qt.alpha(Theme.cream, 0.07))
        border.width: picked ? 1 : 0
        border.color: Qt.alpha(Theme.vermLit, 0.6)
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Text {
            id: lab
            anchors.centerIn: parent
            text: chip.label
            color: chip.picked ? Theme.cream : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: chip.picked ? Font.Bold : Font.Medium
            font.features: { "tnum": 1 }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 12 * root.s

        // En-tête : titre et état
        Item {
            width: parent.width
            height: 18 * root.s
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "FILTRE DE NUIT"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                font.letterSpacing: 1.6 * root.s
            }
            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: NightLight.warmNow ? "ACTIF" : "INACTIF"
                color: NightLight.warmNow ? Theme.onGlow : Theme.dim
                font.family: Theme.font
                font.pixelSize: 9.5 * root.s
                font.weight: Font.Bold
            }
        }

        // Indisponible : mode cours ou hyprsunset muet
        Text {
            visible: !root.usable
            width: parent.width
            wrapMode: Text.WordWrap
            text: Cours.active ? "Indisponible en mode cours : réglages et horaires conservés." : "hyprsunset ne répond pas. Réparer : Réglages › Écrans › Filtre de nuit."
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 11 * root.s
        }

        // Température : grosse valeur, curseur
        Column {
            visible: root.usable
            width: parent.width
            spacing: 6 * root.s
            Text {
                text: Math.round(root.shownTemp) + " K"
                color: NightLight.warmNow ? Theme.onGlow : Theme.cream
                font.family: Theme.font
                font.pixelSize: 34 * root.s
                font.weight: Font.Bold
                font.features: { "tnum": 1 }
            }
            Text {
                text: (NightLight.warmNow && Flags.nightLightMode === "scheduled")
                    ? "Jusqu'à " + NightLight.hhmm(Flags.nightLightOffMin)
                    : "Plus bas = plus chaud"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                font.weight: Font.DemiBold
            }
            HFader {
                id: fader
                width: parent.width
                s: root.s
                subtle: true
                showBubble: false
                showReadout: false
                fillColor: Theme.vermLit
                value: (Flags.nightLightTemp - 2500) / 3500
                onMoved: (v) => root.shownTemp = Math.round((2500 + v * 3500) / 100) * 100
                onCommitted: (v) => NightLight.setTemp(Math.round((2500 + v * 3500) / 100) * 100)
            }
        }

        // Mode
        Row {
            visible: root.usable
            spacing: 6 * root.s
            Repeater {
                model: [{ l: "Coupé", v: "off" }, { l: "Toujours", v: "on" }, { l: "Programmé", v: "scheduled" }]
                delegate: Chip {
                    required property var modelData
                    label: modelData.l
                    picked: Flags.nightLightMode === modelData.v
                    onClicked: NightLight.setMode(modelData.v)
                }
            }
        }

        // Heures (mode programmé)
        Column {
            visible: root.usable && Flags.nightLightMode === "scheduled"
            width: parent.width
            spacing: 8 * root.s
            Row {
                spacing: 6 * root.s
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44 * root.s
                    text: "Début"
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 11 * root.s
                }
                Repeater {
                    model: [1140, 1200, 1260, 1320]
                    delegate: Chip {
                        required property int modelData
                        label: NightLight.hhmm(modelData)
                        picked: Flags.nightLightOnMin === modelData
                        onClicked: NightLight.setOnMin(modelData)
                    }
                }
            }
            Row {
                spacing: 6 * root.s
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 44 * root.s
                    text: "Fin"
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 11 * root.s
                }
                Repeater {
                    model: [360, 420, 480]
                    delegate: Chip {
                        required property int modelData
                        label: NightLight.hhmm(modelData)
                        picked: Flags.nightLightOffMin === modelData
                        onClicked: NightLight.setOffMin(modelData)
                    }
                }
            }
        }
    }
}
