// Bruits d'ambiance (pluie, vent, café…) : boucles ogg de ~/.local/share/dynamique-island/ambiance/ jouées par mpv, pilotées par la carte « Ambiance ».
// Les sons sont fabriqués par Scripts/system/ile/ambiance-generate.sh ; tout fichier ajouté dans le dossier apparaît dans la carte.
// mpv tourne sans configuration (--no-config : ni uosc, ni MPRIS, donc rien dans la carte média) et se pilote par sa prise IPC
// (volume, arrêt). Il survit à un redémarrage de l'île : au démarrage, l'île le retrouve (adopt) et reprend la main, le son ne coupe pas.
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    /** Pour que shell.qml l'instancie au démarrage (reprise d'un son en cours). */
    readonly property bool ready: true

    readonly property string dir: Quickshell.env("HOME") + "/.local/share/dynamique-island/ambiance"
    readonly property string runDir: Quickshell.env("XDG_RUNTIME_DIR")
    /** Prise IPC du lecteur en cours : une par lancement, pour qu'un lecteur qui s'éteint n'efface jamais celle du suivant. */
    property string sockPath: ""
    property int launches: 0

    /** [{ id, label, path }] dans l'ordre d'affichage. */
    property var sounds: []
    /** Identifiant du son qui joue ("" = silence). */
    property string playing: ""
    /** Un lecteur tourne (le nôtre ou un lecteur repris au démarrage). */
    property bool alive: false
    /** Son à lancer dès que le précédent s'est arrêté (changement de son sans doubler). */
    property string want: ""
    /** Son demandé avant que la liste des fichiers soit lue (premier appel après le démarrage de l'île). */
    property string queued: ""
    property bool fading: false
    /** Heure d'arrêt automatique en ms (0 = jamais) et durée choisie en minutes. */
    property double stopAt: 0
    property int timerMin: 0
    property double nowMs: Date.now()
    readonly property int minutesLeft: stopAt > 0 ? Math.max(0, Math.ceil((stopAt - nowMs) / 60000)) : 0

    readonly property real volume: Flags.ambVolume
    /** Échelle de mpv : cubique, 100 = niveau du fichier (-24 dB), 130 maximum. */
    readonly property int mpvVolume: Math.round(Math.max(0, Math.min(1, volume)) * 130)

    readonly property var labels: ({
        "pluie-fenetre": "Pluie à la fenêtre", "pluie-toit": "Pluie sur un toit", "pluie-foret": "Pluie en forêt", "pluie": "Pluie",
        "orage-cabane": "Orage en cabane", "ruisseau": "Ruisseau", "foret-riviere": "Forêt et rivière", "mer": "Mer", "vent": "Vent",
        "feu": "Feu de cheminée", "cafe": "Café", "bruit-brun": "Bruit brun", "bruit-rose": "Bruit rose"
    })
    readonly property var order: ["pluie-fenetre", "pluie-toit", "pluie-foret", "pluie", "orage-cabane", "ruisseau", "foret-riviere",
        "mer", "vent", "feu", "cafe", "bruit-brun", "bruit-rose"]

    /** Icône d'un son (même jeu de traits que le reste de l'île) et sa teinte en style iOS. Un son ajouté à la main prend « music ». */
    function glyphOf(id) {
        if (id.indexOf("pluie") === 0) return "rain";
        if (id.indexOf("orage") === 0) return "cloud-lightning";
        if (id === "ruisseau") return "droplet";
        if (id.indexOf("foret") === 0) return "trees";
        if (id === "mer") return "waves";
        if (id === "vent") return "wind";
        if (id === "feu") return "flame";
        if (id === "cafe") return "coffee";
        if (id.indexOf("bruit") === 0) return "audio-lines";
        return "music";
    }
    function hueOf(id) {
        if (id.indexOf("pluie") === 0) return "#4aa3ff";
        if (id.indexOf("orage") === 0) return "#8e7bff";
        if (id === "ruisseau") return "#2fc4c4";
        if (id.indexOf("foret") === 0) return "#3fbf6b";
        if (id === "mer") return "#2f8cf0";
        if (id === "vent") return "#7fd1c2";
        if (id === "feu") return "#ff8a3d";
        if (id === "cafe") return "#c98a5a";
        if (id.indexOf("bruit") === 0) return "#9aa0a6";
        return "#ff6f91";
    }

    /** Ajoute des fichiers audio (glisser-déposer ou « Ajouter ») : convertis au niveau commun par ambiance-import.sh, puis liste relue. */
    function importFiles(paths) {
        if (!paths || paths.length === 0 || importer.running) return;
        importer.command = ["sh", "-c", 'for f; do "$HOME/.config/Scripts/system/ile/ambiance-import.sh" "$f"; done', "_"].concat(paths);
        importer.running = true;
    }
    readonly property bool importing: importer.running
    Process { id: importer; onExited: root.refresh() }

    function labelOf(id) {
        if (root.labels[id]) return root.labels[id];
        var s = id.replace(/[-_]+/g, " ");
        return s.charAt(0).toUpperCase() + s.slice(1);
    }

    function refresh() { if (!lister.running) lister.running = true; }

    function find(id) {
        for (var i = 0; i < root.sounds.length; i++)
            if (root.sounds[i].id === id) return root.sounds[i];
        return null;
    }

    /** Lance ce son, ou l'arrête s'il joue déjà. */
    function toggle(id) {
        if (root.alive && root.playing === id && root.want === "") { root.stop(); return; }
        root.play(id);
    }

    function play(id) {
        if (!root.find(id)) { root.queued = id; root.refresh(); return; }
        root.fading = false;
        fadeTimer.stop();
        if (root.alive) { root.want = id; root.quit(); }
        else root.begin(id);
    }

    function begin(id) {
        var s = root.find(id);
        if (!s) return;
        root.want = "";
        root.launches++;
        root.sockPath = root.runDir + "/island-ambiance-" + Date.now() + ".sock";
        root.playing = id;
        root.alive = true;
        Flags.ambLast = id;
        player.command = ["mpv", "--no-config", "--no-video", "--no-terminal", "--really-quiet", "--load-scripts=no",
            "--loop-file=inf", "--audio-client-name=island-ambiance", "--volume-max=130", "--volume=" + root.mpvVolume,
            "--af=lavfi=[afade=t=in:st=0:d=3]", "--input-ipc-server=" + root.sockPath, "--", s.path];
        player.running = true;
        connectTimer.restart();
    }

    function send(cmd) {
        if (!sock.connected) return false;
        sock.write(JSON.stringify({ command: cmd }) + "\n");
        sock.flush();
        return true;
    }

    /** Demande à mpv de se fermer (sans la prise : signal sur notre propre processus). */
    function quit() {
        if (!root.send(["quit"]) && player.running) player.running = false;
    }

    /** Arrêt avec une descente du volume d'une seconde. */
    function stop() {
        root.want = "";
        root.stopAt = 0;
        root.timerMin = 0;
        if (!root.alive) { root.playing = ""; return; }
        if (sock.connected) { root.fading = true; fadeStep = 0; fadeTimer.restart(); }
        else root.quit();
    }

    function setVolume(v) {
        Flags.ambVolume = Math.max(0, Math.min(1, v));
        if (!root.fading) root.send(["set_property", "volume", root.mpvVolume]);
    }

    function setTimer(minutes) {
        root.timerMin = minutes;
        root.nowMs = Date.now();
        root.stopAt = minutes > 0 ? root.nowMs + minutes * 60000 : 0;
    }

    /** Le lecteur s'est arrêté (fin du processus ou prise fermée, le premier des deux). */
    function ended() {
        if (!root.alive) return;
        root.alive = false;
        root.fading = false;
        fadeTimer.stop();
        root.playing = "";
        if (root.want !== "") beginTimer.restart();
    }

    property int fadeStep: 0
    Timer {
        id: fadeTimer
        interval: 100
        repeat: true
        onTriggered: {
            root.fadeStep++;
            root.send(["set_property", "volume", Math.round(root.mpvVolume * Math.max(0, 1 - root.fadeStep / 10))]);
            if (root.fadeStep >= 10) { fadeTimer.stop(); root.quit(); }
        }
    }

    // Laisse l'ancien lecteur finir de se fermer avant d'en lancer un autre.
    Timer { id: beginTimer; interval: 250; onTriggered: if (root.want !== "") root.begin(root.want) }

    Timer {
        interval: 1000
        repeat: true
        running: root.stopAt > 0
        onTriggered: {
            root.nowMs = Date.now();
            if (root.nowMs >= root.stopAt) root.stop();
        }
    }

    Process {
        id: player
        onExited: { sock.connected = false; root.ended(); }
    }

    // La prise de mpv n'existe qu'une fois le lecteur démarré.
    Timer {
        id: connectTimer
        interval: 500
        onTriggered: if (root.alive) sock.connected = true
    }
    Socket {
        id: sock
        path: root.sockPath
        onConnectedChanged: if (!connected) root.ended()
    }

    // Reprise d'un lecteur lancé avant un redémarrage de l'île : son, prise, puis état.
    Process {
        id: adopter
        // [m] : le motif ne se retrouve pas lui-même dans la ligne de commande du shell.
        command: ["sh", "-c", "pgrep -af '[a]udio-client-name=island-ambiance' | head -n 1"]
        stdout: StdioCollector {
            onStreamFinished: {
                var line = text.trim();
                if (line === "") return;
                var ms = line.match(/--input-ipc-server=(\S+)/);
                var fs = line.match(/ -- (.+)$/);
                if (!ms || !fs) return;
                var base = fs[1].split("/").pop().replace(/\.[^.]+$/, "");
                root.sockPath = ms[1];
                root.playing = base;
                root.alive = true;
                sock.connected = true;
            }
        }
    }

    Process {
        id: lister
        command: ["sh", "-c", "ls -1 \"$1\" 2>/dev/null", "_", root.dir]
        stdout: StdioCollector {
            onStreamFinished: {
                var found = {};
                var names = text.split("\n");
                for (var i = 0; i < names.length; i++) {
                    var m = names[i].match(/^(.+)\.(ogg|oga|opus|mp3|wav|flac|m4a)$/i);
                    if (m) found[m[1]] = names[i];
                }
                var out = [];
                for (var j = 0; j < root.order.length; j++)
                    if (found[root.order[j]]) { out.push({ id: root.order[j], label: root.labelOf(root.order[j]), glyph: root.glyphOf(root.order[j]), path: root.dir + "/" + found[root.order[j]] }); delete found[root.order[j]]; }
                Object.keys(found).sort().forEach(function (k) {
                    out.push({ id: k, label: root.labelOf(k), glyph: root.glyphOf(k), path: root.dir + "/" + found[k] });
                });
                root.sounds = out;
                if (root.queued !== "") { var q = root.queued; root.queued = ""; root.play(q); }
            }
        }
    }

    Component.onCompleted: { root.refresh(); adopter.running = true; }
}
