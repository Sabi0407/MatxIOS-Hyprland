pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * 波 WIFI INFO surface : détail technique de la connexion active, même
 * gabarit que [[BatterySurface]] (hero + hairline + StatRow), ouverte par un
 * clic droit sur la tuile Wi-Fi de la carte, exactement comme le clic sur
 * l'icône batterie ouvre BatterySurface — pas de bouton retour, ce sont des
 * vues de base au même niveau (voir cardViews/subSettingsLike dans Pill.qml).
 * Une lecture nmcli/ip fraîche à chaque ouverture (pas de polling continu) ;
 * LC_ALL=C force les mots-clés anglais ("yes"/"no") dans la sortie nmcli quel
 * que soit la locale du système (sans ça, la locale française fait répondre
 * "oui"/"non" et le filtre de la ligne active ne matchait jamais). Les
 * champs -g de nmcli échappent systématiquement les deux-points ("\:") même
 * hors de toute ambiguïté : on les déséchappe avant affichage (MAC).
 *
 * Piège QML : la propriété avait d'abord été appelée `data`, qui EST le nom
 * de la propriété par défaut de tout Item (la liste de ses enfants) — la
 * masquer cassait complètement le parentage des enfants de root (content se
 * retrouvait avec un parent nul, carte vide). Renommée `netInfo`.
 */
