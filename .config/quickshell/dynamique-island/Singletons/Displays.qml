pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Modes d'écran quand un écran externe (HDMI) est branché : Étendu · Miroir · Externe seul · Portable seul.
 * L'état se lit dans `hyprctl monitors all` (écrans allumés, miroir) ; le changement passe par gestion-capot-ecrans.sh,
 * exactement comme la page Réglages › Écrans (règle du capot, relue par le script). Le bouton 4 en 1 du dock s'en sert.
 */
Singleton {
    id: root

    readonly property string script: Quickshell.env("HOME") + "/.config/Scripts/hypr/gestion-capot-ecrans.sh"
    readonly property string internal: "eDP-1"
    property var monitors: []
    /** Écran externe branché (allumé ou non). */
    readonly property var external: monitors.filter(function (m) { return m.name !== root.internal && m.name.indexOf("HEADLESS") !== 0; })[0] || null
    readonly property bool connected: external !== null
    readonly property var inner: monitors.filter(function (m) { return m.name === root.internal; })[0] || null
    /** "etendu" | "externe-seul" | "interne-seul". */
    readonly property string mode: {
        if (!connected || !inner) return "interne-seul";
        if (external.disabled) return "interne-seul";
        if (inner.disabled) return "externe-seul";
        return "etendu";
    }
    /** État cassé : deux écrans allumés qui se chevauchent, ou un miroir résiduel (le mode miroir n'existe plus). Le mode se lit
     *  alors « étendu » : sans ce drapeau, un clic sur « Étendre » était ignoré (« déjà en étendu ») et rien ne le réparait. */
    readonly property bool broken: {
        if (!connected || !inner || external.disabled || inner.disabled) return false;
        if ((external.mirrorOf && external.mirrorOf !== "none") || (inner.mirrorOf && inner.mirrorOf !== "none")) return true;
        var iw = inner.width / inner.scale, ih = inner.height / inner.scale, ew = external.width / external.scale, eh = external.height / external.scale;
        return inner.x < external.x + ew && inner.x + iw > external.x && inner.y < external.y + eh && inner.y + ih > external.y;
    }
    readonly property var order: ["etendu", "externe-seul", "interne-seul"]
    readonly property var glyphs: ({ "etendu": "display-extend", "externe-seul": "monitor", "interne-seul": "computer" })
    readonly property var labels: ({ "etendu": "Étendre", "externe-seul": "Écran externe seul", "interne-seul": "Portable seul" })
    property bool busy: false

    readonly property string layoutScript: Quickshell.env("HOME") + "/.config/Scripts/hypr/ecran-disposition.sh"
    /** Identité de l'écran externe (réglages retenus par écran). */
    readonly property string extKey: external ? (external.name + ":" + (external.model || "")) : ""
    property var prefs: ({})
    function loadPrefs() { try { root.prefs = JSON.parse(Flags.displayPrefs || "{}") || {}; } catch (e) { root.prefs = {}; } }
    function savePref(field, value) {
        if (!root.extKey.length) return;
        var p = JSON.parse(JSON.stringify(root.prefs)), cur = p[root.extKey] || {};
        cur[field] = value; p[root.extKey] = cur;
        root.prefs = p; Flags.displayPrefs = JSON.stringify(p);
    }
    Connections { target: Flags; function onDisplayPrefsChanged() { root.loadPrefs(); } }
    Component.onCompleted: { loadPrefs(); loadProfiles(); }
    /** Position retenue de l'écran externe : "left" | "right" | "above". */
    readonly property string pos: (prefs[extKey] && prefs[extKey].pos) || "right"
    /** Fréquences proposées par l'écran à sa définition actuelle (arrondies, décroissantes). */
    readonly property var rates: {
        if (!external || !external.availableModes) return [];
        var res = external.width + "x" + external.height + "@", seen = {}, out = [];
        for (var i = 0; i < external.availableModes.length; i++) {
            var m = external.availableModes[i];
            if (m.indexOf(res) !== 0) continue;
            var hz = Math.round(parseFloat(m.substring(res.length)));
            if (!seen[hz]) { seen[hz] = true; out.push(hz); }
        }
        return out.sort(function (a, b) { return b - a; });
    }
    readonly property int refreshNow: external ? Math.round(external.refreshRate) : 0
    readonly property bool vrrNow: external ? (external.vrr === true) : false


    // ── Profils d'écrans (4 au plus) : mode, position, fréquence, VRR, volume, luminosités. Un clic dans la carte Écrans remet tout.
    //    Un profil « au branchement » s'applique tout seul quand l'écran pour lequel il a été enregistré est branché.
    property var profiles: []
    property int activeIdx: -1
    property var pending: null
    function loadProfiles() { try { root.profiles = JSON.parse(Flags.displayProfiles || "[]") || []; } catch (e) { root.profiles = []; } }
    function storeProfiles(list) { root.profiles = list; Flags.displayProfiles = JSON.stringify(list); }
    Connections { target: Flags; function onDisplayProfilesChanged() { root.loadProfiles(); } }
    readonly property var shortNames: ({ "etendu": "Étendu", "externe-seul": "Externe", "interne-seul": "Portable" })
    readonly property var posNames: ({ "left": "gauche", "right": "droite", "above": "haut" })
    /** Enregistre l'état actuel (volume : 0..1, lu par le dock). */
    function saveProfile(vol) {
        if (root.profiles.length >= 4) return;
        var base = root.shortNames[root.mode] + (root.mode === "etendu" ? " · " + root.posNames[root.pos] : ""), name = base, n = 2;
        while (root.profiles.some(function (q) { return q.n === name; })) name = base + " " + (n++);
        var p = { n: name, m: root.mode, pos: root.pos, hz: root.refreshNow, vrr: root.vrrNow, vol: Math.round(vol * 100) / 100,
                  br: Math.round(Backlight.brightness * 100) / 100, eb: ExtBrightness.ready ? Math.round(ExtBrightness.value * 100) / 100 : null,
                  ext: root.extKey, auto: false };
        var l = root.profiles.slice(); l.push(p);
        root.storeProfiles(l); root.activeIdx = l.length - 1;
    }
    function deleteProfile(i) {
        var l = root.profiles.slice(); l.splice(i, 1); root.storeProfiles(l); root.activeIdx = -1;
    }
    function toggleAuto(i) {
        var l = JSON.parse(JSON.stringify(root.profiles)); if (!l[i]) return;
        var on = !l[i].auto;
        // un seul profil « au branchement » par écran
        for (var k = 0; k < l.length; k++) if (l[k].ext === l[i].ext) l[k].auto = false;
        l[i].auto = on; root.storeProfiles(l);
    }
    function applyProfile(i) {
        var p = root.profiles[i]; if (!p || root.busy) return;
        root.activeIdx = i; root.pending = p;
        if (root.connected && p.m !== root.mode) root.setMode(p.m);
        else { profileDelay.interval = 150; profileDelay.restart(); }
    }
    Timer { id: profileDelay; onTriggered: { root.refresh(); profileQueue.restart(); } }
    Timer {
        id: profileQueue; interval: 1300
        onTriggered: {
            var p = root.pending; root.pending = null; if (!p) return;
            if (root.connected && root.mode !== "interne-seul") {
                var q = [];
                if (p.m === "etendu" && root.mode === "etendu") q.push(["disposition", p.pos]);
                if (p.hz) q.push(["refresh", String(p.hz)]);
                q.push(["vrr", p.vrr ? "1" : "0"]);
                root.applyQueue = q; pumpTimer.restart();
                if (p.eb !== null && p.eb !== undefined && ExtBrightness.ready) ExtBrightness.setValue(p.eb);
            }
            if (p.br > 0) Devices.setBacklight(Math.round(p.br * 100));
            if (p.vol >= 0) Quickshell.execDetached(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", String(p.vol)]);
        }
    }

    /** Ouvre le sélecteur de fonds : au survol d'un fond, de petites cases d'écran permettent de l'appliquer à UN écran seulement. */
    function pickWallpaper() { Quickshell.execDetached(["qs", "-p", Quickshell.env("HOME") + "/.config/quickshell/dynamique-island", "ipc", "call", "dynamique-island", "wallpaper", ""]); }
    /** Remet le fond actuel (celui du portable) sur tous les écrans. */
    function sameWallpaperEverywhere() {
        Quickshell.execDetached(["sh", "-c", "cur=\"$(head -n 1 \"${XDG_STATE_HOME:-$HOME/.local/state}/dynamique-island-wallpaper\" 2>/dev/null)\"; [ -f \"$cur\" ] && exec bash \"$HOME/.config/quickshell/dynamique-island/scripts/wallpaper.sh\" set \"$cur\" all"]);
    }


    // ── Effet de transition (components/DisplayFx.qml) : un seul signal, 0,8 s après le dernier changement pour ne pas rejouer les
    //    états intermédiaires d'un branchement (écran vu d'abord éteint, puis étendu). Rien avant la première lecture ni au démarrage.
    signal fx(string kind, string detail)
    property bool fxReady: false
    property string fxPending: ""
    onModeChanged: if (fxReady && connected) { fxPending = mode; fxTimer.restart(); }
    onConnectedChanged: if (fxReady) { fxPending = connected ? "plug" : "unplug"; fxTimer.restart(); }
    Timer { interval: 6000; running: true; onTriggered: root.fxReady = true }
    Timer {
        id: fxTimer; interval: 800
        onTriggered: {
            var k = root.fxPending; root.fxPending = ""; if (!k) return;
            // un branchement suivi de son mode (écran étendu) : on montre le mode, plus parlant
            if (k === "plug" && root.connected && root.mode !== "interne-seul") k = root.mode;
            root.fx(k, root.external ? (root.external.description || root.external.name) : "");
        }
    }

    function runLayout(args) {
        if (layoutProc.running) return;
        layoutProc.command = [root.layoutScript].concat(args);
        layoutProc.running = true;
    }
    function setPos(pos) { root.savePref("pos", pos); root.runLayout(["disposition", pos]); }
    function setRefresh(hz) { root.savePref("hz", hz); root.runLayout(["refresh", String(hz)]); }
    function setVrr(on) { root.savePref("vrr", on); root.runLayout(["vrr", on ? "1" : "0"]); }
    /** Au branchement : remet l'écran dans la disposition / fréquence / VRR retenues pour LUI (mode Étendre seulement pour la position). */
    function applyStored() {
        if (!connected) return;
        for (var i = 0; i < profiles.length; i++) if (profiles[i].auto && profiles[i].ext === extKey) { applyProfile(i); return; }
        var p = prefs[extKey]; if (!p) return;
        applyQueue = [];
        if (p.pos && p.pos !== "right" && mode === "etendu") applyQueue.push(["disposition", p.pos]);
        if (p.hz && p.hz !== refreshNow && rates.indexOf(p.hz) >= 0) applyQueue.push(["refresh", String(p.hz)]);
        if (p.vrr === true && !vrrNow) applyQueue.push(["vrr", "1"]);
        pumpTimer.restart();
    }
    property var applyQueue: []
    Timer { id: pumpTimer; interval: 900; onTriggered: { if (root.applyQueue.length === 0) return; if (!layoutProc.running) root.runLayout(root.applyQueue.shift()); pumpTimer.restart(); } }
    Process { id: layoutProc; onExited: settle.restart() }

    /** Son automatique sur la sortie HDMI selon l'écran (réglage AUDIO_AUTO_SWITCH du capot). */
    property bool audioAuto: true
    function setAudioAuto(on) {
        root.audioAuto = on;
        Quickshell.execDetached(["bash", root.script, "config", "set", "AUDIO_AUTO_SWITCH", on ? "1" : "0"]);
    }
    Process {
        id: audioProbe
        command: ["bash", root.script, "config", "get", "AUDIO_AUTO_SWITCH"]
        stdout: StdioCollector { onStreamFinished: { var v = this.text.trim().replace(/^.*=/, ""); if (v.length) root.audioAuto = v !== "0"; } }
    }

    function refresh() { if (!probe.running) probe.running = true; if (!audioProbe.running) audioProbe.running = true; }

    /** Applique un mode (même chemin que Réglages › Écrans). */
    function setMode(m) {
        if (root.busy || root.order.indexOf(m) < 0) return;
        if (m === root.mode && !root.broken) return;
        root.busy = true;
        // Changement TEMPORAIRE : le mode passe par l'environnement du script (il l'emporte sur lid.conf) et n'est PAS enregistré.
        // Le mode par défaut au branchement d'un écran HDMI reste celui de lid.conf (LID_OPEN_MODE=etendu).
        var env = (m === "externe-seul") ? "LID_CLOSE_MODE=externe-seul" : "LID_OPEN_MODE=" + m;
        var action = (m === "externe-seul") ? "forcer-fermer" : "forcer-ouvrir";
        applyProc.command = ["bash", "-c", env + " CAPOT_LOCK_WAIT_SECS=15 LOCK_SANS_EXTERNE=0 SUSPEND_SANS_EXTERNE=0 '" + root.script + "' " + action];
        applyProc.running = true;
    }
    // Garde : si le script ne rend jamais la main (verrou, hyprctl bloqué), l'interrupteur ne reste pas gelé sur « occupé ».
    Timer { interval: 60000; running: root.busy; onTriggered: root.busy = false }

    Process {
        id: probe
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: { try { root.monitors = JSON.parse(this.text); } catch (e) {} }
        }
    }
    Process {
        id: applyProc
        onExited: { root.busy = false; settle.restart(); if (root.pending) { profileDelay.interval = 3000; profileDelay.restart(); } root.unplugDone(); }
    }
    /** « Débrancher proprement » : passe en Portable seul (les fenêtres reviennent sur le portable) puis prévient qu'on peut débrancher. */
    property bool unplugAsked: false
    function unplugSafe() {
        if (root.busy || !root.connected) return;
        if (root.mode === "interne-seul") { root.unplugAsked = true; root.unplugDone(); return; }
        root.unplugAsked = true;
        root.setMode("interne-seul");
    }
    function unplugDone() {
        if (!root.unplugAsked) return;
        root.unplugAsked = false;
        Quickshell.execDetached(["notify-send", "-a", "Écrans", "-i", "video-display", "-t", "4000", "Tu peux débrancher l'écran", "Les fenêtres sont revenues sur le portable."]);
    }
    Timer { id: settle; interval: 1500; onTriggered: root.refresh() }
    Timer { id: debounce; interval: 500; onTriggered: root.refresh() }
    Timer { interval: 10000; running: true; repeat: true; triggeredOnStart: true; onTriggered: root.refresh() }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            var n = event.name;
            if (n === "monitoradded" || n === "monitoraddedv2" || n === "monitorremoved" || n === "monitorremovedv2" || n === "configreloaded")
                debounce.restart();
        }
    }
}
