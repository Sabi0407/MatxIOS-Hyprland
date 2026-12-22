import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Mpris
import "../Singletons"

Item {
    id: hv
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property var clockSrc: null
    property var v2ClockSrc: null
    property alias wsItem: ws
    property alias dynHoverItem: dynHover
    property alias hoverRowItem: hoverRow
    anchors.fill: parent
    opacity: host.mode === "hover" ? Math.pow(host.morphCloseness, 1.2) : 0
    visible: true
    Behavior on opacity { NumberAnimation { duration: host.mode === "hover" ? Motion.fast : 40 } }

    readonly property bool live: host.mode === "hover"

    /** Dynamic V2 : petite carte de survol, voir components/DynamicHover.qml. Le clic ouvre le centre de contrôle (l'île grandit). */
    DynamicHover {
        id: dynHover
        visible: host.v2
        tint: host.mediaTint
        anchors.fill: parent
        s: host.s
        live: hv.live && host.v2
        date: hv.clockSrc.dateLong + host.xferSuffix
        now: hv.clockSrc.now
        rightW: host.hoverRightW
        events: host.hoverEvents
        eventH: host.hoverEventH
        privacyH: host.hoverPrivacyH
        screenName: host.screenName
        clockH: hv.v2ClockSrc.implicitHeight * hv.v2ClockSrc.hoverScale
        onOpenControl: Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island",
            "ipc", "call", "dynamique-island", "wifiCard", host.screenName])
        onOpenMedia: {
            host.requestSurface("media");
            host.flyCover(dynHover.mArt, dynHover.vinyl);
        }
        onOpenWeather: host.requestSurface("weather")
        onOpenCalendar: host.requestSurface("calendar")
    }

    PrivacyLines {
        visible: !host.v2 && host.hoverPrivacyH > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 5 * host.s
        s: host.s
        live: hv.live
        maxW: hv.width - 48 * host.s
    }

    Row {
        id: hoverRow
        visible: !host.v2
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -host.hoverPrivacyH / 2
        spacing: 20 * host.s

        Workspaces {
            id: ws
            anchors.verticalCenter: parent.verticalCenter
            width: implicitWidth
            screenName: host.screenName
            s: host.s
            enabled: hv.live
            onHoverIndexChanged: if (hoverIndex >= 0) {
                host.soulTarget = "ws";
                host.soulWsIndex = hoverIndex;
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 22 * host.s
            color: Ui.flat ? "transparent" : Theme.hair
        }

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: hoverClock.implicitWidth
            height: hoverClock.implicitHeight

            Column {
                id: hoverClock
                anchors.centerIn: parent
                spacing: 2 * host.s
                /** Léger agrandissement au survol, même retour que les
                 *  tuiles de la carte wifi — rien dans le hoverRow ne
                 *  réagissait au survol jusqu'ici, seul le curseur
                 *  changeait de forme. */
                scale: clockArea.containsMouse ? 1.05 : 1
                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: hv.clockSrc.hhmm
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 18 * host.s
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: hv.clockSrc.date + host.xferSuffix
                    color: Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 10 * host.s
                    font.weight: Font.Medium
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.6 * host.s
                }
            }

            MouseArea {
                id: clockArea
                anchors.centerIn: parent
                width: hoverClock.implicitWidth + 22 * host.s
                height: hoverClock.implicitHeight + 10 * host.s
                hoverEnabled: true
                enabled: hv.live
                cursorShape: Qt.PointingHandCursor
                onClicked: host.requestSurface("calendar")
            }
        }

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: 22 * host.s
            color: Ui.flat ? "transparent" : Theme.hair
        }

        Row {
            id: statusRow
            anchors.verticalCenter: parent.verticalCenter
            spacing: 12 * host.s

            /** Bande et Bande minimale : wifi, Bluetooth et batterie comme dans la barre de ukishima —
             *  trois pictos dont chacun ouvre sa surface (Wi-Fi, Bluetooth, Batterie) ; clic droit =
             *  activer / couper. Hors Bande, la bulle ronde du wifi et sa carte restent comme avant. */
            Row {
                id: stripStatus
                anchors.verticalCenter: parent.verticalCenter
                visible: host.stripBar && (host.wifiDev !== null || host.btAdapter !== null || Battery.present)
                spacing: 12 * host.s

                Item {
                    id: wifiIcon
                    anchors.verticalCenter: parent.verticalCenter
                    visible: host.wifiDev !== null
                    width: 15 * host.s
                    height: 15 * host.s
                    WifiGlyph {
                        anchors.centerIn: parent
                        s: host.s
                        level: host.wifiLevel
                        on: host.wifiOn
                        stroke: 1.7
                    }
                    MouseArea {
                        id: wifiArea
                        anchors.fill: parent
                        anchors.margins: -6 * host.s
                        hoverEnabled: true
                        enabled: hv.live
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (e) => {
                            if (e.button === Qt.RightButton) {
                                if (typeof Networking !== "undefined" && Networking)
                                    Networking.wifiEnabled = !Networking.wifiEnabled;
                                return;
                            }
                            host.requestSurface("wifi");
                        }
                        onContainsMouseChanged: if (containsMouse) host.soulTarget = "wifi"
                    }
                }

                Item {
                    id: btIcon
                    anchors.verticalCenter: parent.verticalCenter
                    visible: host.btAdapter !== null
                    width: 15 * host.s
                    height: 15 * host.s
                    GlyphIcon {
                        anchors.fill: parent
                        name: host.btOn ? "bluetooth" : "bluetooth-off"
                        color: btArea.containsMouse ? Theme.cream
                            : (host.btOn ? Theme.iconDim : Qt.alpha(Theme.iconDim, 0.4))
                        stroke: 1.7
                    }
                    MouseArea {
                        id: btArea
                        anchors.fill: parent
                        anchors.margins: -6 * host.s
                        hoverEnabled: true
                        enabled: hv.live
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: (e) => {
                            if (e.button === Qt.RightButton) {
                                if (host.btAdapter)
                                    host.btAdapter.enabled = !host.btAdapter.enabled;
                                return;
                            }
                            host.requestSurface("bt");
                        }
                        onContainsMouseChanged: if (containsMouse) host.soulTarget = "bt"
                    }
                }

                Item {
                    id: batteryIcon
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Battery.present
                    width: battPct.width
                    height: 17 * host.s
                    BatteryGlyph {
                        id: battPct
                        s: host.s * 1.15
                        anchors.centerIn: parent
                    }
                    MouseArea {
                        id: batteryArea
                        anchors.fill: parent
                        anchors.margins: -6 * host.s
                        hoverEnabled: true
                        enabled: hv.live
                        cursorShape: Qt.PointingHandCursor
                        onClicked: host.requestSurface("battery")
                        onContainsMouseChanged: if (containsMouse) host.soulTarget = "battery"
                    }
                }
            }

            Item {
                id: weatherGlance
                anchors.verticalCenter: parent.verticalCenter
                visible: Weather.ready
                width: weatherRow.implicitWidth
                height: weatherRow.implicitHeight

                Row {
                    id: weatherRow
                    anchors.centerIn: parent
                    spacing: 5 * host.s
                    /** Même léger agrandissement au survol que hoverClock
                     *  et les tuiles de la carte wifi. */
                    scale: weatherArea.containsMouse ? 1.05 : 1
                    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

                    WeatherIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 16 * host.s
                        height: 16 * host.s
                        name: Weather.glyphFor(Weather.codeNow, Weather.isDay)
                        color: Theme.subtle
                        stroke: 1.8
                        live: hv.live
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Weather.tempText(Weather.tempNow)
                        color: Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 12.5 * host.s
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                    }
                }

                MouseArea {
                    id: weatherArea
                    anchors.centerIn: parent
                    width: weatherRow.implicitWidth + 12 * host.s
                    height: weatherRow.implicitHeight + 8 * host.s
                    hoverEnabled: true
                    enabled: hv.live
                    cursorShape: Qt.PointingHandCursor
                    onClicked: host.requestSurface("weather")
                }
            }

            /** Cloche notifications : même gabarit que weatherGlance,
             *  visible dès qu'il y a quelque chose à montrer — des
             *  notifications (compte ou non lues) OU "Ne pas déranger"
             *  actif. Sert aussi de bouton DND (clic droit) plutôt que
             *  d'ajouter une deuxième icône rien que pour ça : la cloche
             *  elle-même se barre et change de teinte pendant que DND est
             *  actif, donc l'état reste visible même sans notification.
             *  Clic gauche ouvre le centre de notifications comme avant. */
            Item {
                id: notifGlance
                anchors.verticalCenter: parent.verticalCenter
                visible: true
                width: 16 * host.s
                height: 16 * host.s

                GlyphIcon {
                    anchors.fill: parent
                    name: Flags.dnd ? "dnd" : "bell"
                    color: Flags.dnd ? Theme.vermLit : (notifBellArea.containsMouse ? Theme.cream : Theme.subtle)
                    stroke: 1.8
                }

                Rectangle {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.topMargin: -1 * host.s
                    anchors.rightMargin: -1 * host.s
                    visible: !Flags.dnd && Notifs.unread > 0
                    width: 6 * host.s
                    height: 6 * host.s
                    radius: width / 2
                    color: Theme.vermLit
                }

                MouseArea {
                    id: notifBellArea
                    anchors.fill: parent
                    anchors.margins: -6 * host.s
                    hoverEnabled: true
                    enabled: hv.live
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: (e) => {
                        if (e.button === Qt.RightButton) {
                            Flags.dnd = !Flags.dnd;
                            return;
                        }
                        host.requestSurface("notif");
                    }
                }

                Tooltip {
                    s: host.s
                    placement: "below"
                    title: Flags.dnd ? "Ne pas déranger actif · clic droit pour désactiver" : "Notifications · clic droit : ne pas déranger"
                    show: notifBellArea.containsMouse
                }
            }

        }

        /** Historique/file Jellyfin : accessible même sans transfert en
         *  cours (la bulle, elle, disparaît quand tout est envoyé).
         *  Visible seulement s'il y a un historique à consulter. */
        Item {
            id: jellyHistGlance
            anchors.verticalCenter: parent.verticalCenter
            visible: host.showJellyGlance && Jellysync.history.length > 0
            width: 16 * host.s
            height: 16 * host.s

            GlyphIcon {
                anchors.fill: parent
                name: "ethernet"
                color: jellyHistArea.containsMouse ? Theme.cream : Theme.subtle
                stroke: 1.8
            }
            MouseArea {
                id: jellyHistArea
                anchors.fill: parent
                anchors.margins: -6 * host.s
                hoverEnabled: true
                enabled: hv.live
                cursorShape: Qt.PointingHandCursor
                onClicked: { host.jellyHistTab = "history"; host.requestSurface("jellyhist"); }
            }
        }
    }
}

