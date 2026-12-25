pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking

/**
 * Notifie la perte et le retour du Wi-Fi : « Wi-Fi perdu » quand la connexion tombe sans que tu l'aies coupée
 * (Wi-Fi désactivé, mode avion), puis « Reconnecté (MonWiFi) après 12 s ». Une coupure de moins de 4 s (changement
 * de bande, roaming) ne notifie rien. `hush(ms)` : posé par l'île quand la coupure vient d'un clic de l'utilisateur ;
 * le réveil de veille (battement manqué) fait de même, le temps que le Wi-Fi revienne.
 */
Singleton {
    id: root

    readonly property bool ready: true
    /** Silence jusqu'à cet instant (ms) : changement voulu par l'utilisateur, ou réveil de veille. */
    property double quietUntil: 0
    function isQuiet() { return Date.now() < quietUntil; }
    function hush(ms) { quietUntil = Math.max(quietUntil, Date.now() + ms); }

    readonly property var netDevices: (typeof Networking !== "undefined" && Networking && Networking.devices) ? Networking.devices.values : []
    readonly property var wifiDev: netDevices.find(function (d) { return d && d.type === DeviceType.Wifi; }) || null
    readonly property var wifiNets: (wifiDev && wifiDev.networks) ? wifiDev.networks.values : []
    readonly property var active: wifiNets.find(function (n) { return n && n.connected; }) || null
    readonly property string ssid: active ? (active.name || "") : ""
    readonly property bool wifiOn: (typeof Networking !== "undefined" && Networking) ? Networking.wifiEnabled : false

    property string lastSsid: ""
    property bool lost: false
    property double lostAt: 0
    property bool armed: false   // vrai une fois la première connexion vue (pas de notification au démarrage)

    onSsidChanged: {
        if (ssid.length) {
            // Barre : autre réseau qu'avant → son nom s'affiche un instant dans l'encoche.
            if (root.armed && ssid !== lastSsid && Flags.mainDisplay === "stripmin") {
                OsdMsg.icon = "wifi";
                OsdMsg.text = ssid;
                OsdMsg.target = "";
                OsdMsg.pulse();
            }
            lastSsid = ssid;
            lossTimer.stop();
            if (root.lost) {
                var s = Math.round((Date.now() - root.lostAt) / 1000);
                root.lost = false;
                if (s >= 4)
                    root.note("Wi-Fi rétabli", "Reconnecté à " + ssid + " après " + root.fmt(s));
            }
            root.armed = true;
        } else if (root.armed && root.wifiOn && !root.isQuiet()) {
            lossTimer.restart();
        }
    }
    onWifiOnChanged: if (!wifiOn) { lossTimer.stop(); root.lost = false; }

    function fmt(s) { return s < 60 ? s + " s" : Math.floor(s / 60) + " min " + (s % 60) + " s"; }
    function note(title, body) {
        Quickshell.execDetached(["notify-send", "-a", "Wi-Fi", "-i", "network-wireless-symbolic", title, body]);
    }

    // Réveil de veille : le Wi-Fi se reconnecte, pas d'alerte de coupure pendant 30 s (Singletons/Veille.qml ; avant le
    // 24/12/2026 : un minuteur de 2 s qui repérait le trou laissé par la veille).
    Connections { target: Veille; function onResumed() { root.hush(30000); } }

    Timer {
        id: lossTimer
        interval: 4000
        onTriggered: {
            if (root.ssid.length === 0 && root.wifiOn && !root.isQuiet()) {
                root.lost = true;
                root.lostAt = Date.now() - 4000;
                // Bouton « Choisir un réseau » : ouvre la liste Wi-Fi de l'île (partage du téléphone, autre réseau ; 24/12/2026).
                Quickshell.execDetached(["sh", "-c",
                    "r=$(notify-send -a Wi-Fi -i network-wireless-symbolic -A reseaux='Choisir un réseau' \"$1\" \"$2\"); "
                    + "[ \"$r\" = reseaux ] && exec qs -p \"$HOME/.config/quickshell/dynamique-island\" ipc call dynamique-island wifiCardView '' wifi",
                    "sh", "Wi-Fi perdu", root.lastSsid.length ? "Connexion à " + root.lastSsid + " interrompue" : "Connexion interrompue"]);
            }
        }
    }
}