PillSurface {
    id: root

    mTop: 16
    mLeft: 19
    mRight: 19
    mBottom: 16

    implicitHeight: content.implicitHeight

    /** Passées par Pill.qml à l'instanciation (pas de singleton, pas de
     *  scope partagé entre Pill.qml et cette surface) : mêmes valeurs que
     *  la tuile Wi-Fi de la carte. */
    property bool wifiOn: false
    property var wifiActive: null
    property real wifiLevel: 0
    property string wifiIface: "wlan0"

    property var netInfo: ({})

    function unescapeColons(s) {
        return (s || "").replace(/\\:/g, ":");
    }

    // Les valeurs précédentes restent affichées pendant le rafraîchissement
    // (pas de tirets vides à chaque ouverture).
    onActiveChanged: if (active) infoProc.running = true

    Process {
        id: infoProc
        command: ["sh", "-c",
            "iface=\"$1\"; "
            + "echo \"MAC $(LC_ALL=C nmcli -g GENERAL.HWADDR device show \"$iface\" 2>/dev/null)\"; "
            + "echo \"GW $(LC_ALL=C nmcli -g IP4.GATEWAY device show \"$iface\" 2>/dev/null)\"; "
            + "echo \"DNS $(LC_ALL=C nmcli -g IP4.DNS device show \"$iface\" 2>/dev/null | tr '|' ' ')\"; "
            + "ip -4 -o addr show dev \"$iface\" scope global 2>/dev/null | awk '{split($4,a,\"/\"); print \"IP \" a[1] \"/\" a[2]}' | head -1; "
            // --rescan no : sans lui, nmcli relance un scan wifi complet
            // (≈ 12 s) avant de répondre ; la liste en cache suffit ici.
            + "LC_ALL=C nmcli -t -f active,signal,freq dev wifi list --rescan no 2>/dev/null | awk -F: '$1==\"yes\"{print \"SIG \" $2; print \"FREQ \" $3}'",
            "sh", root.wifiIface]
        stdout: StdioCollector {
            onStreamFinished: {
                var d = {};
                var lines = this.text.split("\n");
                for (var i = 0; i < lines.length; i++) {
                    var sp = lines[i].indexOf(" ");
                    if (sp < 0) continue;
                    d[lines[i].slice(0, sp)] = lines[i].slice(sp + 1).trim();
                }
                root.netInfo = d;
            }
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        Item {
            width: parent.width
            height: 22 * root.s

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8 * root.s

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "WI-FI"
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.DemiBold
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.6 * root.s
                }
            }

            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: !root.wifiOn ? "DÉSACTIVÉ" : (root.wifiActive ? "CONNECTÉ" : "NON CONNECTÉ")
                color: (root.wifiOn && root.wifiActive) ? Theme.onGlow : Theme.dim
                font.family: Theme.font
                font.pixelSize: 9.5 * root.s
                font.weight: Font.Bold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.1 * root.s
            }
        }

        Column {
            width: parent.width
            topPadding: 16 * root.s
            bottomPadding: 14 * root.s
            spacing: 9 * root.s

            Text {
                text: (root.wifiOn && root.wifiActive) ? (root.wifiActive.name || "—") : "—"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 26 * root.s
                font.weight: Font.Bold
                font.letterSpacing: -0.5 * root.s
                elide: Text.ElideRight
                width: parent.width
            }

            Text {
                readonly property string body: !root.wifiOn ? "Radio désactivée"
                    : (!root.wifiActive ? "Aucun réseau connecté"
                    : Math.round(root.wifiLevel * 100) + "% de signal")
                text: body
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                font.weight: Font.DemiBold
            }
        }

        Rectangle {
            id: meter
            width: parent.width
            height: 3 * root.s
            radius: 1.5 * root.s
            color: Theme.threadBg
            visible: root.wifiOn && root.wifiActive

            Rectangle {
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: parent.width * root.wifiLevel
                radius: parent.radius
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: Ui.flat ? (Theme.vermLit) : (Theme.vermDeep) }
                    GradientStop { position: 1.0; color: Ui.flat ? (Theme.vermLit) : (Theme.vermLit) }
                }
            }
        }

        Column {
            width: parent.width
            topPadding: 16 * root.s
            spacing: 10 * root.s
            visible: root.wifiOn && root.wifiActive

            component StatRow: Item {
                id: stat
                width: parent ? parent.width : 0
                height: vText.implicitHeight
                property string label: ""
                property string value: ""

                Text {
                    anchors.left: parent.left
                    anchors.baseline: vText.baseline
                    text: stat.label
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.Medium
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 0.8 * root.s
                }

                Text {
                    id: vText
                    anchors.right: parent.right
                    anchors.left: parent.left
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideMiddle
                    text: stat.value
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 12.5 * root.s
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }

            StatRow { label: "Bande"; value: root.netInfo.FREQ || "—" }
            StatRow { label: "Adresse IP"; value: root.netInfo.IP || "—" }
            StatRow { label: "Passerelle"; value: root.netInfo.GW || "—" }
            StatRow { label: "DNS"; value: root.netInfo.DNS || "—" }
            StatRow { label: "Adresse MAC"; value: root.unescapeColons(root.netInfo.MAC) || "—" }
            StatRow { label: "Interface"; value: root.wifiIface }
        }

        /**
         * Consommation cumulée par SSID (WifiUsage.qml, échantillonnée toutes
         * les 10 s tant que Quickshell tourne) : visible même hors connexion
         * pour garder l'historique des réseaux déjà visités, pas seulement
         * celui du moment.
         */
        Column {
            width: parent.width
            topPadding: 16 * root.s
            spacing: 9 * root.s
            visible: usageRepeater.count > 0

            Rectangle {
                width: parent.width
                height: 1
                color: Ui.flat ? "transparent" : Theme.hair
            }

            Text {
                topPadding: 14 * root.s
                text: "CONSOMMATION"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.Medium
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 0.8 * root.s
            }

            Repeater {
                id: usageRepeater
                model: WifiUsage.gbList()

                Item {
                    required property var modelData
                    width: parent ? parent.width : 0
                    height: usageVal.implicitHeight

                    Text {
                        anchors.left: parent.left
                        anchors.right: usageVal.left
                        anchors.rightMargin: 10 * root.s
                        anchors.baseline: usageVal.baseline
                        elide: Text.ElideRight
                        text: parent.modelData.ssid
                        color: Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 11.5 * root.s
                    }

                    Text {
                        id: usageVal
                        anchors.right: parent.right
                        text: parent.modelData.gb.toFixed(2) + " Go"
                        color: Theme.cream
                        font.family: Theme.font
                        font.weight: Font.DemiBold
                        font.pixelSize: 12 * root.s
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }
}
