import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower

// Données affichées sur l'écran de verrouillage : réseau (lock-status.sh), lecture en cours (MPRIS) et batterie (UPower).
// QS_LOCK_DEMO=1 : valeurs factices pour les captures de test.
Scope {
    id: root
    readonly property bool demo: (Quickshell.env("QS_LOCK_DEMO") || "") !== ""

    // Réseau
    property bool loaded: false          // premières données reçues (sinon on n'affiche pas « Hors ligne »)
    property string wifi: ""
    property int signal: 0
    property bool eth: false
    property string vpn: ""
    property string vpnName: ""
    property bool home: false

    // Batterie
    readonly property var bat: UPower.displayDevice
    readonly property bool hasBattery: demo || (bat && bat.isPresent && bat.isLaptopBattery !== false)
    readonly property int batPct: demo ? 62 : (bat ? Math.round(bat.percentage * 100) : 0)
    readonly property bool charging: demo ? false : (bat ? bat.state === UPowerDeviceState.Charging || bat.state === UPowerDeviceState.FullyCharged : false)

    // Média : la lecture publiée par l'île (island-nowplaying.json : Jellyfin/mpv, Spotify, YouTube… avec épisode et
    // vignette) est prioritaire ; à défaut, le meilleur lecteur MPRIS.
    property string npTitle: ""
    property string npArtist: ""
    property string npArt: ""
    property string npBrand: ""
    property bool npPlaying: false
    FileView {
        id: npFile
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/island-nowplaying.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                var d = JSON.parse(text());
                root.npTitle = d.title || "";
                root.npArtist = d.artist || "";
                root.npArt = d.art || "";
                root.npBrand = d.brand || "";
                root.npPlaying = !!d.playing;
            } catch (e) { root.npTitle = ""; }
        }
    }
    Timer { interval: 2500; running: true; repeat: true; onTriggered: npFile.reload() }

    readonly property var mpris: {
        var l = Mpris.players.values, best = null;
        for (var i = 0; i < l.length; i++) {
            if (npTitle !== "" && l[i].trackTitle === npTitle) return l[i];
            if (l[i].isPlaying && !best) best = l[i];
        }
        if (best) return best;
        return l.length > 0 ? l[0] : null;
    }
    readonly property var player: mpris
    readonly property bool hasMedia: demo || npTitle !== "" || (player !== null && player.trackTitle !== "")
    readonly property string mTitle: demo ? "Heart Beat" : (npTitle !== "" ? npTitle : (player ? player.trackTitle : ""))
    readonly property string mArtist: demo ? "Saison 3 · Épisode 61" : (npTitle !== "" ? npArtist : (player ? player.trackArtist : ""))
    readonly property string mArt: demo ? "" : (npTitle !== "" ? npArt : (player ? player.trackArtUrl : ""))
    readonly property bool mPlaying: demo ? true : (npTitle !== "" ? npPlaying : (player ? player.isPlaying : false))
    /** Spotify : la pochette devient un vinyle qui tourne (même rendu que la carte média de l'île). QS_LOCK_DEMO=spotify pour les tests. */
    readonly property bool isSpotify: (Quickshell.env("QS_LOCK_DEMO") || "") === "spotify"
        || (!demo && (npTitle !== "" ? npBrand === "spotify"
            : (player ? ((player.desktopEntry || "") + " " + (player.identity || "")).toLowerCase().indexOf("spotify") >= 0 : false)))
    readonly property real mProgress: demo ? 0.42 : (player && player.lengthSupported && player.length > 0 ? Math.max(0, Math.min(1, player.position / player.length)) : -1)
    function mediaPrev() { if (player && player.canGoPrevious) player.previous(); }
    function mediaToggle() { if (player && player.canTogglePlaying) player.togglePlaying(); }
    function mediaNext() { if (player && player.canGoNext) player.next(); }

    function parseStatus(txt) {
        var v = {}, lines = txt.split("\n");
        for (var i = 0; i < lines.length; i++) {
            var k = lines[i].indexOf("=");
            if (k > 0) v[lines[i].slice(0, k)] = lines[i].slice(k + 1);
        }
        loaded = true;
        wifi = v.wifi || "";
        signal = parseInt(v.signal) || 0;
        eth = v.eth === "1";
        vpn = v.vpn || "";
        vpnName = v.vpnname || "";
        home = v.home === "1";
        if (demo) { if (wifi === "") { wifi = "Maison"; signal = 78; } vpn = vpn || "IS"; }
    }

    Process {
        id: stat
        command: [Quickshell.env("HOME") + "/.config/Scripts/system/verrouillage/lock-status.sh"]
        stdout: StdioCollector { onStreamFinished: root.parseStatus(text) }
    }
    // Un relevé qui traîne (réseau lent) est abandonné au bout de 5 s pour ne jamais bloquer les suivants.
    property real _statStart: 0
    function refresh() {
        if (stat.running) {
            if (Date.now() - _statStart < 5000) return;
            stat.running = false;
        }
        _statStart = Date.now();
        stat.running = true;
    }
    FileView {
        path: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/qs-lock/status"
        blockLoading: true
        printErrors: false
        Component.onCompleted: { var t = text(); if (t && t.length > 0) root.parseStatus(t); firstRefresh.start(); }
    }
    // Premier relevé juste après le démarrage (lancer le processus pendant la construction de la scène peut échouer),
    // puis toutes les 3 s : le nom du réseau ne doit jamais attendre.
    Timer { id: firstRefresh; interval: 60; onTriggered: root.refresh() }
    Timer { interval: 3000; running: true; repeat: true; onTriggered: root.refresh() }

    // MPRIS ne notifie pas la position : on la relit chaque seconde pendant la lecture.
    Timer {
        interval: 1000; running: root.player !== null && root.player.isPlaying; repeat: true
        onTriggered: root.player.positionChanged()
    }
}
