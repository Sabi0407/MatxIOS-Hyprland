pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../components"

/**
 * Page « Infos Wi-Fi » du centre de contrôle (clic droit ou appui long sur la tuile Wi-Fi) : détail de la connexion et consommation par
 * réseau. Une lecture nmcli/ip à chaque ouverture ; LC_ALL=C force les mots anglais, que le filtre de la ligne active attend.
 * Piège QML : ne jamais appeler une propriété `data`, c'est la liste des enfants de tout Item (d'où `netInfo`).
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true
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

    readonly property bool online: wifiOn && wifiActive ? true : false

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 8 * root.s

        PageHead {
            s: root.s
            title: "INFOS WI-FI"
            back: root.inCard
            onBacked: root.requestBack()
            info: root.online ? "Connecté" : (root.wifiOn ? "Non connecté" : "Désactivé")
        }

        CaseNiveau {
            visible: root.online
            s: root.s
            width: parent.width
            name: root.online ? (root.wifiActive.name || "Réseau") : ""
            info: Math.round(root.wifiLevel * 100) + " % de signal"
            frac: root.wifiLevel
        }

        CaseInfos {
            visible: root.online
            s: root.s
            width: parent.width
            rows: [["Bande", root.netInfo.FREQ || "—"], ["Adresse IP", root.netInfo.IP || "—"], ["Passerelle", root.netInfo.GW || "—"],
                ["DNS", root.netInfo.DNS || "—"], ["Adresse MAC", root.unescapeColons(root.netInfo.MAC) || "—"], ["Interface", root.wifiIface]]
        }

        // ── Consommation cumulée par réseau (WifiUsage), même hors connexion
        Column {
            visible: usage.rows.length > 0
            width: parent.width
            topPadding: 6 * root.s
            spacing: 8 * root.s

            PageHead { s: root.s; title: "CONSOMMATION" }
            CaseInfos {
                id: usage
                s: root.s
                width: parent.width
                rows: WifiUsage.gbList().map(u => [u.ssid, u.gb < 1 ? Math.round(u.gb * 1000) + " Mo" : u.gb.toFixed(1).replace(".", ",") + " Go"])
            }
        }
    }
}
