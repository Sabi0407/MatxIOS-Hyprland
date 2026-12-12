pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "../Singletons"

/** Sorti de Pill.qml (composant inline). `host` = l'île (Pill), donné par chaque utilisation : host: pill. */
Item {
    id: cardHeaderRoot
    property var host: null
    width: parent.width
    height: 28 * host.s

    /** À gauche : veille et filtre de nuit (anciennes tuiles). */
    Row {
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6 * host.s

        /** Filtre de nuit : allumé quand le filtre teinte l'écran ;
         *  clic = allumer / couper, clic droit = Réglages › Écrans › Filtre de nuit. */
        HeaderIconBtn { host: cardHeaderRoot.host
            visible: !Cours.active
            anchors.verticalCenter: parent.verticalCenter
            glyph: "moon"
            active: NightLight.warmNow
            tip: NightLight.warmNow ? "Filtre de nuit actif · clic : couper · clic droit : réglages" : "Filtre de nuit · clic : allumer · clic droit : réglages"
            // Clic = allume / coupe maintenant sans toucher à la programmation ; clic droit = Réglages › Écrans › Filtre de nuit.
            onActivated: NightLight.toggleNow()
            onAltActivated: host.setWifiCardView("hyprsunset")
        }

        /** Veille : œil ouvert (accent) = l'écran reste éveillé (idle et mise en veille bloqués) ;
         *  œil barré = veille normale. Clic = bascule (Flags.keepAwake). */
        HeaderIconBtn { host: cardHeaderRoot.host
            anchors.verticalCenter: parent.verticalCenter
            glyph: Flags.keepAwake ? "eye" : "eye-slash"
            active: Flags.keepAwake
            tip: Flags.keepAwake ? "Écran maintenu éveillé · clic : laisser se mettre en veille" : "Veille normale · clic : garder l'écran éveillé"
            onActivated: Flags.keepAwake = !Flags.keepAwake
        }
    }

    Row {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        spacing: 14 * host.s

        /** Volume coupé : icône discrète à gauche de la
         *  batterie, visibles seulement quand effectivement
         *  coupés (pas des indicateurs d'état permanents comme la
         *  batterie) — un rappel qu'on ne voit ni sur le curseur
         *  volume ni sur la tuile Microphone repliée dans "Plus
         *  de réglages". Fondu plutôt qu'un cut net : trop
         *  discrètes pour justifier un pop/disparition abrupte. */
        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: opacity > 0.01
            opacity: (host.audioSink !== null && host.audioMuted) ? 1 : 0
            width: 14 * host.s
            height: 14 * host.s
            name: "speaker-off"
            color: Theme.vermLit
            stroke: 1.8
            Behavior on opacity { NumberAnimation { duration: Motion.standard } }
        }

        /** Jauge qui se remplit selon Battery.pct, couleur d'état
         *  (charge/faible) ; masquée si absente. Clic ouvre le
         *  détail complet ([[BatterySurface]]). */
        Item {
            id: headerBattery
            visible: Battery.present
            anchors.verticalCenter: parent.verticalCenter
            width: 20 * host.s
            height: 17 * host.s

            // 100-50 % vert, 49-30 % orange, 29-0 % rouge (aussi en charge).
            property color battColor: Battery.pct >= 50 ? Theme.stateGood
                : (Battery.pct >= 30 ? Theme.stateMid : Theme.stateBad)
            Behavior on battColor { ColorAnimation { duration: Motion.standard } }

            opacity: 1

            Rectangle {
                id: headerBattBody
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 16 * host.s
                height: 9 * host.s
                radius: 2 * host.s
                color: "transparent"
                border.width: 1.3
                border.color: headerBattery.battColor

                Rectangle {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 1.6 * host.s
                    width: Math.max(0, (parent.width - 3.2 * host.s) * Math.max(0, Math.min(1, Battery.pct / 100)))
                    height: parent.height - 3.2 * host.s
                    radius: 1 * host.s
                    color: headerBattery.battColor
                    visible: !Battery.charging
                    Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                }

                GlyphIcon {
                    anchors.centerIn: parent
                    visible: Battery.charging
                    width: 8 * host.s
                    height: 8 * host.s
                    name: "bolt"
                    color: Theme.cream
                    stroke: 1.8
                }
            }
            Rectangle {
                anchors.left: headerBattBody.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 0.6 * host.s
                width: 1.6 * host.s
                height: 4 * host.s
                radius: 0.8 * host.s
                color: headerBattery.battColor
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -6 * host.s
                cursorShape: Qt.PointingHandCursor
                onClicked: host.setWifiCardView("battery")
            }
        }

        /** Moniteur système : même icône "monitor" que l'ancienne
         *  du hover row (retirée de là, rapprochée de la batterie
         *  ici). Clic ouvre le détail complet ([[SysmonSurface]]). */
        HeaderIconBtn { host: cardHeaderRoot.host
            anchors.verticalCenter: parent.verticalCenter
            glyph: "monitor"
            onActivated: host.setWifiCardView("sysmon")
        }

        /** Roue crantée : ouvre directement la fenêtre Réglages (les raccourcis système sont dans l'onglet Système du panneau Homepage). */
        HeaderIconBtn { host: cardHeaderRoot.host
            anchors.verticalCenter: parent.verticalCenter
            glyph: "cog"
            iconSize: 17
            onActivated: { Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island", "ipc", "call", "dynamique-island", "settings"]); host.setWifiCardView(""); }
        }

        /** Alimentation : éteindre, redémarrer... (même surface
         *  que l'ancienne icône "power" du hover row, retirée de
         *  là). */
        HeaderIconBtn { host: cardHeaderRoot.host
            anchors.verticalCenter: parent.verticalCenter
            glyph: "shutdown"
            iconSize: 17
            onActivated: host.setWifiCardView("power")
        }
    }
}
