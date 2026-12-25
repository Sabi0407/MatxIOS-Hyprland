pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Réseau » de la fenêtre Réglages, en deux onglets (Wi-Fi, VPN).
 *  - Wi-Fi : radio on/off, réseau connecté et signal (nmcli, relu toutes les
 *    5 s), test de débit, partage (mot de passe, QR code), bande, priorité,
 *    reconnexion auto, oubli ; choix d'un réseau dans la carte Wi-Fi de l'île.
 *  - VPN : ProtonVPN (marche/arrêt, pays, serveur et charge, serveur plus
 *    léger) et Home VPN en split tunnel (Vpn.qml, comme la carte de l'île).
 */
Column {
    id: page

    property string tab: "wifi"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap


    property bool wifiOn: false
    property string ssid: ""
    property int signal: 0
    property string ip: ""
    property string bandRate: ""

    function nmUnescape(x) { return x.replace(/\\(.)/g, "$1"); }

    Process {
        id: wifiProbe
        command: ["sh", "-c",
            // LC_ALL : en français nmcli répond « oui » et non « yes », le réseau connecté n'apparaissait jamais.
            "export LC_ALL=C.UTF-8; nmcli -t -f WIFI g 2>/dev/null; "
            + "nmcli -t -f ACTIVE,SIGNAL,BAND,RATE,SSID dev wifi 2>/dev/null | grep '^yes:' | head -1; "
            + "ip -4 -o addr show scope global 2>/dev/null | awk '$2 !~ /^(wg|proton|tun)/ {split($4,a,\"/\"); print \"IP \" a[1]; exit}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = this.text.split("\n");
                var ap = [], ip = "";
                for (var i = 1; i < l.length; i++) {
                    if (l[i].indexOf("yes:") === 0) ap = l[i].split(":");
                    else if (l[i].indexOf("IP ") === 0) ip = l[i].slice(3).trim();
                }
                page.wifiOn = (l[0] || "").trim() === "enabled";
                page.signal = ap.length >= 5 ? parseInt(ap[1]) || 0 : 0;
                page.bandRate = ap.length >= 5 ? [ap[2], ap[3]].filter(function (x) { return x.length > 0; }).join(" · ") : "";
                page.ip = ip;
                page.ssid = ap.length >= 5 ? page.nmUnescape(ap.slice(4).join(":")) : "";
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
    function ipc(args) { IleBus.call(args[0], args.slice(1)); }

    // ── Profil enregistré du réseau connecté (bande, priorité, reconnexion, secret) ──
    property bool hasProfile: false
    property bool profAuto: true
    property int profPrio: 0
    property string profBand: ""
    property string keyMgmt: ""
    /** Le réseau émet sur 2,4 ET 5 GHz : on peut forcer une bande. */
    property bool bandsBoth: false
    readonly property bool secured: page.keyMgmt !== ""

    onSsidChanged: {
        page.hideSecret();
        page.hasProfile = false;
        page.loadProfile();
    }

    function loadProfile() {
        if (!page.ssid.length || profileProc.running)
            return;
        profileProc.ssid = page.ssid;
        profileProc.running = true;
    }

    Process {
        id: profileProc
        property string ssid: ""
        command: ["sh", "-c",
            "g() { nmcli -g \"$1\" connection show id \"$2\" 2>/dev/null; }; "
            + "a=$(g connection.autoconnect \"$1\") || exit 0; "
            + "printf 'A %s\\nP %s\\nM %s\\nK %s\\n' \"$a\" \"$(g connection.autoconnect-priority \"$1\")\" "
            + "\"$(g 802-11-wireless.band \"$1\")\" \"$(g 802-11-wireless-security.key-mgmt \"$1\")\"; "
            + "LC_ALL=C.UTF-8 nmcli -t -f BAND,SSID dev wifi list --rescan no",
            "sh", profileProc.ssid]
        stdout: StdioCollector {
            onStreamFinished: {
                if (profileProc.ssid !== page.ssid) {
                    Qt.callLater(page.loadProfile);
                    return;
                }
                var v = {}, g = false, a = false;
                var l = this.text.split("\n");
                for (var i = 0; i < l.length; i++) {
                    if (/^[APMK] /.test(l[i])) {
                        v[l[i][0]] = l[i].slice(2).trim();
                        continue;
                    }
                    var k = l[i].indexOf(":");
                    if (k < 0 || page.nmUnescape(l[i].slice(k + 1)) !== page.ssid)
                        continue;
                    if (l[i].indexOf("2.4") === 0) g = true;
                    else if (l[i].indexOf("5") === 0) a = true;
                }
                page.hasProfile = v.A !== undefined;
                page.profAuto = v.A !== "no";
                page.profPrio = parseInt(v.P) || 0;
                page.profBand = v.M || "";
                page.keyMgmt = v.K || "";
                page.bandsBoth = g && a;
            }
        }
    }

    function profModify(prop, value, reconnect) {
        if (modProc.running || !page.ssid.length)
            return;
        modProc.command = ["sh", "-c",
            "nmcli connection modify id \"$1\" \"$2\" \"$3\" && { [ \"$4\" = 1 ] && nmcli connection up id \"$1\"; true; }",
            "sh", page.ssid, prop, value, reconnect ? "1" : "0"];
        modProc.running = true;
    }
    Process {
        id: modProc
        onExited: page.loadProfile()
    }

    // ── Mot de passe et QR code ──
    /** "" | "pw" (affiché en clair) | "qr" : ce que l'utilisateur a demandé. */
    property string secretWanted: ""
    property string secretSsid: ""
    property string password: ""
    property bool passwordRead: false
    property string qrPath: ""

    function hideSecret() {
        if (page.qrPath.length)
            Quickshell.execDetached(["rm", "-f", page.qrPath]);
        page.qrPath = "";
        page.password = "";
        page.passwordRead = false;
        page.secretWanted = "";
    }
    Component.onDestruction: { page.hideSecret(); Vpn.sessionViewers = Math.max(0, Vpn.sessionViewers - 1); }
    // Durée et volume de la session ProtonVPN : relevés seulement pendant que cette page est ouverte (Vpn.sessionViewers).
    Component.onCompleted: Vpn.sessionViewers++

    /** Authentification d'abord (YubiKey ou mot de passe, carte de l'île), puis lecture du secret. */
    function askSecret(what) {
        if (page.secretWanted === what) {
            page.hideSecret();
            return;
        }
        if (authProc.running || readProc.running)
            return;
        page.hideSecret();
        page.secretWanted = what;
        page.secretSsid = page.ssid;
        if (what === "qr" && !page.secured) {
            page.runQr("");
            return;
        }
        AuthAgent.pendingLabel = what === "qr" ? "Afficher le QR code Wi-Fi" : "Afficher le mot de passe Wi-Fi";
        authProc.running = true;
    }
    Process {
        id: authProc
        command: ["pkexec", "/usr/bin/true"]
        onExited: (code) => {
            AuthAgent.pendingLabel = "";
            if (code === 0 && page.secretWanted.length && page.secretSsid === page.ssid) {
                readProc.command = ["nmcli", "-s", "-g", "802-11-wireless-security.psk", "connection", "show", "id", page.secretSsid];
                readProc.running = true;
            } else {
                page.hideSecret();
                if (code === 126 || code === 127)
                    Quickshell.execDetached(["notify-send", "-a", "Wi-Fi", "Mot de passe non affiché", "Authentification annulée"]);
            }
        }
    }
    Process {
        id: readProc
        stdout: StdioCollector {
            onStreamFinished: {
                if (!page.secretWanted.length || page.secretSsid !== page.ssid)
                    return;
                var pw = this.text.replace(/\n+$/, "");
                if (page.secretWanted === "pw") {
                    page.password = pw;
                    page.passwordRead = true;
                } else if (pw.length) {
                    page.runQr(pw);
                } else {
                    page.hideSecret();
                    Quickshell.execDetached(["notify-send", "-a", "Wi-Fi", "QR code impossible", "Mot de passe de ce réseau introuvable dans NetworkManager"]);
                }
            }
        }
    }

    /** Le mot de passe passe par stdin, jamais en argument ; il ne sert qu'au QR, sans être affiché. */
    function runQr(pw) {
        qrProc.pw = pw;
        qrProc.command = ["python3", "-I", Quickshell.env("HOME") + "/.config/Scripts/quickshell/wifi-qr.py", page.secretSsid,
            !page.secured ? "nopass" : (page.keyMgmt === "none" ? "WEP" : "WPA")];
        qrProc.running = true;
    }
    Process {
        id: qrProc
        property string pw: ""
        property string err: ""
        stdinEnabled: true
        onStarted: write(qrProc.pw + "\n")
        stderr: StdioCollector { onStreamFinished: qrProc.err = this.text.trim() }
        stdout: StdioCollector {
            onStreamFinished: {
                var path = this.text.trim();
                qrProc.pw = "";
                if (path.length && page.secretWanted === "qr" && page.secretSsid === page.ssid) {
                    page.qrPath = path;
                } else if (path.length) {
                    Quickshell.execDetached(["rm", "-f", path]);
                } else {
                    page.hideSecret();
                    Quickshell.execDetached(["notify-send", "-a", "Wi-Fi", "QR code impossible", qrProc.err.length ? qrProc.err.split("\n").pop() : "Le générateur n'a rien renvoyé"]);
                }
            }
        }
    }

    // ═══ WI-FI ═════════════════════════════════════════════════════════
    ReglagesGroupe {
        title: "Wi-Fi"
        visible: page.tab === "wifi"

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
                + (page.bandRate ? " · " + page.bandRate : "")
                + (Vpn.onHomeLan ? " · maison" : "") : "Pas connecté"
            icon: "hotspot"
            Row {
                spacing: 8
                ReglagesBouton {
                    visible: page.ssid.length > 0
                    label: "Déconnecter"
                    onClicked: {
                        WifiWatch.hush(12000);
                        Quickshell.execDetached(["nmcli", "connection", "down", "id", page.ssid]);
                    }
                }
                ReglagesBouton {
                    label: "Choisir un réseau"
                    primary: true
                    onClicked: page.ipc(["wifiCard", ""])
                }
            }
        }
        SettingsRow {
            info: "Mesure ta vitesse de connexion."
            visible: page.wifiOn && page.ssid.length > 0
            name: "Test de débit"
            icon: "gauge"
            ReglagesBouton {
                label: "Lancer"
                onClicked: page.ipc(["wifiCardView", "", "nettest"])
            }
        }
        SettingsRow {
            visible: page.wifiOn && page.hasProfile
            name: "Partager ce réseau"
            info: "Demande la YubiKey ou le mot de passe de session. Le QR code se scanne avec l'appareil photo du téléphone."
            icon: "lock"
            Row {
                spacing: 8
                ReglagesBouton {
                    visible: page.secured
                    label: page.secretWanted === "pw" ? "Masquer" : "Mot de passe"
                    onClicked: page.askSecret("pw")
                }
                ReglagesBouton {
                    label: page.secretWanted === "qr" ? "Fermer le QR code" : "QR code"
                    onClicked: page.askSecret("qr")
                }
            }
        }
        Item {
            visible: page.passwordRead
            width: parent.width
            height: visible ? 34 : 0
            TextEdit {
                anchors.centerIn: parent
                readOnly: true
                selectByMouse: true
                selectionColor: Theme.verm
                text: page.password.length ? page.password : "Aucun mot de passe enregistré"
                color: page.password.length ? Theme.flameCore : Theme.faint
                font.family: Theme.font
                font.pixelSize: 13
            }
        }
        Item {
            visible: page.qrPath.length > 0
            width: parent.width
            height: visible ? 232 : 0
            Rectangle {
                anchors.centerIn: parent
                width: 220
                height: 220
                radius: Ui.shape(16)
                color: "#ffffff"
                Image {
                    anchors.fill: parent
                    anchors.margins: 8
                    source: page.qrPath.length ? "file://" + page.qrPath : ""
                    sourceSize: Qt.size(660, 660)
                    fillMode: Image.PreserveAspectFit
                }
            }
        }
        SettingsRow {
            visible: page.wifiOn && page.hasProfile && (page.bandsBoth || page.profBand !== "")
            name: "Bande"
            info: "Changer de bande reconnecte le Wi-Fi."
            icon: "wifi"
            SettingsSeg {
                plain: true
                options: [{ label: "Auto", value: "" }, { label: "5 GHz", value: "a" }, { label: "2,4 GHz", value: "bg" }]
                value: page.profBand
                onPicked: (v) => {
                    if (v === page.profBand) return;
                    WifiWatch.hush(20000);
                    page.profModify("802-11-wireless.band", v, true);
                }
            }
        }
        SettingsRow {
            visible: page.wifiOn && page.hasProfile
            name: "Réseau prioritaire"
            info: "Choisi en premier quand plusieurs réseaux connus sont à portée."
            icon: "wifi"
            LinkToggle {
                on: page.profPrio > 0
                onToggled: {
                    page.profPrio = page.profPrio > 0 ? 0 : 10;
                    page.profModify("connection.autoconnect-priority", String(page.profPrio), false);
                }
            }
        }
        SettingsRow {
            info: "Se reconnecte tout seul aux réseaux enregistrés."
            visible: page.wifiOn && page.hasProfile
            name: "Se reconnecter automatiquement"
            icon: "refresh"
            LinkToggle {
                on: page.profAuto
                onToggled: {
                    page.profAuto = !page.profAuto;
                    page.profModify("connection.autoconnect", page.profAuto ? "yes" : "no", false);
                }
            }
        }
        SettingsRow {
            info: "Voir et oublier les réseaux Wi-Fi mémorisés."
            visible: page.wifiOn
            name: "Réseaux enregistrés"
            icon: "computer"
            last: true
            Row {
                spacing: 8
                ReglagesBouton {
                    visible: page.hasProfile
                    label: "Oublier ce réseau"
                    danger: true
                    onClicked: {
                        WifiWatch.hush(12000);
                        Quickshell.execDetached(["nmcli", "connection", "delete", "id", page.ssid]);
                    }
                }
                ReglagesBouton {
                    label: "Connexions"
                    onClicked: Quickshell.execDetached(["nm-connection-editor"])
                }
            }
        }
    }

    // ═══ VPN ═══════════════════════════════════════════════════════════
    ReglagesGroupe {
        title: "ProtonVPN"
        visible: page.tab === "vpn"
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
            info: "Pays du serveur ProtonVPN."
            name: "Pays"
            icon: "map-pin"
            Row {
                spacing: 6
                Repeater {
                    model: Vpn.shownCountries
                    delegate: Rectangle {
                        id: cc
                        required property var modelData
                        readonly property bool on: Vpn.activeCountry === cc.modelData.code
                        width: ccText.implicitWidth + 20
                        height: 26
                        radius: Ui.shape(12)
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
            info: "Passe sur un serveur moins chargé du même pays."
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
            flag: "protonAutoReconnect"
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
            flag: "vpnAutoUntrusted"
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
                        radius: Ui.shape(12)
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
            flag: "protonAutoLoad"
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
        visible: page.tab === "vpn"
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
