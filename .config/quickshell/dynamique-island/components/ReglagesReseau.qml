pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Réseau » de la fenêtre Réglages.
 *  - Wi-Fi : radio on/off, réseau connecté et signal (nmcli, relu toutes les
 *    5 s), choix d'un réseau dans la carte Wi-Fi de l'île.
 *  - VPN : ProtonVPN (marche/arrêt, pays, serveur et charge, serveur plus
 *    léger) et Home VPN en split tunnel (Vpn.qml, comme la carte de l'île).
 */
Column {
    id: page

    property string tab: "wifi"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string island: Quickshell.env("HOME") + "/.config/quickshell/dynamique-island"

    property bool wifiOn: false
    property string ssid: ""
    property int signal: 0
    property string ip: ""

    Process {
        id: wifiProbe
        command: ["sh", "-c",
            // LC_ALL : en français nmcli répond « oui » et non « yes », le réseau connecté n'apparaissait jamais.
            "export LC_ALL=C.UTF-8; nmcli -t -f WIFI g 2>/dev/null; nmcli -t -f ACTIVE,SSID,SIGNAL dev wifi 2>/dev/null | grep '^yes' | head -1; "
            + "ip -4 -o addr show scope global 2>/dev/null | awk '$2 !~ /^(wg|proton|tun)/ {split($4,a,\"/\"); print a[1]; exit}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = this.text.split("\n");
                page.wifiOn = (l[0] || "").trim() === "enabled";
                var a = (l[1] || "").split(":");
                page.ssid = a.length >= 3 ? a.slice(1, a.length - 1).join(":") : "";
                page.signal = a.length >= 3 ? parseInt(a[a.length - 1]) || 0 : 0;
                page.ip = (l[2] || "").trim();
            }
        }
    }
    Timer {
        interval: 5000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: if (!wifiProbe.running) wifiProbe.running = true
    }
    function ipc(args) { Quickshell.execDetached(["qs", "-p", page.island, "ipc", "call", "dynamique-island"].concat(args)); }

    // ═══ WI-FI ═════════════════════════════════════════════════════════
    ReglagesGroupe {
        title: "Wi-Fi"

        SettingsRow {
            name: "Wi-Fi"
            status: page.wifiOn ? "Activé" : "Désactivé (mode avion Wi-Fi)"
            icon: "wifi"
            LinkToggle {
                on: page.wifiOn
                onToggled: {
                    Quickshell.execDetached(["nmcli", "radio", "wifi", page.wifiOn ? "off" : "on"]);
                    page.wifiOn = !page.wifiOn;
                }
            }
        }
        SettingsRow {
            visible: page.wifiOn
            name: page.ssid.length ? page.ssid : "Aucun réseau"
            status: page.ssid.length ? "Signal " + page.signal + " %" + (page.ip ? " · " + page.ip : "")
                + (Vpn.onHomeLan ? " · réseau de la maison" : "") : "Pas connecté"
            icon: "hotspot"
            last: true
            Row {
                spacing: 8
                ReglagesBouton {
                    label: "Test de débit"
                    onClicked: page.ipc(["wifiCardView", "", "nettest"])
                }
                ReglagesBouton {
                    label: "Connexions"
                    onClicked: Quickshell.execDetached(["nm-connection-editor"])
                }
                ReglagesBouton {
                    label: "Choisir un réseau"
                    primary: true
                    onClicked: page.ipc(["wifiCard", ""])
                }
            }
        }
    }

    // ═══ VPN ═══════════════════════════════════════════════════════════
    ReglagesGroupe {
        title: "ProtonVPN"
        note: "Internet passe par ProtonVPN ; qBittorrent n'a de réseau qu'à travers lui."

        SettingsRow {
            name: Vpn.protonToggling ? "Changement…" : Vpn.protonConnected ? "Connecté" : "Déconnecté"
            status: Vpn.protonConnected
                ? (Vpn.protonServer + (Vpn.protonLoad >= 0 ? " · charge " + Vpn.protonLoad + " %" : "")
                   + (Vpn.sessionLabel ? " · " + Vpn.sessionLabel : ""))
                : "Pays choisi : " + Vpn.countryName(Vpn.protonCountry)
            icon: "lock"
            LinkToggle {
                on: Vpn.protonConnected
                onToggled: Vpn.toggleProton()
            }
        }
        SettingsRow {
            name: "Pays"
            icon: "map-pin"
            Row {
                spacing: 6
                Repeater {
                    model: Vpn.countries
                    delegate: Rectangle {
                        id: cc
                        required property var modelData
                        readonly property bool on: (Vpn.connectedCountry || Vpn.protonCountry) === cc.modelData.code
                        width: ccText.implicitWidth + 20
                        height: 26
                        radius: 12
                        color: cc.on ? Qt.alpha(Theme.vermLit, 0.18) : (ccArea.containsMouse ? Theme.frameBg : "transparent")
                        border.width: 1
                        border.color: cc.on ? Qt.alpha(Theme.vermLit, 0.55) : "transparent"
                        Text {
                            id: ccText
                            anchors.centerIn: parent
                            text: cc.modelData.name
                            color: cc.on ? Theme.vermLit : Theme.cream
                            font.family: Theme.fontUi
                            font.pixelSize: 11
                        }
                        MouseArea {
                            id: ccArea
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: !Vpn.protonToggling
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Vpn.useCountry(cc.modelData.code)
                        }
                    }
                }
            }
        }
        SettingsRow {
            visible: Vpn.protonConnected
            name: "Serveur plus léger"
            icon: "refresh"
            ReglagesBouton {
                label: "Changer"
                enabled: !Vpn.protonToggling
                onClicked: Vpn.reconnectLighter()
            }
        }
        SettingsRow {
            name: "Reconnexion automatique"
            info: "Relance ProtonVPN ~20 s après une coupure (au plus une fois toutes les 5 min). Couper depuis l'île n'est jamais relancé."
            icon: "refresh"
            LinkToggle {
                on: Flags.protonAutoReconnect
                onToggled: Flags.protonAutoReconnect = !Flags.protonAutoReconnect
            }
        }
        SettingsRow {
            name: "Kill Switch"
            info: "Coupe Internet si le tunnel ProtonVPN tombe. VPN connecté : la bascule le reconnecte. La connexion automatique de l'ouverture de session le remet à zéro."
            icon: "lock"
            LinkToggle {
                on: Vpn.killSwitch
                opacity: Vpn.killSwitchBusy || Vpn.protonToggling ? 0.5 : 1
                onToggled: Vpn.setKillSwitch(!Vpn.killSwitch)
            }
        }
        SettingsRow {
            name: "NetShield"
            info: "Bloque les sites malveillants, les publicités et les traqueurs (DNS de Proton)."
            icon: "shield"
            LinkToggle {
                on: Vpn.netshield !== "off"
                opacity: Vpn.killSwitchBusy || Vpn.protonToggling ? 0.5 : 1
                onToggled: Vpn.setNetshield(Vpn.netshield !== "off" ? "off" : "malware-ads-trackers")
            }
        }
        SettingsRow {
            name: "VPN sur Wi-Fi inconnu"
            info: "À chaque connexion à un Wi-Fi qui n'est ni celui de la maison ni un réseau de confiance, ProtonVPN démarre tout seul (même s'il avait été coupé), dès que l'accès Internet est complet : sur un portail captif, il attend que tu te sois connecté. Couper à la main sur ce réseau n'est pas relancé."
            icon: "shield"
            LinkToggle {
                on: Flags.vpnAutoUntrusted
                onToggled: Flags.vpnAutoUntrusted = !Flags.vpnAutoUntrusted
            }
        }
        SettingsRow {
            visible: Flags.vpnAutoUntrusted
            name: "Réseaux de confiance"
            info: "Pas de VPN automatique sur ces Wi-Fi. Le réseau de la maison est reconnu tout seul. Clique un nom pour le retirer."
            icon: "wifi"
            Row {
                spacing: 6
                Repeater {
                    model: { Flags.vpnTrusted; return Vpn.trustedList(); }
                    delegate: Rectangle {
                        id: tr
                        required property string modelData
                        width: trText.implicitWidth + 20
                        height: 26
                        radius: 12
                        color: trArea.containsMouse ? Qt.alpha(Theme.vermLit, 0.18) : Theme.frameBg
                        Text { id: trText; anchors.centerIn: parent; text: tr.modelData; color: Theme.cream; font.family: Theme.fontUi; font.pixelSize: 11 }
                        MouseArea { id: trArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: Vpn.untrust(tr.modelData) }
                    }
                }
                ReglagesBouton {
                    visible: WifiWatch.ssid !== "" && !(Flags.vpnTrusted, Vpn.isTrusted(WifiWatch.ssid))
                    label: "Faire confiance à « " + WifiWatch.ssid + " »"
                    onClicked: Vpn.trust(WifiWatch.ssid)
                }
            }
        }
        SettingsRow {
            visible: Vpn.protonConnected
            name: "Changement automatique"
            info: "Charge relevée toutes les 30 s ; deux relevés au-dessus du seuil déclenchent le changement (au plus un toutes les 5 min)."
            icon: "gauge"
            last: true
            ReglagesSelect {
                options: [{ label: "Désactivé", value: 0 }, { label: "Dès 50 %", value: 50 }, { label: "Dès 65 %", value: 65 }, { label: "Dès 80 %", value: 80 }]
                value: Flags.protonAutoLoad
                onPicked: (v) => Flags.protonAutoLoad = v
            }
        }
    }

    ReglagesGroupe {
        title: "Home VPN"
        note: "Split tunnel : seul le homelab (10.0.0.x, .example.lan) passe par la maison. Coupé automatiquement sur le Wi-Fi de la maison."

        SettingsRow {
            name: Vpn.homeToggling ? "Changement…" : Vpn.homeConnected ? "Connecté" : "Déconnecté"
            status: Vpn.onHomeLan && !Vpn.homeConnected ? "Inutile ici : tu es sur le réseau de la maison" : "Jellyfin, Samba depuis l'extérieur"
            icon: "computer"
            last: true
            LinkToggle {
                on: Vpn.homeConnected
                onToggled: Vpn.toggleHome()
            }
        }
    }
}
