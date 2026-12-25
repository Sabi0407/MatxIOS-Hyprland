pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Deux VPN WireGuard distincts, suivis independamment :
 *  - ProtonVPN : pilote via le CLI officiel `protonvpn` (daemon proton.VPN
 *    en root, aucun privilege requis cote client) — connect toujours sur le
 *    pays protonCountry (Roumanie par défaut), disconnect simple. L'etat reste sonde via nmcli puisque le
 *    CLI cree quand meme un profil WireGuard actif dessous.
 *  - Home VPN : un fichier /etc/wireguard/<homeConfName>.conf pilote par
 *    `wg-quick` en direct (meme mecanisme que les alias vpnon/vpnoff), donc
 *    hors de portee de nmcli. `wg-quick` a besoin de root et aucune regle
 *    sudo sans mot de passe n'existe pour ca : la bascule passe par `pkexec`,
 *    qui affiche le prompt graphique polkit standard plutot que d'echouer
 *    silencieusement (execDetached ne peut pas repondre a un prompt sudo
 *    interactif).
 * Sonde legere toutes les 5s pour les deux ; le clic sur le cadenas de la
 * carte wifi ouvre un choix (voir wifiCard dans Pill.qml) plutot que de
 * basculer un seul VPN implicite.
 */
Singleton {
    id: root

    /** Nom du fichier de conf Home VPN dans /etc/wireguard (sans ".conf") —
     *  a corriger si ce n'est pas le bon (impossible a lire /etc/wireguard
     *  sans mot de passe root pour le deviner automatiquement). */
    property string homeConfName: "wg0"
    /** Pays ProtonVPN (code ISO), choisi dans la bulle débit et gardé dans
     *  Flags (Roumanie par défaut). Suit aussi le serveur réel : une connexion
     *  lancée ailleurs (terminal, repli sur les Pays-Bas) le met à jour (syncChosen). */
    readonly property string protonCountry: Flags.protonCountry || "RO"
    readonly property var countries: [
        { code: "RO", name: "Roumanie" },
        { code: "FR", name: "France" },
        { code: "LU", name: "Luxembourg" },
        { code: "CH", name: "Suisse" },
        { code: "IS", name: "Islande" },
        { code: "PA", name: "Panama" }
    ]
    /** Noms des pays hors de la liste : connexion depuis le terminal, repli sur les Pays-Bas, profil « Libre ». */
    readonly property var otherNames: ({ NL: "Pays-Bas", DE: "Allemagne", BE: "Belgique", ES: "Espagne", IT: "Italie",
        PT: "Portugal", GB: "Royaume-Uni", UK: "Royaume-Uni", IE: "Irlande", SE: "Suède", NO: "Norvège", DK: "Danemark",
        FI: "Finlande", AT: "Autriche", PL: "Pologne", CZ: "Tchéquie", MD: "Moldavie", HR: "Croatie", MT: "Malte",
        LV: "Lettonie", US: "États-Unis", CA: "Canada", JP: "Japon", SG: "Singapour", AU: "Australie" })
    function countryName(code) {
        for (var i = 0; i < countries.length; i++)
            if (countries[i].code === code) return countries[i].name;
        return root.otherNames[code] || code;
    }
    /** Pays réellement utilisé : celui du serveur connecté ; sinon (déconnecté, ou bascule lancée par l'île en cours)
     *  le pays choisi. Avant, la case allumée était toujours le pays choisi : connecté aux Pays-Bas depuis le terminal,
     *  la carte restait sur RO. */
    readonly property string activeCountry: protonConnected && !protonToggling && connectedCountry !== "" ? connectedCountry : protonCountry
    /** Cases de pays : la liste, plus le pays actuel s'il n'en fait pas partie (ex. NL). */
    readonly property var shownCountries: {
        var c = root.activeCountry;
        for (var i = 0; i < countries.length; i++)
            if (countries[i].code === c) return countries;
        return c ? countries.concat([{ code: c, name: root.countryName(c) }]) : countries;
    }
    /** Le pays choisi suit le serveur réel une fois la connexion stable : la reconnexion automatique retourne alors là où
     *  l'on était (et plus sur l'ancien choix). Pas en Secure Core : « CH-FR#1 » donnerait le pays d'entrée. */
    function syncChosen() {
        if (root.protonConnected && !root.protonToggling && root.protonMode !== "secure"
                && root.connectedCountry !== "" && root.connectedCountry !== Flags.protonCountry)
            Flags.protonCountry = root.connectedCountry;
    }
    onConnectedCountryChanged: syncChosen()
    onProtonTogglingChanged: syncChosen()
    /** Pays du serveur actuel ("IS#12" → "IS"), "" si inconnu. */
    readonly property string connectedCountry: {
        var m = root.lastLocation.match(/^([A-Z]{2})[-#]/);
        return root.protonConnected && m ? m[1] : "";
    }

    /** Choisit le pays et (re)connecte ProtonVPN dessus. */
    function useCountry(code) {
        if (root.protonToggling)
            return;
        if (!root.modeOk(code))
            return;
        if (root.protonConnected && root.connectedCountry === code && Flags.protonCountry === code)
            return;
        Flags.protonCountry = code;
        root.connectWith(code);
    }

    /** Mode de connexion : p2p (défaut, transfert de port), standard ou
     *  secure (Secure Core : entrée dans un pays très protecteur, sortie dans
     *  le pays choisi). */
    readonly property string protonMode: Flags.protonMode === "standard" || Flags.protonMode === "secure" ? Flags.protonMode : "p2p"
    readonly property string modeFlag: protonMode === "p2p" ? "--p2p" : protonMode === "secure" ? "--securecore" : ""
    /** Pays de sortie qui ont au moins un serveur Secure Core (liste lue dans
     *  le cache du CLI) ; vide = pas encore connu, tout est permis. */
    property string scCountries: ""
    function modeOk(code) {
        return root.protonMode !== "secure" || root.scCountries.length === 0 || root.scCountries.indexOf(code) >= 0;
    }
    /** (Re)connecte sur le pays et le mode choisis. */
    function connectWith(code) {
        Flags.protonWanted = true;
        root.protonForceCheckPending = false;
        // Home VPN en split tunnel : il reste allumé (cohabite avec ProtonVPN).
        // Déjà connecté : le CLI remplace le tunnel directement (pas de coupure
        // préalable) ; échec → coupure puis connexion classique (sauf Secure
        // Core : pas de repli sans la protection demandée, le tunnel reste).
        root.runProton(true, root.protonConnected
            ? "protonvpn connect --country \"$0\" " + root.modeFlag + " && exit 0; "
                + (root.protonMode === "secure" ? "exit 1" : root.downCmd + "; " + root.upCmd)
            : root.upCmd, code);
    }
    /** Réglages du CLI (`protonvpn config`) : Kill Switch (coupe Internet si le
     *  tunnel tombe) et NetShield (off | malware-only | malware-ads-trackers).
     *  Lus au démarrage, à chaque (dé)connexion et après chaque changement. */
    property bool killSwitch: false
    property string netshield: "off"
    property bool killSwitchBusy: false
    function setKillSwitch(on) {
        if (root.killSwitchBusy || root.protonToggling)
            return;
        var val = on ? "standard" : "off";
        if (root.protonConnected) {
            // Le CLI refuse de changer ce réglage tant que le VPN est
            // connecté : coupure, réglage, puis reconnexion (même pays et mode).
            Flags.protonWanted = true;
            root.runProton(true, root.downCmd + "; protonvpn config set kill-switch " + val + "; " + root.upCmd, root.connectedCountry || root.protonCountry);
            return;
        }
        root.cfgSet(["kill-switch", val]);
    }
    function setNetshield(v) {
        if (root.killSwitchBusy || root.protonToggling || v === root.netshield)
            return;
        if (root.protonConnected) {
            // Réglage appliqué par une nouvelle connexion : le tunnel est
            // remplacé directement (même repli que useCountry).
            Flags.protonWanted = true;
            root.runProton(true, "protonvpn config set netshield " + v + " && protonvpn connect --country \"$0\" " + root.modeFlag + " && exit 0; "
                + (root.protonMode === "secure" ? "exit 1" : root.downCmd + "; " + root.upCmd), root.connectedCountry || root.protonCountry);
            return;
        }
        root.cfgSet(["netshield", v]);
    }
    function cfgSet(args) {
        root.killSwitchBusy = true;
        cfgSetProc.command = ["protonvpn", "config", "set"].concat(args);
        cfgSetProc.running = true;
    }
    /** Le CLI `protonvpn` lit sa session dans le trousseau GNOME. Trousseau VERROUILLÉ (il ne l'est pas ouvert à la connexion) :
     *  chaque appel reste bloqué sur la demande de déverrouillage (14 s d'attente, ou indéfiniment : `config list` est resté
     *  43 min suspendu, la connexion aussi), et les relevés toutes les 30 s empilaient ces processus. Les relevés ne lancent donc
     *  le CLI que trousseau ouvert, avec un délai maximum. */
    // gdbus et pas busctl : des lectures busctl simultanées font planter gnome-keyring (bug amont n° 195).
    readonly property string keyringOpen: "gdbus call --session --dest org.freedesktop.secrets --object-path /org/freedesktop/secrets/aliases/default --method org.freedesktop.DBus.Properties.Get org.freedesktop.Secret.Collection Locked 2>/dev/null | grep -q '<false>'"
    property bool ksKnown: false
    Timer { interval: 120000; running: !root.ksKnown; repeat: true; onTriggered: if (!ksProbe.running) ksProbe.running = true }
    Process {
        id: ksProbe
        running: true
        command: ["sh", "-c", root.keyringOpen + " || exit 0; timeout 20 protonvpn config list 2>/dev/null | awk '$1==\"kill-switch\"||$1==\"netshield\"{print $1, $2}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.ksKnown = this.text.indexOf("kill-switch") >= 0;
                if (!root.ksKnown) return;   // trousseau verrouillé / CLI muet : on garde l'état affiché
                var k = this.text.match(/kill-switch (\S+)/), n = this.text.match(/netshield (\S+)/);
                root.killSwitch = !!k && k[1] === "standard";
                root.netshield = n ? n[1] : "off";
            }
        }
    }
    Process {
        id: cfgSetProc
        onExited: { root.killSwitchBusy = false; ksProbe.running = true; }
    }

    /** Profils en un clic : mode + Kill Switch (+ NetShield). Le pays reste
     *  celui choisi (Secure Core : repli sur un pays compatible). */
    readonly property var profiles: [
        { key: "torrent", label: "Torrent", icon: "magnet", mode: "p2p", ks: true, ns: "" },
        { key: "standard", label: "Standard", icon: "bolt", mode: "standard", ks: false, ns: "", country: "RO" },
        // Libre : plusieurs pays peu censurés et proches de l'Europe ; à la connexion, proton-best.py mesure la latence
        // réelle des serveurs les moins chargés de chaque pays et prend le plus rapide.
        { key: "libre", label: "Libre", icon: "globe", mode: "standard", ks: true, ns: "", pool: ["MD", "HR", "MT", "LV"] }
    ]
    function profileActive(p) {
        return root.protonMode === p.mode && root.killSwitch === p.ks && (p.ns === "" || root.netshield === p.ns)
            && (!p.country || (root.connectedCountry || root.protonCountry) === p.country)
            && (!p.pool || p.pool.indexOf(root.connectedCountry) >= 0);
    }
    function applyProfile(p) {
        if (root.protonToggling || root.killSwitchBusy)
            return;
        // Clic sur le profil déjà actif et connecté = le désactiver (couper ProtonVPN et ne plus le relancer tout seul),
        // au lieu de le réappliquer (ce qui reconnectait aussitôt).
        if (root.protonConnected && root.profileActive(p)) {
            root.toggleProton();
            return;
        }
        Flags.protonMode = p.mode;
        if (p.country) Flags.protonCountry = p.country;
        if (!root.modeOk(root.protonCountry)) {
            for (var i = 0; i < countries.length; i++)
                if (root.modeOk(countries[i].code)) { Flags.protonCountry = countries[i].code; break; }
        }
        Flags.protonWanted = true;
        if (p.pool) {
            // Meilleur serveur parmi plusieurs pays (repli : le premier de la liste si la mesure échoue).
            root.runProton(true, "c=$(~/.config/Scripts/system/vpn/proton-best.py " + p.pool.join(" ") + " | awk '/^BEST/{print $2}'); [ -n \"$c\" ] || c=" + p.pool[0] + "; "
                + root.downCmd + "; protonvpn config set kill-switch " + (p.ks ? "standard" : "off")
                + (p.ns !== "" ? "; protonvpn config set netshield " + p.ns : "") + "; exec protonvpn connect --country \"$c\" " + root.modeFlag, p.pool[0]);
            return;
        }
        // Le Kill Switch ne se change que déconnecté : coupure, réglages, connexion.
        root.runProton(true, root.downCmd + "; protonvpn config set kill-switch " + (p.ks ? "standard" : "off")
            + (p.ns !== "" ? "; protonvpn config set netshield " + p.ns : "") + "; " + root.upCmd, Flags.protonCountry);
    }

    Process {
        id: scProbe
        running: true
        command: ["python3", "-c", "import json,os\n"
            + "d=json.load(open(os.path.expanduser('~/.cache/Proton/VPN/serverlist.json')))\n"
            + "print(','.join(sorted({x['ExitCountry'] for x in d['LogicalServers'] if x.get('Features',0)&1 and x.get('Status')==1})))"]
        stdout: StdioCollector { onStreamFinished: root.scCountries = this.text.trim() }
    }

    /** Connexion : serveur le plus rapide du pays choisi, selon le mode (P2P =
     *  transfert de port pour qBittorrent). Déconnexion : CLI, puis nmcli en filet de
     *  secours (CLI et NetworkManager se désynchronisent parfois). */
    /** Si le pays choisi ne répond pas (serveur en panne), repli sur les Pays-Bas. */
    readonly property string upCmd: "protonvpn connect --country \"$0\" " + root.modeFlag
        + " || { [ \"$0\" != NL ] && protonvpn connect --country NL " + root.modeFlag + "; }"
    readonly property string downCmd: "protonvpn disconnect >/dev/null 2>&1; "
        + "n=$(nmcli -t -f TYPE,NAME connection show --active | awk -F: '$1==\"wireguard\" && $2 ~ /^ProtonVPN/ {print $2; exit}'); "
        + "[ -n \"$n\" ] && nmcli connection down \"$n\" >/dev/null 2>&1; true"
    /** État visé par le clic en cours, et nombre de vérifications restantes. */
    property bool protonExpected: false
    property int protonChecks: 0
    /** Lance une bascule SUIVIE : le bouton reste « en cours » jusqu'à ce que
     *  l'état réel rejoigne l'état visé (avant : délai fixe de 4 s, trop court
     *  pour une connexion lente → l'île affichait encore « déconnecté » et il
     *  fallait recliquer). */
    function runProton(expected, script, code) {
        root.protonToggling = true;
        root.protonExpected = expected;
        // $0 = pays, $1 = Home VPN, $2 = serveur actuel (à éviter pour « plus léger »).
        protonCmd.command = ["sh", "-c", script, code || root.protonCountry, root.homeConfName, root.protonServer || root.lastLocation];
        protonCmd.running = true;
    }

    property bool protonConnected: false
    property string protonName: ""
    property bool protonToggling: false

    property bool homeConnected: false
    property bool homeToggling: false
    /** Etat vise par le clic en cours (vrai = on vient de demander "up"),
     *  pour que homeSettle sache quand s'arreter plutot que de deviner un
     *  delai fixe (voir homeSettle). */
    property bool homeExpected: false
    property int homeSettleTries: 0

    /** Vrai entre un clic "deconnecter" et la prochaine sonde : sur cette
     *  machine le CLI `protonvpn` et NetworkManager peuvent se desynchroniser
     *  (le CLI croit deja etre deconnecte et `protonvpn disconnect` ne fait
     *  alors rien, alors que le profil WireGuard nmcli reste actif et
     *  fonctionnel) — constate en direct : `protonvpn status` -> Disconnected
     *  pendant que `nmcli connection show --active` montre toujours le
     *  profil `ProtonVPN ...` et que `proton0` transporte du trafic. Ce drapeau
     *  declenche un filet de secours nmcli si la sonde qui suit voit que la
     *  demande de deconnexion n'a rien change. */
    property bool protonForceCheckPending: false

    /** Vrai des qu'un VPN est actif, pour l'icone cadenas de la carte wifi. */
    readonly property bool connected: protonConnected || homeConnected

    /** Lieu (nom du serveur) pour la notification Proton, gardé même une
     *  fois déconnecté puisque `protonName` retombe à "" à ce moment-là. */
    property string lastLocation: ""
    /** Vrai après la toute première réponse de probe (par VPN) : évite une
     *  notif "connecté"/"déconnecté" au démarrage de Quickshell si le VPN
     *  était déjà dans cet état avant même que l'île ne se lance. */
    property bool protonProbed: false
    property bool homeProbed: false

    /** MAC de la passerelle 192.0.2.1 de la maison : reconnait le LAN maison
     *  sans se faire pieger par un autre reseau qui serait aussi en 192.0.2.0/24. */
    property string homeGatewayMac: "00:00:00:00:00:00"
    /** Vrai quand la passerelle par defaut (table main) est celle de la maison. */
    property bool onHomeLan: false

    /** "ProtonVPN US-MA#157" -> "US-MA#157" ; generique, garde le nom entier
     *  tel quel pour un profil qui ne commence pas par "ProtonVPN ". */
    /** "Islande · IS#12" pour les notifications. */
    function placeLabel() {
        var m = root.lastLocation.match(/^([A-Z]{2})[-#]/);
        if (!m) return root.lastLocation.length ? root.lastLocation : root.countryName(root.protonCountry);
        return root.countryName(m[1]) + " · " + root.lastLocation;
    }
    function locationOf(n) {
        var m = n.match(/^protonvpn\s+(.+)$/i);
        return m ? m[1] : n;
    }

    onProtonNameChanged: {
        if (protonName.length > 0) lastLocation = locationOf(protonName);
        // Autre serveur sans coupure (serveur plus léger) : charge à relire au prochain relevé court (30 s).
        if (protonConnected) { protonLoad = -1; sessionStamp.restart(); }
    }

    onProtonConnectedChanged: {
        ksProbe.running = true;
        if (!protonConnected) { root.protonLoad = -1; root.protonServer = ""; }
        else sessionStamp.restart();
        if (!protonProbed)
            return;
        if (protonConnected) {
            Quickshell.execDetached(["notify-send", "-a", "ProtonVPN", "-i", "com.protonvpn.www",
                "ProtonVPN connecté", root.placeLabel()]);
        } else {
            Quickshell.execDetached(["notify-send", "-a", "ProtonVPN", "-i", "com.protonvpn.www",
                "ProtonVPN déconnecté", root.placeLabel()]);
        }
    }

    onHomeConnectedChanged: {
        if (!homeProbed)
            return;
        if (homeConnected) {
            Quickshell.execDetached(["notify-send", "-a", "VPN", "-i", "network-vpn-symbolic",
                "Home VPN connecté", "Réseau domestique"]);
        } else {
            Quickshell.execDetached(["notify-send", "-a", "VPN", "-i", "network-vpn-disabled-symbolic",
                "Home VPN déconnecté", "Réseau domestique"]);
        }
    }

    function refresh() {
        if (!protonProbe.running)
            protonProbe.running = true;
        if (!homeProbe.running)
            homeProbe.running = true;
        if (!homeLanProbe.running)
            homeLanProbe.running = true;
    }

    /** Bascule ProtonVPN via le CLI officiel : disconnect si actif, connect
     *  sur le pays protonCountry sinon. */
    function toggleProton() {
        if (root.protonToggling)
            return;
        root.protonForceCheckPending = false;
        Flags.protonWanted = !root.protonConnected;
        if (root.protonConnected)
            root.runProton(false, root.downCmd);
        else
            // Home VPN en split tunnel (AllowedIPs = homelab seulement, depuis
            // le 18/10/2026) : les deux tunnels cohabitent, on ne coupe plus wg0.
            root.runProton(true, root.upCmd);
    }

    /** Session ProtonVPN : début de connexion et volume passé par le tunnel
     *  (compteurs de l'interface proton0, remis à zéro à chaque nouveau
     *  tunnel). Le début est retenu dans ~/.cache/dynamique-island/vpn-session
     *  avec l'index de l'interface : un redémarrage de l'île le garde, un
     *  nouveau tunnel le remet à zéro. */
    property double sessionStart: 0
    property double sessionRx: 0
    property double sessionTx: 0
    readonly property string sessionLabel: {
        if (!protonConnected || sessionStart <= 0) return "";
        var sec = Math.max(0, Math.round((sessionNow - sessionStart) / 1000));
        var h = Math.floor(sec / 3600), m = Math.floor((sec % 3600) / 60);
        var dur = h > 0 ? h + " h " + ("0" + m).slice(-2) : (m > 0 ? m + " min" : "< 1 min");
        function go(b) { return b >= 1e9 ? (b / 1e9).toFixed(1).replace(".", ",") + " Go" : Math.round(b / 1e6) + " Mo"; }
        return "Connecté depuis " + dur + " · " + go(sessionRx) + " ↓ · " + go(sessionTx) + " ↑";
    }
    property double sessionNow: Date.now()
    /** Pages qui affichent sessionLabel (Réglages › Réseau) : le relevé ne tourne que si l'une est ouverte (23/12/2026 :
     *  il lançait sh + 3 cat toutes les 5 s en permanence, le VPN restant connecté). */
    property int sessionViewers: 0
    /** Relevé unique peu après une connexion ou un changement de serveur : note l'heure de début du nouveau tunnel
     *  (cache vpn-session, par ifindex) même quand aucune page ne regarde, sinon « Connecté depuis » partirait de
     *  l'ouverture de Réglages. Ne lit que /sys (jamais `protonvpn status`, qui casse une connexion en cours). */
    Timer { id: sessionStamp; interval: 3000; onTriggered: if (!sessionProbe.running) sessionProbe.running = true }
    Process {
        id: sessionProbe
        command: ["sh", "-c", `
            d=/sys/class/net/proton0
            [ -d "$d" ] || { echo "0 0 0"; exit 0; }
            idx=$(cat $d/ifindex); f="\${XDG_CACHE_HOME:-$HOME/.cache}/dynamique-island/vpn-session"
            read -r oidx start < "$f" 2>/dev/null
            if [ "$oidx" != "$idx" ]; then start=$(date +%s%3N); mkdir -p "\${f%/*}"; echo "$idx $start" > "$f"; fi
            echo "$start $(cat $d/statistics/rx_bytes) $(cat $d/statistics/tx_bytes)"
        `]
        stdout: StdioCollector {
            onStreamFinished: {
                var p = this.text.trim().split(/\s+/);
                root.sessionStart = Number(p[0]) || 0;
                root.sessionRx = Number(p[1]) || 0;
                root.sessionTx = Number(p[2]) || 0;
                root.sessionNow = Date.now();
            }
        }
    }
    Timer {
        interval: 5000
        repeat: true
        running: root.protonConnected && root.sessionViewers > 0
        triggeredOnStart: true
        onTriggered: if (!sessionProbe.running) sessionProbe.running = true
    }

    property string protonServer: ""
    property int protonLoad: -1
    property int highLoadCount: 0
    property int downCount: 0
    property double lastAuto: 0
    /** Au plus un changement automatique toutes les 5 min (fonction et non
     *  propriété : une liaison sur Date.now() ne se réévalue jamais). */
    function canAutoNow() { return Date.now() - root.lastAuto > 300000; }
    /** Seuil de charge (%) du changement automatique ; 0 = désactivé. */
    readonly property int autoLoad: Flags.protonAutoLoad
    /** Change de serveur pour le P2P le MOINS CHARGÉ du même pays, serveur
     *  actuel exclu (bouton « Serveur plus léger » de la bulle, ou
     *  automatiquement si la charge reste au-dessus du seuil). Le tunnel est
     *  remplacé directement par le CLI, sans `disconnect` avant : le kill
     *  switch est coupé, Internet passe par la route normale pendant les
     *  quelques secondes de la bascule. proton-lighter.py choisit le serveur
     *  (le CLI prend sinon le meilleur score Proton, pas la plus faible
     *  charge) ; échec → ancien chemin (coupure puis serveur le plus rapide). */
    readonly property string lighterCmd: "~/.config/Scripts/system/vpn/proton-lighter.py \"$0\" \"$2\" \"" + root.modeFlag + "\" && exit 0; "
        + (root.protonMode === "secure" ? "exit 1" : root.downCmd + "; " + root.upCmd)
    /** Serveur choisi par la dernière bascule (« NL#612 »), lu sur la sortie
     *  de proton-lighter.py pour la notification de fin. */
    property string lighterName: ""
    property int lighterLoad: -1
    property bool lighterAuto: false
    function reconnectLighter(auto) {
        if (root.protonToggling) return;
        var code = root.connectedCountry || root.protonCountry;
        root.lighterName = "";
        root.lighterAuto = auto === true;
        Flags.protonWanted = true;
        root.runProton(true, root.lighterCmd, code);
    }
    function autoLog(msg) {
        Quickshell.execDetached(["sh", "-c", "printf '%s %s\\n' \"$(date '+%F %T')\" \"$0\" >> \"${XDG_STATE_HOME:-$HOME/.local/state}/island-vpn.log\"", msg]);
    }
    Process {
        id: loadProbe
        /* `protonvpn status` donne la charge ; quand le CLI se croit déconnecté
         * alors que le tunnel NetworkManager est actif (désynchronisation
         * connue), la charge est relue par proton-lighter.py --load. */
        command: ["sh", "-c", "o=$(" + root.keyringOpen + " && timeout 20 protonvpn status 2>/dev/null); "
            + "if printf '%s' \"$o\" | grep -q 'Load:'; then printf '%s' \"$o\"; else "
            + "n=$(nmcli -t -f TYPE,NAME connection show --active | awk -F: '$1==\"wireguard\" && $2 ~ /^ProtonVPN / {sub(/^ProtonVPN /,\"\",$2); print $2; exit}'); "
            + "[ -n \"$n\" ] && ~/.config/Scripts/system/vpn/proton-lighter.py --load \"$n\" 2>/dev/null | sed -n 's/^LOAD \\([^ ]*\\) \\(.*\\)$/Server: \\1\\nLoad: \\2/p'; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                var t = this.text, srv = t.match(/Server:\s*(\S+)/), ld = t.match(/Load:\s*(\d+)/);
                root.protonServer = srv ? srv[1] : "";
                root.protonLoad = ld ? parseInt(ld[1]) : -1;
                // Charge au-dessus du seuil deux relevés de suite (~1 min) : serveur plus léger.
                if (root.protonConnected && root.autoLoad > 0 && root.protonLoad >= root.autoLoad) root.highLoadCount++;
                else root.highLoadCount = 0;
                if (root.highLoadCount >= 2 && root.canAutoNow() && !root.protonToggling) {
                    root.highLoadCount = 0;
                    root.lastAuto = Date.now();
                    root.autoLog("auto: charge " + root.protonLoad + " % sur " + root.protonServer + " -> serveur plus léger");
                    Quickshell.execDetached(["notify-send", "-a", "ProtonVPN", "-i", "com.protonvpn.www",
                        "Serveur chargé à " + root.protonLoad + " %",
                        root.protonServer + " : changement automatique, sans couper Internet"]);
                    root.reconnectLighter(true);
                }
            }
        }
    }
    /* Pas de relevé immédiat : NetworkManager voit l'interface proton0 ~0,2 s après le début de la connexion, bien avant que
     * l'agent de Proton soit prêt. Un `protonvpn status` lancé à ce moment-là réinitialise la session en cours et fait
     * échouer la connexion (« Timed out waiting for CONNECTED » ~2 s après). Premier relevé 30 s après.
     * Ensuite toutes les 3 min (30 s avant le 23/12/2026) : le CLI ne rafraîchit la charge des serveurs que toutes les
     * ~15 min (LOADS_REFRESH_INTERVAL de proton/vpn/session/servers/logicals.py). Charge inconnue (-1 : connexion
     * récente, autre serveur, échec) : relevé à 30 s. */
    Timer {
        interval: root.protonLoad < 0 ? 30000 : 180000
        repeat: true
        running: root.protonConnected && !root.protonToggling
        onTriggered: if (!loadProbe.running) loadProbe.running = true
    }
    /** Coupure non voulue (Wi-Fi, serveur tombé) : deux sondes de suite sans
     *  ProtonVPN alors qu'il est voulu → reconnexion (au plus une fois / 5 min). */
    Timer {
        interval: 10000
        repeat: true
        running: true
        onTriggered: {
            if (!Flags.protonAutoReconnect || !Flags.protonWanted || !root.protonProbed || root.protonConnected || root.protonToggling) {
                root.downCount = 0;
                return;
            }
            if (++root.downCount >= 2 && root.canAutoNow()) {
                root.downCount = 0;
                root.lastAuto = Date.now();
                // Même pays que la dernière connexion (ex. Amsterdam choisi à la
                // main), sinon celui de l'île.
                var m = root.lastLocation.match(/^([A-Z]{2})[-#]/), code = m ? m[1] : root.protonCountry;
                root.autoLog("auto: ProtonVPN coupé sans demande -> reconnexion " + code);
                root.runProton(true, root.upCmd, code);
            }
        }
    }

    Process {
        id: protonCmd
        stdout: StdioCollector { id: protonOut }
        onExited: {
            ksProbe.running = true;
            root.protonChecks = 12;
            protonVerify.restart();
            // Bascule « serveur plus léger » : proton-lighter.py annonce son choix.
            var m = protonOut.text.match(/LIGHTER (\S+) (\d+)/);
            if (m) {
                root.lighterName = m[1];
                root.lighterLoad = parseInt(m[2]);
                Quickshell.execDetached(["notify-send", "-a", "ProtonVPN", "-i", "com.protonvpn.www",
                    root.lighterAuto ? "Serveur changé automatiquement" : "Serveur plus léger",
                    m[1] + " · charge " + m[2] + " %"]);
            }
        }
    }
    /** Après la commande : resonde chaque seconde jusqu'à l'état visé
     *  (12 s max), puis libère le bouton. */
    Timer {
        id: protonVerify
        interval: 1000
        onTriggered: {
            root.refresh();
            protonVerifyDone.restart();
        }
    }
    Timer {
        id: protonVerifyDone
        interval: 400
        onTriggered: {
            if (root.protonConnected === root.protonExpected || --root.protonChecks <= 0)
                root.protonToggling = false;
            else
                protonVerify.restart();
        }
    }

    /** Bascule Home VPN via wg-quick + pkexec (voir doc du composant).
     *  Lancé par un Process suivi (homeCmd), pas execDetached : un processus
     *  détaché perd son parent et pkexec refuse alors de tourner (« Refusing
     *  to render service to dead parents ») — le clic ne faisait rien. Le code
     *  de sortie termine aussi l'état « … » tout de suite (annulé, refusé,
     *  wg-quick en échec) au lieu d'attendre 30 s, avec une notification. */
    function toggleHome() {
        if (root.homeToggling)
            return;
        // Garde-fou : deja sur le LAN maison, le tunnel ne sert a rien et
        // depend du hairpin NAT de la box (sinon plus d'internet). Couper
        // reste toujours permis.
        if (!root.homeConnected && root.onHomeLan) {
            Quickshell.execDetached(["notify-send", "-a", "VPN", "-i", "network-vpn-disabled-symbolic",
                "Home VPN inutile", "Déjà connecté au réseau de la maison"]);
            return;
        }
        root.homeToggling = true;
        root.homeExpected = !root.homeConnected;
        root.homeSettleTries = 0;
        // Split tunnel : ProtonVPN reste allumé, wg0 ne prend que le homelab.
        homeCmd.command = ["pkexec", "/usr/sbin/wg-quick", root.homeConnected ? "down" : "up", root.homeConfName];
        homeCmd.running = true;
        homeSettle.restart();
    }

    /** wg-quick sous pkexec (voir toggleHome). Sortie 0 : on resonde
     *  aussitôt ; sinon fin du « … » et notification de la raison. */
    Process {
        id: homeCmd
        stderr: StdioCollector { id: homeErr }
        onExited: (code) => {
            if (code === 0) {
                root.refresh();
                return;
            }
            root.homeToggling = false;
            homeSettle.stop();
            root.refresh();
            var err = homeErr.text.trim().split("\n").filter(function (l) { return l.indexOf("[#]") !== 0; }).pop() || "";
            var why = code === 126 ? "Authentification annulée"
                : code === 127 ? "Authentification refusée ou indisponible"
                : (err || ("wg-quick a échoué (code " + code + ")"));
            Quickshell.execDetached(["notify-send", "-a", "VPN", "-i", "network-vpn-disabled-symbolic",
                root.homeExpected ? "Home VPN non activé" : "Home VPN non coupé", why]);
            Quickshell.execDetached(["sh", "-c", "printf '%s code=%s %s\\n' \"$(date '+%F %T')\" \"$0\" \"$1\" >> \"${XDG_STATE_HOME:-$HOME/.local/state}/island-vpn.log\"",
                String(code), homeErr.text.trim().replace(/\n/g, " | ")]);
        }
    }

    Process {
        id: protonProbe
        /* NetworkManager "adopte" aussi l'interface wg0 montee par wg-quick
         * (profil externe 'wg0', type wireguard) : sans exclure ce device, le
         * Home VPN etait pris pour ProtonVPN (notif "ProtonVPN connecté wg0"). */
        command: ["sh", "-c", "nmcli -t -f TYPE,DEVICE,NAME connection show --active 2>/dev/null | awk -F: -v h='" + root.homeConfName + "' '$1==\"wireguard\" && $2!=h {sub(/^[^:]*:[^:]*:/,\"\"); print; exit}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                var line = this.text.trim();
                if (line.length > 0) {
                    // name (donc lastLocation) mis a jour avant connected :
                    // onProtonConnectedChanged lit lastLocation, il doit deja
                    // pointer sur le nouveau lieu au moment ou il se declenche.
                    root.protonName = line;
                    root.protonConnected = true;
                } else {
                    root.protonConnected = false;
                    root.protonName = "";
                }
                root.protonProbed = true;

                if (root.protonForceCheckPending) {
                    root.protonForceCheckPending = false;
                    if (root.protonConnected && root.protonName.length > 0) {
                        Quickshell.execDetached(["nmcli", "connection", "down", root.protonName]);
                        forceDownSettle.restart();
                    }
                }
            }
        }
    }

    /** `ip link show` ne demande aucun privilege (juste lister), contrairement
     *  a `wg show` qui echoue sans root sur cette machine. */
    Process {
        id: homeProbe
        command: ["sh", "-c", "ip -o link show dev '" + root.homeConfName + "' 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.homeConnected = this.text.trim().length > 0;
                root.homeProbed = true;
            }
        }
    }

    /** Passerelle par defaut de la table main (les tunnels utilisent leurs
     *  propres tables) puis sa MAC via la table ARP, sans privilege. */
    Process {
        id: homeLanProbe
        command: ["sh", "-c", "gw=$(ip -4 route show default table main | awk '/ via / && !/ksintrf/{print $3; exit}'); "
            + "[ -n \"$gw\" ] && ip neigh show \"$gw\" | grep -qi '" + root.homeGatewayMac + "'"]
        onExited: (exitCode) => root.onHomeLan = exitCode === 0
    }

    /** Laisse le temps au CLI protonvpn de negocier la connexion WireGuard
     *  avant de resonder, plutot que d'attendre le prochain tick de 5s. */
    Timer {
        id: protonSettle
        interval: 4000
        onTriggered: {
            root.protonToggling = false;
            root.refresh();
        }
    }

    /** `nmcli connection down` est quasi instantane (pas de negociation comme
     *  le CLI protonvpn) : un court delai suffit avant de resonder. */
    Timer {
        id: forceDownSettle
        interval: 1200
        onTriggered: root.refresh()
    }

    /** pkexec attend la saisie du mot de passe dans le prompt graphique avant
     *  que wg-quick ne s'execute vraiment : un humain peut mettre plusieurs
     *  secondes a remarquer la fenetre et taper son mot de passe. Un seul
     *  delai fixe de 4s (ancien comportement) coupait "homeToggling" ET
     *  resondait AVANT que l'authentification n'ait eu lieu — repere en
     *  testant en direct `pkexec wg-quick` a la main : la premiere invocation
     *  a mis plus de 4s a aboutir, donnant l'impression que le clic du
     *  panneau n'avait rien fait alors que wg-quick n'avait meme pas encore
     *  demarre. Resonde par petites touches plutot qu'une seule fois a
     *  l'aveugle : s'arrete tot si l'etat observe rejoint l'etat vise,
     *  abandonne apres ~30s (mot de passe refuse/prompt ferme sans suite). */
    Timer {
        id: homeSettle
        interval: 1500
        repeat: true
        onTriggered: {
            if (root.homeConnected === root.homeExpected || root.homeSettleTries >= 20) {
                root.homeToggling = false;
                homeSettle.stop();
                return;
            }
            root.homeSettleTries++;
            root.refresh();
        }
    }

    /** Sondage de SECOURS (60 s) : les changements arrivent par `nmcli monitor` (connexion levée / coupée, ProtonVPN, Home VPN, Wi-Fi). */
    Timer {
        interval: 60000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
    Timer { id: nmDebounce; interval: 700; onTriggered: root.refresh() }
    Process {
        id: nmEvents
        running: true
        // LC_ALL=C : en français nmcli écrit « wlo1: connecté » et le test ci-dessous ne voyait jamais rien.
        command: ["env", "LC_ALL=C", "nmcli", "monitor"]
        stdout: SplitParser { onRead: line => {
            if (line.length > 0 && line.indexOf("NetworkManager is running") < 0) nmDebounce.restart();
            // Nouveau Wi-Fi / câble : vérifie un peu plus tard que ProtonVPN laisse bien passer Internet.
            if (/^(wl|en|eth)\S*: connected/.test(line)) { netCheck.restart(); untrustedCheck.interval = 5000; untrustedTries = 0; untrustedCheck.restart(); }
        } }
        onExited: nmEventsRestart.start()
    }
    /** Changement de réseau (autre Wi-Fi) : avec le Kill Switch, le tunnel resté sur l'ancien réseau bloque tout.
     *  9 s après la connexion on teste Internet (par le tunnel) ; sans réponse, ProtonVPN est coupé (ce qui retire
     *  aussi le Kill Switch) puis reconnecté sur le nouveau réseau, sans attendre le délai de 5 min. */
    Timer {
        id: netCheck
        interval: 7000
        onTriggered: {
            if (root.protonToggling) netCheck.restart();      // bascule en cours : on repasse après
            else if (!netProbe.running) netProbe.running = true;
        }
    }
    Process {
        id: netProbe
        command: ["sh", "-c", "ping -c2 -W3 1.1.1.1 >/dev/null 2>&1 || ping -c2 -W3 9.9.9.9 >/dev/null 2>&1"]
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 || !Flags.protonWanted || !Flags.protonAutoReconnect || root.protonToggling)
                return;
            var m = root.lastLocation.match(/^([A-Z]{2})[-#]/), c = m ? m[1] : root.protonCountry;
            root.autoLog("auto: autre réseau et pas d'Internet -> ProtonVPN coupé puis reconnecté " + c);
            root.lastAuto = Date.now();
            // Filet : Kill Switch resté après la coupure → profils retirés. Portail captif : on laisse la connexion libre.
            root.runProton(true, root.downCmd + "; "
                + "for k in $(nmcli -t -f NAME connection show --active | grep '^pvpn-'); do nmcli connection delete \"$k\" >/dev/null 2>&1; done; "
                + "[ \"$(LC_ALL=C nmcli networking connectivity check)\" = portal ] && exit 0; "
                + root.upCmd, c);
        }
    }
    Timer { id: nmEventsRestart; interval: 5000; onTriggered: nmEvents.running = true }

    // ── VPN automatique sur un Wi-Fi inconnu ─────────────────────────────────────────────────────────────────
    // Après chaque connexion à un réseau : si ce n'est ni le LAN de la maison ni un réseau de confiance (Réglages › Réseau),
    // ProtonVPN démarre tout seul, même s'il avait été coupé. On attend un accès Internet complet (portail captif :
    // se connecter d'abord, le VPN suit) et on ne s'en occupe qu'une fois par réseau (couper à la main n'est pas relancé).
    property string untrustedSsid: ""
    property bool untrustedDone: false
    property int untrustedTries: 0
    function trustedList() { try { var l = JSON.parse(Flags.vpnTrusted); return Array.isArray(l) ? l : []; } catch (e) { return []; } }
    function isTrusted(ssid) { return ssid !== "" && root.trustedList().indexOf(ssid) >= 0; }
    function trust(ssid) {
        if (ssid === "" || root.isTrusted(ssid)) return;
        Flags.vpnTrusted = JSON.stringify(root.trustedList().concat([ssid]));
    }
    function untrust(ssid) {
        Flags.vpnTrusted = JSON.stringify(root.trustedList().filter(function (s) { return s !== ssid; }));
        root.untrustedDone = false;   // le réseau redevient inconnu : la prochaine connexion relance la décision
        root.untrustedSsid = "";
    }
    Timer { id: untrustedCheck; interval: 5000; onTriggered: if (!untrustedProbe.running) untrustedProbe.running = true }
    Process {
        id: untrustedProbe
        // Sortie : « <1 si passerelle de la maison, sinon 0> <connectivité NetworkManager : full | portal | limited | none> »
        command: ["sh", "-c", "gw=$(ip -4 route show default table main | awk '/ via / && !/ksintrf/{print $3; exit}'); h=0; "
            + "[ -n \"$gw\" ] && ip neigh show \"$gw\" | grep -qi '" + root.homeGatewayMac + "' && h=1; "
            + "echo \"$h $(nmcli -t -g CONNECTIVITY general 2>/dev/null)\""]
        stdout: StdioCollector { onStreamFinished: root.untrustedDecide(this.text.trim()) }
    }
    function untrustedDecide(out) {
        if (!Flags.vpnAutoUntrusted || !root.protonProbed || root.protonToggling) return;
        var ssid = WifiWatch.ssid;
        if (ssid === "") return;   // câble, ou le nom du réseau n'est pas encore connu : pas de décision
        if (ssid !== root.untrustedSsid) { root.untrustedSsid = ssid; root.untrustedDone = false; }
        var p = out.split(" "), home = p[0] === "1", conn = p[1] || "";
        if (home || root.isTrusted(ssid) || root.untrustedDone) return;
        if (root.protonConnected) { root.untrustedDone = true; return; }
        if (conn !== "full") {
            // Portail captif ou réseau pas encore prêt : on réessaie toutes les 10 s pendant ~2 min.
            if (++root.untrustedTries === 1 && conn === "portal")
                Quickshell.execDetached(["notify-send", "-a", "ProtonVPN", "-i", "com.protonvpn.www", "-t", "4000",
                    "Portail captif sur « " + ssid + " »", "Le VPN démarrera dès que tu auras accès à Internet."]);
            if (root.untrustedTries <= 12) { untrustedCheck.interval = 10000; untrustedCheck.restart(); }
            return;
        }
        root.untrustedDone = true;
        var m = root.lastLocation.match(/^([A-Z]{2})[-#]/), code = m ? m[1] : root.protonCountry;
        root.autoLog("auto: Wi-Fi inconnu « " + ssid + " » -> ProtonVPN " + code);
        root.lastAuto = Date.now();
        Flags.protonWanted = true;
        Quickshell.execDetached(["notify-send", "-a", "ProtonVPN", "-i", "com.protonvpn.www", "-t", "4000",
            "VPN activé : Wi-Fi inconnu", "« " + ssid + " » n'est pas un réseau de confiance."]);
        root.runProton(true, root.upCmd, code);
    }
}
