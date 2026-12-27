pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"
import "../components"

/**
 * Page « Filtre de nuit » du centre de contrôle (clic droit sur sa tuile) : température, mode Coupé / Toujours / Programmé et, en mode
 * programmé, heures de début et de fin. Toute la logique reste dans NightLight.qml.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true
    implicitHeight: content.implicitHeight

    /** Température affichée : celle du curseur pendant le glisser, sinon celle enregistrée. */
    property real shownTemp: Flags.nightLightTemp
    readonly property bool usable: NightLight.available && !Cours.active

    /** Rangée de choix de même largeur : [[valeur, texte], …]. */
    component Choices: Row {
        id: choices
        property var model: []
        property var value
        signal picked(var v)
        width: parent.width
        spacing: 6 * root.s
        Repeater {
            model: choices.model
            CaseChoix {
                required property var modelData
                s: root.s
                width: (choices.width - (choices.model.length - 1) * choices.spacing) / choices.model.length
                label: modelData[1]
                lit: choices.value === modelData[0]
                onClicked: choices.picked(modelData[0])
            }
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 8 * root.s

        PageHead {
            s: root.s
            title: "FILTRE DE NUIT"
            back: root.inCard
            onBacked: root.requestBack()
            info: !NightLight.warmNow ? "Inactif"
                : Flags.nightLightMode === "scheduled" ? "Actif jusqu'à " + NightLight.hhmm(Flags.nightLightOffMin) : "Actif"
            infoColor: NightLight.warmNow ? Theme.vermLit : Theme.subtle
        }

        Text {
            visible: !root.usable
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: Cours.active ? "Indisponible en mode cours" : "Le filtre ne répond pas. Réparer : Réglages › Écrans"
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: Font.Medium
        }

        Case {
            visible: root.usable
            s: root.s
            width: parent.width
            height: 86 * root.s

            Text {
                id: temp
                anchors.left: parent.left
                anchors.leftMargin: 14 * root.s
                anchors.top: parent.top
                anchors.topMargin: 9 * root.s
                text: Math.round(root.shownTemp)
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 32 * root.s
                font.weight: Font.DemiBold
                font.letterSpacing: -0.5 * root.s
                font.features: { "tnum": 1 }
            }
            Text {
                anchors.left: temp.right
                anchors.leftMargin: 4 * root.s
                anchors.baseline: temp.baseline
                text: "K"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 15 * root.s
                font.weight: Font.DemiBold
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 14 * root.s
                anchors.baseline: temp.baseline
                text: "Plus bas = plus chaud"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.Medium
            }
            HFader {
                anchors.left: parent.left
                anchors.leftMargin: 14 * root.s
                anchors.right: parent.right
                anchors.rightMargin: 14 * root.s
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10 * root.s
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

        Choices {
            visible: root.usable
            model: [["off", "Coupé"], ["on", "Toujours"], ["scheduled", "Programmé"]]
            value: Flags.nightLightMode
            onPicked: (v) => NightLight.setMode(v)
        }

        Column {
            visible: root.usable && Flags.nightLightMode === "scheduled"
            width: parent.width
            topPadding: 6 * root.s
            spacing: 8 * root.s

            PageHead { s: root.s; title: "DÉBUT" }
            Choices {
                model: [1140, 1200, 1260, 1320].map(m => [m, NightLight.hhmm(m)])
                value: Flags.nightLightOnMin
                onPicked: (v) => NightLight.setOnMin(v)
            }
            Item { width: 1; height: 1 }
            PageHead { s: root.s; title: "FIN" }
            Choices {
                model: [360, 420, 480].map(m => [m, NightLight.hhmm(m)])
                value: Flags.nightLightOffMin
                onPicked: (v) => NightLight.setOffMin(v)
            }
        }
    }
}
