pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications
import Quickshell.Hyprland

Singleton {
    id: root

    property var seenIds: ({})
    property var arrivalMs: ({})
    property var popups: []
    property int tick: 0
    property var expandedApps: ({})
    property var history: []
    property var userDismissed: ({})
    property var hookedIds: ({})
    /** Apps mises en sourdine (voir toggleMuteApp) : ne coupe que le toast,
     *  la notif reste suivie/visible dans le centre — même logique que DND,
     *  juste ciblée sur une appli plutôt que globale. */
    property var mutedApps: ({})
    property bool historyLoaded: false
    property bool mutedLoaded: false

    // ── Catégories, couleurs, confidentialité ─────────────────────────────
    readonly property var msgRe: /signal|telegram|discord|vesktop|whatsapp|element|slack|teams|messenger|thunderbird|mail|sms|kdeconnect/i
    readonly property var mediaRe: /spotify|mpv|jellyfin|vlc|firefox|brave|chromium|music|youtube|playerctl|jellysync|feishin|tauon/i
    /** "messages" | "medias" | "systeme" */
    function categoryOf(app, entry) {
        var k = (app || "") + " " + (entry || "");
        if (root.msgRe.test(k)) return "messages";
        if (root.mediaRe.test(k)) return "medias";
        return "systeme";
    }
    readonly property var appColors: ({ signal: "#3a76f0", telegram: "#2aabee", discord: "#5865f2", vesktop: "#5865f2",
        whatsapp: "#25d366", spotify: "#1db954", jellyfin: "#aa5cc3", jellysync: "#aa5cc3", firefox: "#ff7139", brave: "#fb542b" })
    function colorFor(app, entry) {
        var k = ((app || "") + " " + (entry || "")).toLowerCase();
        for (var name in root.appColors)
            if (k.indexOf(name) >= 0) return root.appColors[name];
        return "";
    }
    function isMessenger(n) { return !!n && root.msgRe.test((n.desktopEntry || "") + " " + (n.appName || n.app || "")); }
    /** Contenu masqué : réglage manuel, ou automatique pendant un partage d'écran ou un enregistrement de l'écran (24/12/2026 :
     *  Ne pas déranger s'active pendant l'enregistrement, mais les notifications critiques passent et finiraient dans la vidéo). */
    readonly property bool hideContent: Flags.notifPrivate || ScreenShare.active || ScreenRec.recording
    /** Crée DndHold dès le démarrage : il coupe à l'heure prévue un Ne pas déranger minuté. */
    readonly property bool _dndHoldWarm: DndHold.active

    /** Plein écran par écran (gardé pour les appels existants ; le mode
     *  concentration a été retiré : les notifs s'affichent normalement). */
    property var fullscreenMons: ({})
    function setFullscreen(mon, on) {
        var f = Object.assign({}, root.fullscreenMons);
        if (on) f[mon] = true; else delete f[mon];
        root.fullscreenMons = f;
    }

    /** Une goutte par appli non lue : [{ app, color }] (la plus récente d'abord). */
    readonly property var unreadApps: {
        var seen = {}, out = [];
        var l = tracked.slice().sort(function (a, b) { return (arrivalMs[b.id] || 0) - (arrivalMs[a.id] || 0); });
        for (var i = 0; i < l.length; i++) {
            var n = l[i];
            if (seenIds[n.id]) continue;
            var app = (n.appName && n.appName.length) ? n.appName : "System";
            if (seen[app]) continue;
            seen[app] = true;
            out.push({ app: app, color: colorFor(n.appName, n.desktopEntry) });
        }
        return out;
    }

    // ── Silence au démarrage ───────────────────────────────────────────────
    // Tant que boot-secrets.hold existe (posé par autostart.lua, retiré par session-start.sh après l'étape YubiKey ; ignoré au-delà de
    // 15 min), aucune notification n'affiche de toast ni ne fait de bruit : elles restent dans le centre. Seules celles de la YubiKey passent.
    property bool bootHold: false
    Process {
        id: holdProbe
        command: ["sh", "-c", "f=\"${XDG_RUNTIME_DIR:-/tmp}/boot-secrets.hold\"; [ -e \"$f\" ] && [ -z \"$(find \"$f\" -mmin +15)\" ]"]
        onExited: (code) => root.bootHold = (code === 0)
    }
    Timer { id: holdDebounce; interval: 200; onTriggered: if (!holdProbe.running) holdProbe.running = true }
    Timer { interval: 60000; running: root.bootHold; repeat: true; onTriggered: if (!holdProbe.running) holdProbe.running = true }
    /** UNE surveillance inotify (24/12/2026 ; avant : deux) pour boot-secrets.hold ici et qs-lock.pid (verrouillage, plus bas). */
    Process {
        id: rtEvents
        running: true
        command: ["sh", "-c", "exec inotifywait -m -q -e create -e delete -e moved_to -e moved_from -e close_write --format %f --include '/(boot-secrets\\.hold|qs-lock\\.pid)$' \"${XDG_RUNTIME_DIR:-/tmp}\""]
        stdout: SplitParser {
            onRead: (name) => {
                if (name === "boot-secrets.hold") holdDebounce.restart();
                else if (name === "qs-lock.pid") lockDebounce.restart();
            }
        }
        onExited: rtEventsRestart.start()
    }
    Timer { id: rtEventsRestart; interval: 5000; onTriggered: rtEvents.running = true }
    Component.onCompleted: holdProbe.running = true

    // ── Écran verrouillé ───────────────────────────────────────────────────
    property bool locked: false
    Process {
        id: lockProbe
        // Écran de verrouillage actif (voir lock-active.sh)
        command: ["sh", "-c", "exec \"$HOME/.config/Scripts/system/verrouillage/lock-active.sh\""]
        onExited: (code) => {
            var now = code === 0;
            root.locked = now;
        }
    }
    /** Sondage de SECOURS (20 s) : l'écran Quickshell écrit son PID dans qs-lock.pid, surveillé par rtEvents (plus haut). */
    Timer { interval: 20000; running: true; repeat: true; triggeredOnStart: true; onTriggered: if (!lockProbe.running) lockProbe.running = true }
    Timer { id: lockDebounce; interval: 300; onTriggered: if (!lockProbe.running) lockProbe.running = true }

    // ── Conversations : rafales et sourdine (27/12/2026) ───────────────────────────────────────────────
    /** Groupe Signal : le titre est « Paul dans Famille ». Renvoie [expéditeur, groupe], sinon ["", titre]. */
    function convParts(n) {
        var t = String((n && n.summary) || "").replace(/[\u200e\u200f\u2066-\u2069]/g, "");
        var m = /signal/i.test((n.desktopEntry || "") + " " + (n.appName || n.app || "")) ? /^(.+?) dans (.+)$/.exec(t) : null;
        return m ? [m[1], m[2]] : ["", t];
    }
    /** Nom de la conversation d'un message ("" si ce n'est pas une messagerie). */
    function convOf(n) { return root.isMessenger(n) ? root.convParts(n)[1] : ""; }
    /** Clé « appli<US>conversation » ("" si ce n'est pas une messagerie). */
    function convKey(n) {
        var c = root.convOf(n);
        return c ? ((n.appName || n.app || "System") + "\u001f" + c) : "";
    }

    /** Messages d'affilée d'une même conversation : clé → { id, count, ms, sound, closed }. Une seule bulle, un seul son. */
    property var bursts: ({})
    readonly property int burstGap: 20000
    /** Messages comptés par la bulle de cette notification (1 = message seul). */
    function burstCount(n) {
        var b = n ? root.bursts[root.convKey(n)] : undefined;
        return b && b.id === n.id ? b.count : 1;
    }
    /** Texte de la bulle : en rafale, le titre devient le nom du groupe, donc l'expéditeur passe devant le message. */
    function burstBody(n) {
        var who = root.burstCount(n) > 1 ? root.convParts(n)[0] : "";
        return (who ? who + " : " : "") + n.body;
    }
    /** Range un message dans la rafale de sa conversation. Renvoie vrai s'il doit sonner. */
    function burstAdd(n) {
        var key = root.convKey(n);
        if (!key) return true;
        var now = Date.now(), b = root.bursts[key];
        var shown = root.popups.some(function (p) { return p.id !== n.id && root.convKey(p) === key; });
        // Fermée par l'appli depuis plus de 1,5 s sans suite : le message a été lu ailleurs, la rafale est finie.
        var follow = !!b && (shown || (now - b.ms < root.burstGap && !(b.closed > 0 && now - b.closed > 1500)));
        var sound = !follow || now - b.sound > 60000;   // discussion qui n'arrête pas : un son par minute au plus
        var all = {};
        for (var k in root.bursts) if (now - root.bursts[k].ms < 600000) all[k] = root.bursts[k];
        all[key] = { id: n.id, count: follow ? b.count + (b.id === n.id ? 0 : 1) : 1, ms: now, sound: sound ? now : b.sound, closed: 0 };
        root.bursts = all;
        return sound;
    }
    /** La conversation a été vue (clic, effacement, appli ouverte) : le prochain message repart de 1. */
    function burstEnd(n) {
        var key = root.convKey(n);
        if (!key || root.bursts[key] === undefined) return;
        var all = Object.assign({}, root.bursts);
        delete all[key];
        root.bursts = all;
    }
    /** Bulle survolée ou en cours de réponse : aucune copie (une par écran) ne disparaît tant qu'elle est tenue. */
    property QtObject toastHolder: null
    /** Signal ferme sa notification juste avant d'afficher la suivante : la bulle est gardée 0,6 s pour être mise à jour sur place. */
    property var held: []
    Component { id: heldLock; RetainableLock { locked: true } }
    function holdPopup(n) {
        root.held = root.held.concat([{ n: n, lock: heldLock.createObject(root, { object: n }) }]);
        heldTimer.restart();
    }
    Timer {
        id: heldTimer
        interval: 600
        onTriggered: {
            var l = root.held;
            root.held = [];
            for (var i = 0; i < l.length; i++) { root.removePopup(l[i].n); l[i].lock.destroy(); }
        }
    }

    /** Conversations coupées : clé → heure de fin en ms (0 = toujours). Ni bulle ni son ; les messages restent dans le centre. */
    property var mutedConvs: ({})
    property bool mutedConvsLoaded: false
    function isConvMuted(key) {
        var u = root.mutedConvs[key];
        return u !== undefined && (u === 0 || u > Date.now());
    }
    /** Un appel entrant passe toujours, même si la conversation est coupée. */
    function isCall(n) { return /\bappel\b.*\bentrant|\bincoming\b.*\bcall/i.test((n.summary || "") + " " + (n.body || "")); }
    /** `until` : heure de fin en ms, 0 = toujours, -1 = rétablir. */
    function setConvMute(key, until) {
        if (!key) return;
        var m = Object.assign({}, root.mutedConvs);
        if (until < 0) delete m[key]; else m[key] = until;
        root.mutedConvs = m;
        if (until < 0) return;
        root.popups = root.popups.filter(function (p) { return root.convKey(p) !== key; });
        // L'OSD retire les bulles en attente : il ne s'affiche que s'il n'en reste aucune.
        if (root.popups.length > 0) return;
        OsdMsg.text = "Conversation coupée " + root.muteLabel(key); OsdMsg.icon = "speaker-off"; OsdMsg.target = ""; OsdMsg.pulse();
    }
    /** « jusqu'à 15:32 », « jusqu'à demain 08:00 », « pour toujours ». */
    function muteLabel(key) {
        var u = root.mutedConvs[key];
        if (!u) return "pour toujours";
        var d = new Date(u);
        return "jusqu'à " + (d.toDateString() === new Date().toDateString() ? "" : "demain ") + Qt.formatTime(d, "HH:mm");
    }
    Timer {
        interval: 20000
        repeat: true
        running: Object.keys(root.mutedConvs).some(function (k) { return root.mutedConvs[k] > 0; })
        triggeredOnStart: true
        onTriggered: {
            var m = {}, n = 0;
            for (var k in root.mutedConvs) if (root.isConvMuted(k)) m[k] = root.mutedConvs[k]; else n++;
            if (n > 0) root.mutedConvs = m;
        }
    }
    FileView {
        id: mutedConvsFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/notif-muted-convs.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try { var d = JSON.parse(mutedConvsFile.text()); if (d && typeof d === "object") root.mutedConvs = d; } catch (e) { /* fichier vide ou corrompu */ }
            root.mutedConvsLoaded = true;
        }
        onLoadFailed: root.mutedConvsLoaded = true
    }
    onMutedConvsChanged: if (root.mutedConvsLoaded) mutedConvsFile.setText(JSON.stringify(root.mutedConvs))

    // ── Clic sur une alerte du homelab : le service concerné (27/12/2026) ──────────────────────────────
    /** [motif, entrée d'application (~/.local/share/applications), nom] ; la première qui correspond gagne. */
    readonly property var services: [
        [/jellyfin/, "homelab-jellyfin", "Jellyfin"], [/sonarr/, "homelab-sonarr", "Sonarr"], [/radarr/, "homelab-radarr", "Radarr"],
        [/prowlarr/, "homelab-prowlarr", "Prowlarr"], [/seerr/, "homelab-seerr", "Seerr"], [/qbittorrent/, "homelab-qbittorrent", "qBittorrent"],
        [/syncthing/, "homelab-syncthing", "Syncthing"], [/vaultwarden/, "homelab-vaultwarden", "Vaultwarden"], [/anchor/, "homelab-anchor", "Anchor"],
        [/readeck/, "homelab-readeck", "Readeck"], [/freshrss/, "homelab-freshrss", "FreshRSS"], [/backrest|sauvegarde/, "homelab-backrest", "Backrest"],
        [/homepage/, "homepage-homelab", "Homepage"], [/proxmox|noyau/, "proxmox-web", "Proxmox"], [/kuma/, "homelab-kuma", "Uptime Kuma"], [/gotify/, "homelab-gotify", "Gotify"]
    ]
    function serviceIn(text) {
        for (var i = 0; i < root.services.length; i++)
            if (root.services[i][0].test(text) && DesktopEntries.byId(root.services[i][1])) return { id: root.services[i][1], label: root.services[i][2] };
        return null;
    }
    /** Ce qu'ouvre un clic sur un message Gotify : { label, id | film | homelab }, ou null (autre notification). */
    function targetOf(n) {
        if (!n || (n.appName || n.app) !== "Gotify") return null;
        var title = (n.summary || "").toLowerCase(), body = (n.body || "").toLowerCase();
        // Dernière ligne = appli Gotify qui a envoyé le message (ajoutée par gotify-notify.py).
        var from = body.trim().split("\n").pop();
        if (/^gotify : \d/.test(title)) return root.serviceIn("gotify");
        if (/à mettre à jour|^maj homelab|nettoyage du homelab|mise à jour disponible/.test(title)) return { homelab: true, label: "Homelab" };
        var film = /^importé/.test(title) ? /→ (.+?)(?: · saison \d+| \(\d{4}\)|,|\n|$)/.exec(n.body) : null;
        if (film) return { film: film[1], label: "Jellyfin" };
        if (/^(conteneur|disque|optane|proxmox|redémarrage)/.test(title)) return root.serviceIn("proxmox");
        if (/^sauvegarde/.test(title)) return root.serviceIn("backrest");
        var hit = root.serviceIn(title.replace("uptime kuma", " ")) || (/téléchargements/.test(from) ? root.serviceIn(body) || root.serviceIn("qbittorrent") : null);
        if (hit) return hit;
        if (/mises à jour/.test(from)) return { homelab: true, label: "Homelab" };
        return root.serviceIn(/services/.test(from) ? "kuma" : /système|wireguard/.test(from) ? "proxmox" : from) || root.serviceIn("gotify");
    }
    function openTarget(n) {
        var t = root.targetOf(n);
        if (!t) return false;
        if (t.homelab) Homelab.openWindow();
        else if (t.film) Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/jellyfin/jellyfin-open.sh", "--titre", t.film]);
        else DesktopEntries.byId(t.id).execute();
        return true;
    }

    /** Messagerie scratchpad (Telegram, Signal) dont `key` (id, titre ou
     *  classe) parle et qui a du non lu : sa couleur, sinon "" (point des
     *  icônes de l'île, Réglages › Scratchpad). */
    function badgeFor(key) {
        if (!Flags.scratchBadge) return "";
        var m = /telegram|signal/i.exec(key || "");
        if (!m) return "";
        var u = root.unreadApps.find(function (x) { return x.app.toLowerCase().indexOf(m[0].toLowerCase()) >= 0; });
        return u ? (u.color || Theme.vermLit) : "";
    }

    /** Ouverture d'une messagerie scratchpad : son point non lu s'efface. */
    function markAppSeenLike(key) {
        var m = /telegram|signal/i.exec(key || "");
        if (!m) return;
        var m2 = Object.assign({}, root.seenIds);
        for (var i = 0; i < tracked.length; i++)
            if ((tracked[i].appName || "").toLowerCase().indexOf(m[0].toLowerCase()) >= 0)
                m2[tracked[i].id] = true;
        root.seenIds = m2;
    }



    // ── Lecture automatique : ouvrir l'appli = avoir lu ses notifications ──────────────────────────────
    /** Classe de la fenêtre qui a le focus (événement Hyprland « activewindow »). */
    property string focusedClass: ""
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name !== "activewindow") return;
            root.focusedClass = String(event.data || "").split(",")[0].toLowerCase();
            readTimer.restart();
        }
    }
    /** Le focus doit rester 1,2 s sur la fenêtre : un simple passage (Alt+Tab) ne lit rien. */
    Timer { id: readTimer; interval: 1200; onTriggered: root.readFocusedApp() }
    readonly property var noWindowApps: ["île", "ile", "system", "gotify", "hyprland", "presse-papiers", "météo", "meteo", "terminal"]
    function windowMatches(n, cls) {
        var toks = [(n.desktopEntry || ""), (n.appName || ""), String(n.appName || "").split(" ")[0]];
        for (var i = 0; i < toks.length; i++) {
            var t = String(toks[i]).toLowerCase();
            if (t.length < 3 || root.noWindowApps.indexOf(t) >= 0) continue;
            if (cls.indexOf(t) >= 0 || (cls.length >= 4 && t.indexOf(cls) >= 0)) return true;
        }
        return false;
    }
    /** Retire du centre (sans les mettre à l'historique) les notifications de l'appli qui vient de passer au premier plan.
     *  Les alertes critiques restent : elles demandent un geste explicite. */
    function readFocusedApp() {
        if (!Flags.notifAutoRead) return;
        var cls = root.focusedClass;
        if (cls.length < 3) return;
        var gone = [];
        for (var i = 0; i < tracked.length; i++) {
            var n = tracked[i];
            if (n.urgency === NotificationUrgency.Critical) continue;
            if (root.windowMatches(n, cls)) gone.push(n);
        }
        if (gone.length === 0) return;
        var d = Object.assign({}, userDismissed);
        for (var j = 0; j < gone.length; j++) d[gone[j].id] = true;
        root.userDismissed = d;
        for (var k = 0; k < gone.length; k++) { root.removePopup(gone[k]); gone[k].dismiss(); }
    }

    // ── Priorité automatique ────────────────────────────────────────────────────────────────────────
    readonly property var lowRe: /mises? à jour|mise à jour|updates?\b|upgrade|newsletter|promo|offre spéciale|téléchargement démarré|sauvegarde (terminée|réussie|ok)|résumé des téléchargements/i
    readonly property var alertRe: /alerte|\bdown\b|injoignable|hors ligne|erreur|échec|en défaut|presque plein|est plein|panne|🔴/i
    /** 2 = haute (message, critique, alerte serveur), 1 = normale, 0 = basse (mise à jour, téléchargement lancé : pas de toast). */
    function priorityOf(n) {
        if (!n) return 1;
        var app = (n.appName || n.app || "");
        if (root.appRule(app) === "high") return 2;
        // Barre de progression (ex. mise à jour du PC) : toast normal, même si le texte parle de « mise à jour ».
        if (root.progressOf(n) >= 0) return 1;
        if (!Flags.notifSmart) return 1;
        var txt = (n.summary || "") + " " + (n.body || "");
        if (n.urgency === NotificationUrgency.Critical) return 2;
        if (root.isMessenger(n)) return 2;
        // Gotify : la priorité choisie par l'expéditeur fait foi (pont : <= 3 = urgence basse). Sans cela, le nom de l'appli
        // « Mises à jour » ajouté au texte rendait muets le rappel du homelab et les pannes DuckDNS.
        if (app === "Gotify") return n.urgency === NotificationUrgency.Low ? 0 : (root.alertRe.test(txt) ? 2 : 1);
        if (root.alertRe.test(txt) && !root.lowRe.test(txt)) return 2;
        if (root.lowRe.test(txt) || root.lowRe.test(app)) return 0;
        return 1;
    }

    // ── Fusion des doublons d'un même incident (Kuma + Gotify + alertes Proxmox) ───────────────────
    /** id → { count, sources: [noms], resolved } pour les notifications qui en ont absorbé d'autres. */
    property var dupInfo: ({})
    readonly property var svcRe: /samba|jellyfin|\barr\b|wireguard|kuma|gotify|caddy|freshrss|anchor|memos|syncthing|proxmox|qbittorrent|sonarr|radarr|prowlarr|seerr|homepage|gluetun|duckdns|internet|sauvegarde|ssh/
    function sourceLabel(n) {
        var t = ((n.summary || "") + " " + (n.body || "")).toLowerCase();
        if (/kuma/.test(t)) return "Kuma";
        if (/\bct \d+/.test(t)) return "Proxmox";
        return (n.appName && n.appName.length) ? n.appName : "System";
    }
    /** « service|down » ou « service|up » quand le texte parle d'un service connu et de son état, sinon "". */
    function incidentKey(n) {
        if (!n || root.isMessenger(n)) return "";
        var t = ((n.summary || "") + " " + (n.body || "")).toLowerCase();
        var t2 = t.replace(/uptime.?kuma/g, " ");
        var m = root.svcRe.exec(t2) || root.svcRe.exec(t);
        if (!m) return "";
        var up = /rétabli|retabli|de nouveau|résolu|repris|🟢|✅|\bup\b/.test(t);
        var down = /\bdown\b|injoignable|hors ligne|en défaut|erreur|échec|\bko\b|panne|presque plein|est plein|exited|unhealthy|🔴/.test(t);
        if (!up && !down) return "";
        return m[0] + "|" + (up ? "up" : "down");
    }
    function mergeIncident(n) {
        var key = root.incidentKey(n);
        if (!key) return;
        var svc = key.split("|")[0], up = key.split("|")[1] === "up";
        var now = Date.now(), count = 1, srcs = [root.sourceLabel(n)], gone = [], resolved = false;
        for (var i = 0; i < tracked.length; i++) {
            var o = tracked[i];
            if (o === n || o.id === n.id) continue;
            var k2 = root.incidentKey(o);
            if (!k2 || k2.split("|")[0] !== svc) continue;
            var same = k2 === key, wasDown = k2.split("|")[1] === "down";
            if (same && now - (arrivalMs[o.id] || 0) <= 20 * 60000) {
                var di = root.dupInfo[o.id];
                count += di ? di.count : 1;
                var os = di ? di.sources : [root.sourceLabel(o)];
                for (var q = 0; q < os.length; q++) if (srcs.indexOf(os[q]) < 0) srcs.push(os[q]);
                gone.push(o);
            } else if (up && wasDown && now - (arrivalMs[o.id] || 0) <= 6 * 3600000) {
                gone.push(o); resolved = true;     // le rétablissement remplace l'alerte « down » correspondante
            }
        }
        if (gone.length === 0) return;
        var d = Object.assign({}, userDismissed);
        for (var j = 0; j < gone.length; j++) d[gone[j].id] = true;
        root.userDismissed = d;
        var di2 = Object.assign({}, root.dupInfo);
        di2[n.id] = { count: count, sources: srcs, resolved: resolved };
        root.dupInfo = di2;
        for (var k = 0; k < gone.length; k++) { root.removePopup(gone[k]); gone[k].dismiss(); }
    }

    /** Image jointe à afficher en grand (capture, photo, pochette) : « file://… » ou URL du fournisseur d'images ; "" pour une simple icône d'appli. */
    function previewUrl(n) {
        var im = (n && n.image) ? String(n.image) : "";
        if (im.indexOf("image://icon//") === 0) return "file://" + im.substring(13);   // image-path : Quickshell le range sous « icon »
        if (im.indexOf("image://icon/") === 0) return "";                               // nom d'icône du thème
        return im;
    }

    // ── Progression (hint « value » 0-100 : copie, sauvegarde, téléchargement) ─────────────────────
    function progressOf(n) {
        if (!n) return -1;
        var h = n.hints;
        if (h && h.value !== undefined && h.value !== null) {
            var v = Number(h.value);
            if (!isNaN(v)) return Math.max(0, Math.min(100, v));
        }
        return -1;
    }

    // ── Actions homelab (alerte « conteneur en défaut ») ───────────────────────────────────────────
    readonly property string homelabScript: Quickshell.env("HOME") + "/.config/Scripts/system/homelab/notif-action.sh"
    /** { ct, name } quand la notification est une alerte de conteneur Docker de homelab-alerts, sinon null. */
    function homelabAction(n) {
        if (!n) return null;
        var t = (n.summary || "") + " " + (n.body || "");
        var m = /CT (\d{2,4}) \(([^)]*)\)\s*:\s*[«"]\s*([A-Za-z0-9_.-]+)\s*[»"]/.exec(t);
        if (m && /état|defaut|défaut|arrêt|exited|unhealthy|restarting/i.test(t)) return { ct: m[1], name: m[3], label: m[2] };
        return null;
    }
    /** Alerte de serveur en général (pour proposer « Ouvrir Homelab »). */
    function homelabRelated(n) {
        if (!n) return false;
        var t = (n.appName || "") + " " + (n.summary || "") + " " + (n.body || "");
        return /gotify|uptime|homelab|proxmox/i.test(n.appName || "") && /\bCT \d|conteneur|serveur|kuma|proxmox|sauvegarde|disque|mises? à jour/i.test(t);
    }
    function runHomelab(args) { Quickshell.execDetached([root.homelabScript].concat(args)); }

    /** Mode cours : notifications cachées (ni toast, ni son, absentes du centre ; rien n'est supprimé, tout revient
     *  à la sortie du mode) : Jellysync et Fusion vidéo. */
    function coursHide(app, summary, body) {
        if (!Cours.active) return false;
        var a = String(app || "");
        return /jellysync|jellyfin|fusion/i.test(a);
    }
    // ── Raccourcis clavier (IPC) : dernière notification ───────────────────
    function newest() {
        var best = null, bt = -1;
        for (var i = 0; i < tracked.length; i++) {
            var t0 = arrivalMs[tracked[i].id] || 0;
            if (t0 > bt) { bt = t0; best = tracked[i]; }
        }
        return best;
    }
    function openNewest() { var n = newest(); if (n) { activateNotif(n); removePopup(n); } }
    /** Clic sur un toast (corps ou croix) : « vu » = la notification disparaît pour de bon (toast, centre, pastille non lue).
     *  Exception : un message (Signal, Telegram…) ou une notification à réponse intégrée reste dans le centre, pour ne pas perdre une conversation.
     *  Alerte du homelab : ouvre d'abord le service concerné. */
    function dismissToast(n) {
        if (n) { openTarget(n); burstEnd(n); }
        removePopup(n);
        if (!n || isMessenger(n) || n.hasInlineReply) return;
        var d = Object.assign({}, userDismissed); d[n.id] = true; root.userDismissed = d;
        if (typeof n.dismiss === "function") n.dismiss();
    }
    function dismissNewest() {
        var n = newest();
        if (!n) return;
        var d = Object.assign({}, userDismissed); d[n.id] = true; root.userDismissed = d;
        removePopup(n);
        n.dismiss();
    }

    readonly property var tracked: server.trackedNotifications.values
    readonly property int count: tracked.length + history.length

    /** The toast actually shown is the newest popup; critical flags whether it must never be covered. */
    readonly property bool toastCritical: {
        var p = popups;
        return p.length > 0 && p[p.length - 1].urgency === NotificationUrgency.Critical;
    }

    readonly property int unread: {
        var u = 0;
        for (var i = 0; i < tracked.length; i++)
            if (!seenIds[tracked[i].id]) u++;
        return u;
    }

    readonly property var groups: {
        var map = {};
        var order = [];
        // Messageries : un groupe par conversation (« Signal · Maman », 24/12/2026), sauf quand le contenu est masqué (le nom
        // de l'expéditeur en ferait partie). Clé « appli<US>conversation », redécoupée plus bas.
        var hide = root.hideContent;
        function keyOf(app, n) { return (!hide && root.convKey(n)) || app; }
        for (var i = 0; i < tracked.length; i++) {
            var n = tracked[i];
            var app = (n.appName && n.appName.length) ? n.appName : "System";
            if (root.coursHide(app, n.summary, n.body)) continue;
            var k = keyOf(app, n);
            if (map[k] === undefined) { map[k] = []; order.push(k); }
            map[k].push({ live: true, n: n, t: arrivalMs[n.id] || 0 });
        }
        for (var j = 0; j < history.length; j++) {
            var h = history[j];
            if (root.coursHide(h.app, h.summary, h.body)) continue;
            var hk = keyOf(h.app, h);
            if (map[hk] === undefined) { map[hk] = []; order.push(hk); }
            map[hk].push({ live: false, n: h, t: h.ts || 0 });
        }
        function coalesce(list, it) {
            var last = list.length > 0 ? list[list.length - 1] : null;
            if (last && last.n.summary === it.n.summary && last.n.body === it.n.body) {
                last.count++;
                last.items.push(it.n);
            } else {
                var di = it.live ? root.dupInfo[it.n.id] : null;
                list.push({ live: it.live, n: it.n, count: di ? di.count : 1, items: [it.n], sources: di ? di.sources : [], resolved: di ? di.resolved : false });
            }
        }
        var gs = order.map(function(key) {
            var items = map[key];
            var sep = key.indexOf("\u001f");
            var app = sep < 0 ? key : key.slice(0, sep);
            var conv = sep < 0 ? "" : key.slice(sep + 1);
            items.sort(function(a, b) { return b.t - a.t; });
            var criticals = [];
            var entries = [];
            for (var k = 0; k < items.length; k++)
                coalesce(items[k].n.urgency === NotificationUrgency.Critical ? criticals : entries, items[k]);
            var preview = items.find(function(it) { return it.n.urgency !== NotificationUrgency.Critical; });
            var prio = 0;
            for (var pi = 0; pi < items.length; pi++) prio = Math.max(prio, root.priorityOf(items[pi].n));
            return {
                prio: prio,
                app: app,
                conv: conv,
                key: key,
                count: items.length,
                t: items[0].t,
                newest: items[0].n,
                preview: preview ? preview.n : items[0].n,
                criticals: criticals,
                entries: entries
            };
        });
        gs.sort(function(a, b) { return (b.prio - a.prio) || (b.t - a.t); });
        return gs;
    }

    /** Vrais logos de marque forcés : appli (nom ou entrée de bureau) → icône du
     *  thème ou fichier. Les notifications de nos scripts n'ont souvent qu'une
     *  cloche générique ; ici chaque source reconnue garde son logo. Les
     *  sources absentes de la table gardent les pictos de l'île (glyphFor). */
    readonly property var brandRules: [
        [/protonvpn|proton vpn/,                      "com.protonvpn.www"],
        [/proton ?pass|me\.proton\.pass/,             "proton-pass"],
        [/calendrier|calendar/,                       "file:proton-calendar"],
        [/qbittorrent/,                               "qbittorrent"],
        [/spotify/,                                   "spotify-client"],
        [/telegram/,                                  "org.telegram.desktop"],
        [/signal/,                                    "signal-desktop"],
        [/vesktop|discord/,                           "vesktop"],
        [/jellysync|jellyfin|séries|series|vidéos/,   "jellyfin"],
        [/localsend/,                                 "localsend"],
        [/thunar/,                                    "thunar"],
        [/mpv|conversion ts/,                         "mpv"],
        [/github|saveconfig/,                         "file:github"],
        [/gotify/,                                    "file:gotify"]
    ]
    function brandIcon(n) {
        // Le résumé ne sert qu'à ProtonVPN (notifications de nos scripts) : ailleurs il
        // ferait confondre une phrase contenant « signal » ou « calendar » avec l'appli.
        var app = ((n.appName || "") + " " + (n.desktopEntry || "")).toLowerCase();
        var all = (app + " " + (n.summary || "")).toLowerCase();
        for (var i = 0; i < brandRules.length; i++) {
            if (!brandRules[i][0].test(i === 0 ? all : app)) continue;
            var nm = brandRules[i][1];
            // Logos hors thème d'icônes : chemin direct (le thème est lu au démarrage de l'île).
            if (nm === "file:github")
                return Quickshell.env("HOME") + "/.local/share/icons/web-shortcuts/github.png";
            if (nm === "file:gotify")
                return Quickshell.env("HOME") + "/.local/share/icons/web-shortcuts/gotify.png";
            // Mises à jour du système : logo Arch (celui de la tuile MAJ du widget Homepage).
            if (nm === "file:arch")
                return "/usr/share/pixmaps/archlinux-logo.svg";
            if (nm === "file:proton-calendar")
                return Quickshell.env("HOME") + "/.local/share/icons/hicolor/scalable/apps/proton-calendar.svg";
            var p = Quickshell.iconPath(nm, true);
            if (p.length) return p;
        }
        return "";
    }

    /**
     * Picto de l'île (GlyphIcon) pour les notifications sans vrai logo d'appli :
     * icônes système génériques (dialog-*, network-*, *-symbolic…) ou aucune
     * icône. Rendu sur une pastille teintée matugen, plus propre que les
     * icônes du thème. "" = garder l'image (logo d'appli, avatar, pochette).
     */
    /** Faux pendant les premières secondes : la restauration de Flags.dnd
     *  au démarrage n'est pas un changement à annoncer. */
    property bool dndSettled: false
    Timer { running: true; interval: 4000; onTriggered: root.dndSettled = true }

    /**
     * Ne pas déranger programmé (Réglages › Notifications) : à l'heure de début le mode s'allume, à l'heure de fin il s'éteint.
     * Seuls les passages dans / hors de la plage changent l'état : un réglage manuel fait pendant la plage est respecté jusqu'à
     * la prochaine borne. Plage de nuit acceptée (22:00 → 07:00).
     */
    function minOf(hhmm) {
        var m = /^(\d{1,2}):(\d{2})$/.exec(String(hhmm));
        return m ? Math.min(23, +m[1]) * 60 + Math.min(59, +m[2]) : -1;
    }
    function inDndWindow() {
        var a = root.minOf(Flags.dndFrom), b = root.minOf(Flags.dndTo);
        if (a < 0 || b < 0 || a === b) return false;
        var d = new Date(), n = d.getHours() * 60 + d.getMinutes();
        return a < b ? (n >= a && n < b) : (n >= a || n < b);
    }
    property var lastWindow: null
    Timer {
        interval: 20000
        repeat: true
        running: Flags.dndSched
        triggeredOnStart: true
        onTriggered: {
            var w = root.inDndWindow();
            if (root.lastWindow === null) { root.lastWindow = w; if (w && !Flags.dnd) { DndMute.autoStamp = Date.now(); Flags.dnd = true; } return; }
            if (w !== root.lastWindow) { root.lastWindow = w; DndMute.autoStamp = Date.now(); Flags.dnd = w; }
        }
    }
    Connections {
        target: Flags
        function onDndSchedChanged() { root.lastWindow = null; }
    }

    /** Pictogramme Material de chaque appli reconnue : les notifications ont toutes le MÊME style (pictogramme monochrome
     *  sur pastille teintée), plus de logos de marque colorés mélangés à des icônes système. */
    readonly property var brandGlyphs: [
        [/protonvpn|proton vpn/,                      "shield"],
        [/proton ?pass|me\.proton\.pass/,             "lock-round"],
        [/calendrier|calendar/,                       "calendar"],
        [/qbittorrent/,                               "download"],
        [/spotify/,                                   "music"],
        [/telegram|signal|vesktop|discord/,           "mail"],
        [/jellysync|jellyfin|séries|series|vidéos/,   "jellyfin"],
        [/localsend/,                                 "link"],
        [/thunar/,                                    "folder"],
        [/mpv|conversion ts/,                         "video"],
        [/github|saveconfig/,                         "git"],
        [/gotify/,                                    "bell"],
        [/mises? à jour|archlinux|pacman/,            "arch"]
    ]
    function brandGlyph(n) {
        var app = ((n.appName || "") + " " + (n.desktopEntry || "")).toLowerCase();
        var all = (app + " " + (n.summary || "")).toLowerCase();
        for (var i = 0; i < brandGlyphs.length; i++)
            if (brandGlyphs[i][0].test(i === 0 ? all : app)) return brandGlyphs[i][1];
        return "";
    }

    /** "" = garder l'image (avatar d'une personne, pochette) ou le logo d'une appli reconnue ; sinon un pictogramme Material monochrome. */
    function glyphFor(n) {
        if (!n) return "";
        if (avatarOf(n).length) return "";   // photo de profil : pas de pictogramme
        var img = n.image || "";
        if (img.length && img.indexOf("image://icon/") !== 0 && !/\.svg$/i.test(img)) return "";
        if (brandIcon(n).length) return "";   // appli reconnue (Spotify, Vesktop, Telegram…) : son logo
        return appGlyph(n);
    }
    /** Pictogramme de l'appli ou du sujet, jamais vide (cloche par défaut) ; sert aussi de pastille sur un avatar. */
    function appGlyph(n) {
        if (!n) return "bell";
        var img = n.image || "";
        var bg = brandGlyph(n);
        if (bg.length) return bg;
        var ic = img.indexOf("image://icon/") === 0 ? img.substring(13) : (n.appIcon || "");
        var app = (n.appName || "").toLowerCase();
        var k = (ic + " " + app + " " + (n.summary || "")).toLowerCase();
        var rules = [
            // Mêmes pictos que les icônes de la carte wifi et de l'île.
            [/batterie faible|battery-low|battery-caution|battery-empty|battery-critical|critique/, "battery-low"],
            [/débranchez|unplug|charged|batterie pleine|battery-full|charge terminée/, "battery-full"],
            [/en charge|charging|branché|plugged/, "battery-charging"],
            [/battery|batterie/, "battery"],
            [/veille/, "awake"],
            [/filtre de nuit|hyprsunset|night light/, "moon"],
            [/ne pas déranger activé|notifications-disabled/, "dnd"],
            [/ne pas déranger/, "bell"],
            [/(^| )île( |$)/, "bell"],
            [/vpn/, /off|disabled|déconnect|deconnect/.test(k) ? "lock-outline" : "lock"],
            [/yubi|fido|auth|password|mot de passe|security|polkit|clé/, "lock-round"],
            [/webcam|camera-web|caméra/, /off|désactiv|disabled/.test(k) ? "webcam-off" : "webcam"],
            [/screenshot|capture|camera-photo|photo/, "camera"],
            [/micro|mic/, /off|mute|coup/.test(k) ? "mic-off" : "mic"],
            [/update|software|paquet|package|pacman|yay|flatpak|mise à jour/, "download"],
            [/display|monitor|écran|hyprsunset/, "monitor"],
            [/wallpaper|fond d'écran|fond d’écran/, "wallpaper"],
            [/theme|fond|palette|couleur|matugen|pywal/, "palette"],
            [/jellysync|jellyfin/, "jellyfin"],
            [/copies|copie terminée|copie en échec|rsync|harddisk|samba|smb/, "drive"],
            [/server|homelab/, "computer"],
            [/wi-?fi|wireless|réseau|reseau|network|connexion à|reconnecté/, "wifi"],
            [/bluetooth/, "bluetooth"],
            [/profil|performance|économie d'énergie|power-profile|power saver/, "gauge"],
            [/power|énergie|energie/, "bolt"],
            [/usb|removable|backup|sauvegarde|saveusb/, "usb"],
            [/clipboard|presse|copi/, "clipboard"],
            [/note|rappel|alarm|reminder|appointment|calendar/, "note"],
            [/timer|pomodoro|clock|minuteur/, "stopwatch"],
            [/volume|audio|speaker|son/, "speaker"],
            [/download|téléchar/, "download"],
            [/record|enregistr/, "record"],
            [/video|mpv/, "video"],
            [/music|spotify/, "music"],
            [/keyboard|clavier/, "keyboard"],
            [/window|view|grid|workspace/, "app-window"],
            [/trash|corbeille|delete|supprim/, "trash"],
            [/error|fail|échec|erreur|warning|injoignable|alerte/, "alert"]
        ];
        for (var i = 0; i < rules.length; i++)
            if (rules[i][0].test(k)) return rules[i][1];
        return "bell";
    }

    /** Photo de profil de la personne qui écrit (Signal) : l'image jointe à la notification, quand c'en est une vraie ("" sinon :
     *  logo de l'appli). Signal l'envoie en image-data (« image://qsimage/… ») ou en chemin de fichier (« image://icon//… »). */
    function avatarOf(n) {
        if (!n) return "";
        if (!/signal/.test(((n.appName || "") + " " + (n.desktopEntry || "")).toLowerCase())) return "";
        var im = n.image ? String(n.image) : "";
        if (!im.length) return "";
        if (im.indexOf("image://icon//") === 0) return "file://" + im.substring(13);
        if (im.indexOf("image://icon/") === 0) return "";
        return im;
    }

    function iconFor(n) {
        if (!n) return "";
        var avatar = avatarOf(n);
        if (avatar.length) return avatar;
        var brand = brandIcon(n);
        if (brand.length) return brand;
        if (glyphFor(n).length) return "";
        var img = n.image || "";
        var names = [];
        if (img.indexOf("image://icon/") === 0) {
            names.push(img.substring(13));
        } else if (img.length && !/\.svg$/i.test(img)) {
            return img;
        }
        names.push(n.appIcon, n.desktopEntry, (n.appName || n.app || "").toLowerCase());
        for (var i = 0; i < names.length; i++) {
            var nm = names[i];
            if (!nm || !nm.length) continue;
            if (nm.indexOf("/") === 0 || nm.indexOf("file://") === 0) return nm;
            var p = Quickshell.iconPath(nm, true);
            if (p.length) return p;
        }
        return "";
    }

    function dismissEntry(e) {
        if (!e || !e.items) return;
        var d = Object.assign({}, userDismissed);
        var gone = {};
        var live = [];
        for (var i = 0; i < e.items.length; i++) {
            var n = e.items[i];
            if (typeof n.dismiss === "function") {
                d[n.id] = true;
                live.push(n);
            } else {
                gone[n.id] = true;
            }
        }
        root.userDismissed = d;
        for (var j = 0; j < live.length; j++) live[j].dismiss();
        root.history = root.history.filter(function(h) { return !gone[h.id]; });
    }

    /**
     * Focus the app's Hyprland window (workspace switch included) by matching the
     * notification's desktopEntry/appName against the live window classes.
     */
    function raiseWindow(n) {
        if (!n) return;
        var token = String(n.desktopEntry && n.desktopEntry.length ? n.desktopEntry : (n.appName || "")).toLowerCase();
        if (token.length === 0) return;
        Quickshell.execDetached(["sh", "-c",
            "addr=$(hyprctl clients -j | jq -r --arg q \"$1\" 'first(.[] | select(((.class | if . then ascii_downcase else \"\" end) | contains($q)) or ((.initialClass | if . then ascii_downcase else \"\" end) | contains($q))) | .address)'); [ -n \"$addr\" ] && hyprctl dispatch \"hl.dsp.focus({ window = \\\"address:$addr\\\" })\"",
            "sh", token]);
    }

    /**
     * Open the app behind a notification: invoke its default action when present,
     * then jump to the app's window, mirroring stock notification-center behavior.
     */
    function activateNotif(n) {
        if (!n || openTarget(n)) return;
        var acts = n.actions || [];
        for (var i = 0; i < acts.length; i++) {
            if (acts[i].identifier === "default") {
                acts[i].invoke();
                break;
            }
        }
        raiseWindow(n);
    }

    /** Inbox-row entry wrapper: activate the app, then dismiss the entry. */
    function activateEntry(e) {
        if (!e || !e.n) return;
        activateNotif(e.n);
        dismissEntry(e);
    }

    function dismissApp(app) {
        var doomed = tracked.filter(function(n) {
            return ((n.appName && n.appName.length) ? n.appName : "System") === app;
        });
        var d = Object.assign({}, userDismissed);
        for (var i = 0; i < doomed.length; i++) d[doomed[i].id] = true;
        root.userDismissed = d;
        for (var j = 0; j < doomed.length; j++) doomed[j].dismiss();
        root.history = root.history.filter(function(h) { return h.app !== app; });
    }

    /** Efface un groupe : toute l'appli, ou une seule conversation d'une messagerie (voir groups). */
    function dismissGroup(app, conv) {
        if (!conv) { dismissApp(app); return; }
        var doomed = tracked.filter(function(n) {
            return ((n.appName && n.appName.length) ? n.appName : "System") === app && root.convOf(n) === conv;
        });
        var d = Object.assign({}, userDismissed);
        for (var i = 0; i < doomed.length; i++) d[doomed[i].id] = true;
        root.userDismissed = d;
        for (var j = 0; j < doomed.length; j++) doomed[j].dismiss();
        root.history = root.history.filter(function(h) { return !(h.app === app && root.convOf(h) === conv); });
    }

    /** N3 (24/12/2026) : première adresse web d'une notification ("" sinon, ou si son contenu est masqué). */
    function linkOf(n) {
        if (!n || root.hiddenFor(n.appName || n.app || "")) return "";
        var m = ((n.body || "") + " " + (n.summary || "")).match(/https?:\/\/[^\s<>"'`]+/);
        return m ? m[0].replace(/[).,;:!?\]]+$/, "") : "";
    }
    /** Copie le titre et le texte d'une notification (clic droit sur un toast ou une ligne du centre). */
    function copyText(n) {
        if (!n || root.hiddenFor(n.appName || n.app || "")) return;
        var t = [n.summary || "", (n.body || "").replace(/<[^>]*>/g, "")].filter(function(x) { return x.length > 0; }).join("\n");
        if (!t.length) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", t]);
        OsdMsg.text = "Texte copié"; OsdMsg.icon = "clipboard"; OsdMsg.target = ""; OsdMsg.pulse();
    }

    function markAllSeen() {
        var m = {};
        for (var i = 0; i < tracked.length; i++) m[tracked[i].id] = true;
        root.seenIds = m;
    }

    /**
     * True for a short window around a bulk clear: each dismiss() below is a
     * separate round-trip to the notification daemon, so `tracked`/`groups`
     * recompute once per notification as they each close, not once for the
     * whole batch. Any height/opacity Behavior watching those counts was
     * restarting mid-animation on every single one — a visible shake in
     * whatever was showing them (wifiCard's notification preview, the
     * dynamic island when the inbox is open). UI that cares should bind its
     * Behaviors' `enabled` to `!Notifs.clearing` so a burst of removals
     * collapses in one frame instead of animating through every step.
     */
    property bool clearing: false

    Timer {
        id: clearingTimer
        interval: 500
        onTriggered: root.clearing = false
    }

    function clearAll() {
        root.clearing = true;
        clearingTimer.restart();
        var l = tracked.slice();
        var d = Object.assign({}, userDismissed);
        for (var i = 0; i < l.length; i++) d[l[i].id] = true;
        root.userDismissed = d;
        for (var j = 0; j < l.length; j++) l[j].dismiss();
        root.history = [];
        root.popups = [];
    }

    function removePopup(n) {
        root.popups = root.popups.filter(function(p) { return p !== n; });
    }

    /**
     * Drop every pending popup at once. Used when a transient OSD covers a
     * non-critical toast: the toast is retired permanently instead of
     * reappearing when the OSD ends and looking like a second notification.
     * The notification itself stays tracked, so the inbox and unread dot
     * still show it.
     */
    function clearPopups() {
        root.popups = root.popups.filter(function (p) { return root.toastStays(p); });
    }

    /** État de repli choisi à la main pour une appli ; sinon la valeur par
     *  défaut de la liste (dépliée au centre, repliée dans la carte wifi). */
    function isExpanded(app, def) {
        var v = root.expandedApps[app];
        return v === undefined ? (def === undefined ? true : def) : v;
    }

    function toggleExpanded(app, def) {
        var e = Object.assign({}, expandedApps);
        e[app] = !root.isExpanded(app, def);
        root.expandedApps = e;
    }

    /** Règle d'une appli : "" (normal), "high" (prioritaire), "private" (sans aperçu du contenu), "mute" (pas de toast).
     *  Ancien format : `true` = muet. */
    function appRule(app) {
        var v = root.mutedApps[(app && app.length) ? app : "System"];
        return v === true ? "mute" : (typeof v === "string" ? v : "");
    }
    function setAppRule(app, rule) {
        var m = Object.assign({}, root.mutedApps);
        if (rule && rule.length > 0) m[app] = rule;
        else delete m[app];
        root.mutedApps = m;
    }
    function isAppMuted(app) {
        return root.appRule(app) === "mute";
    }
    /** Contenu masqué pour cette appli : réglage global, partage d'écran, ou règle « sans aperçu ». */
    function hiddenFor(app) {
        return root.hideContent || root.appRule(app) === "private";
    }

    function toggleMuteApp(app) {
        root.setAppRule(app, root.isAppMuted(app) ? "" : "mute");
    }

    /**
     * Bind the history-snapshot handler to a notification's `closed` signal once.
     * `keepOnReload` re-runs Component.onCompleted on every QS reload over the
     * still-tracked notifications, so the id set gates re-hooks: without it each
     * reload would stack another handler and a single close would push duplicate
     * history rows. The id is cleared inside the handler so a later notification
     * reusing the id re-hooks cleanly.
     */
    function hookClosed(n) {
        if (root.hookedIds[n.id])
            return;
        var hooked = Object.assign({}, root.hookedIds);
        hooked[n.id] = true;
        root.hookedIds = hooked;
        n.closed.connect(function(reason) {
            var seen = !!root.userDismissed[n.id], bk = root.bursts[root.convKey(n)];
            if (seen) root.burstEnd(n);
            else if (bk && bk.id === n.id) bk.closed = Date.now();
            if (!root.userDismissed[n.id])
                root.history = [{
                    app: (n.appName && n.appName.length) ? n.appName : "System",
                    summary: n.summary,
                    body: n.body,
                    appIcon: n.appIcon,
                    desktopEntry: n.desktopEntry,
                    image: n.image,
                    urgency: n.urgency,
                    ts: root.arrivalMs[n.id] || Date.now(),
                    id: "h" + n.id + "-" + Date.now()
                }].concat(root.history).slice(0, 50);
            else {
                var du = Object.assign({}, root.userDismissed);
                delete du[n.id];
                root.userDismissed = du;
            }
            if (!seen && reason === NotificationCloseReason.CloseRequested && root.isMessenger(n) && root.popups.indexOf(n) >= 0) root.holdPopup(n);
            else root.removePopup(n);
            var b = Object.assign({}, root.arrivalMs);
            delete b[n.id];
            root.arrivalMs = b;
            var h = Object.assign({}, root.hookedIds);
            delete h[n.id];
            root.hookedIds = h;
            if (root.dupInfo[n.id] !== undefined) {
                var dd = Object.assign({}, root.dupInfo);
                delete dd[n.id];
                root.dupInfo = dd;
            }
        });
    }

    function ageLabel(n) {
        void root.tick;
        var t = arrivalMs[n.id] || n.ts;
        if (!t) return "";
        var m = Math.floor((Date.now() - t) / 60000);
        if (m < 1) return "à l'instant";
        if (m < 60) return m + " min";
        if (m < 1440) return Math.floor(m / 60) + " h";
        return Math.floor(m / 1440) + " j";
    }

    Timer {
        interval: 30000
        running: root.count > 0
        repeat: true
        onTriggered: root.tick++
    }

    /** Historique (50 dernières) : survit maintenant aux redémarrages de
     *  Quickshell (fréquents pendant qu'on retouche la config) au lieu de
     *  repartir de zéro à chaque fois. */
    FileView {
        id: historyFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/notif-history.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                var data = JSON.parse(historyFile.text());
                if (Array.isArray(data))
                    root.history = data;
            } catch (e) { /* fichier vide ou corrompu : on repart de [] */ }
            // Notifications encore affichées quand l'île précédente s'est arrêtée (autre processus) : elles passent
            // dans l'historique au lieu de disparaître. Même processus (simple rechargement) : keepOnReload les garde déjà.
            try {
                var snap = JSON.parse(liveFile.text());
                if (snap && snap.pid !== Quickshell.processId && Array.isArray(snap.items) && snap.items.length > 0) {
                    var stamp = Date.now();
                    root.history = snap.items.map(function (it, i) { it.id = "r" + i + "-" + stamp; return it; }).concat(root.history).slice(0, 50);
                    historyFile.setText(JSON.stringify(root.history));
                }
            } catch (e) { /* pas d'instantané : rien à récupérer */ }
            root.historyLoaded = true;
        }
        onLoadFailed: function(error) {
            root.historyLoaded = true;
            if (error === FileViewError.FileNotFound)
                historyFile.setText("[]");
        }
    }
    onHistoryChanged: if (root.historyLoaded) historyFile.setText(JSON.stringify(root.history))

    /** Instantané des notifications encore suivies (écrit à chaque changement), relu au démarrage suivant. */
    FileView {
        id: liveFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/notif-live.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
    }
    Timer {
        id: liveSave
        interval: 400
        onTriggered: liveFile.setText(JSON.stringify({
            pid: Quickshell.processId,
            items: root.tracked.map(function (n) {
                return {
                    app: (n.appName && n.appName.length) ? n.appName : "System",
                    summary: n.summary, body: n.body, appIcon: n.appIcon, desktopEntry: n.desktopEntry,
                    urgency: n.urgency, ts: root.arrivalMs[n.id] || Date.now()
                };
            })
        }))
    }
    onTrackedChanged: if (root.historyLoaded) liveSave.restart()

    /** Liste des apps en sourdine, même traitement que l'historique. */
    FileView {
        id: mutedFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/notif-muted.json"
        blockLoading: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                var data = JSON.parse(mutedFile.text());
                if (data && typeof data === "object")
                    root.mutedApps = data;
            } catch (e) { /* fichier vide ou corrompu : on repart de {} */ }
            root.mutedLoaded = true;
        }
        onLoadFailed: function(error) {
            root.mutedLoaded = true;
            if (error === FileViewError.FileNotFound)
                mutedFile.setText("{}");
        }
    }
    onMutedAppsChanged: if (root.mutedLoaded) mutedFile.setText(JSON.stringify(root.mutedApps))

    /** Notifications « de confirmation » : le toast s'affiche (5 s) mais RIEN n'est gardé — ni centre de notifications, ni pastille
     *  « non lu », ni son. Seulement les applis de cette liste, et jamais une alerte (urgence critique) ni un message d'échec (mot-clé ci-dessous :
     *  « Échec de la capture », « Sauvegarde en retard », « Clé absente »… restent dans le centre). */
    readonly property var ephemeralApps: ["Presse-papiers", "Presse-papier", "Capture", "GitHub", "Sauvegarde Obsidian", "Sauvegarde USB", "Mises à jour",
                                          "Homelab", "Style", "Touchpad", "Wallpaper", "Hyprland", "Audio", "Filtre de nuit", "Spicetify", "Terminal", "Pywal", "Conversion TS"]
    readonly property var failureRe: /(échec|échou|impossible|introuvable|indisponible|erreur|en retard|absente?\b|manque|refus|injoignable|verrouill|aucun|corrompu|déjà en cours|occupé)/i
    /** « ProtonVPN connecté / déconnecté », « Home VPN connecté / déconnecté » : toast de 3 s, rien n'est gardé dans le centre. */
    function isVpnState(n) {
        if (!n || n.urgency === NotificationUrgency.Critical) return false;
        if (!/^(proton ?vpn|vpn)$/i.test(n.appName || "")) return false;
        return /(connecté|déconnecté|connected|disconnected)\s*$|^(connected|disconnected)\b/i.test(n.summary || "");
    }
    /** Durée d'affichage d'un toast, en secondes (3 pour le VPN, sinon le réglage général, 2 s au minimum).
     *  Alertes critiques comprises (avant le 04/12/2026 : elles restaient affichées) ; elles restent dans le centre avec la pastille non lue. */
    function toastSec(n) { return isVpnState(n) ? 3 : Math.max(2, Flags.notifSec); }
    /** Confirmations et infos sans suite, en toast seul (jamais dans le centre) : [nom de l'appli, texte du résumé ou du corps].
     *  Contrairement à ephemeralApps, le mot-clé d'échec ne les retient pas (« Fond d'écran verrouillé » n'est pas une erreur). */
    readonly property var ephemeralRules: [
        [/^Mode cours$/,        /Fond d'écran verrouillé|Touche ta YubiKey/i],
        [/^YubiKey$/,           /Coffre prêt|Touche ta YubiKey/i],
        [/^Météo$/,             /./],
        [/^Batterie$/,          /Débranchez le chargeur/i],
        [/^qBittorrent$/,       /Téléchargement complété/i],
        [/^Téléchargements$/,   /Téléchargement terminé/i],
        [/^Wi-?Fi$/,            /rétabli/i],
        [/^Gotify$/,            /sauvegarde OK|mise à jour rétablie|Téléchargement démarré/i],
        [/^Jellysync$/,         /envoi terminé/i],
        [/^Samba$/,             /Mot de passe mémorisé/i],
        [/^Telegram Desktop$/,  /new message/i]
    ]
    /** « Touche ta YubiKey » (coffre, clé USB, sortie du mode cours) : le toast attend le geste. Il ne part que quand
     *  l'émetteur referme la notification (ou au clic), jamais au bout du délai. */
    function toastStays(n) {
        return !!n && /^(YubiKey|Mode cours)$/.test(n.appName || "") && /Touche ta YubiKey/i.test((n.summary || "") + " " + (n.body || ""));
    }
    function isEphemeral(n) {
        if (n.urgency === NotificationUrgency.Critical) return false;
        if (isVpnState(n)) return true;
        var txt = (n.summary || "") + " " + (n.body || "");
        for (var i = 0; i < ephemeralRules.length; i++)
            if (ephemeralRules[i][0].test(n.appName || "") && ephemeralRules[i][1].test(txt)) return true;
        if (ephemeralApps.indexOf(n.appName) < 0) return false;
        return !failureRe.test((n.summary || "") + " " + (n.body || ""));
    }

    /** Notifs « Presse-papiers » en attente de retrait du suivi (elles n'entrent pas dans le centre de notifications). */
    property var clipPending: []
    Timer {
        id: clipTimer
        interval: Math.max(2, Flags.notifSec) * 1000 + 1000
        onTriggered: {
            var l = root.clipPending;
            root.clipPending = [];
            for (var i = 0; i < l.length; i++) { try { l[i].dismiss(); } catch (e) {} }
        }
    }

    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        actionsSupported: true
        imageSupported: true
        inlineReplySupported: true
        extraHints: ["value"]

        Component.onCompleted: {
            var l = trackedNotifications.values;
            var a = Object.assign({}, root.arrivalMs);
            for (var i = 0; i < l.length; i++) {
                if (!a[l[i].id]) a[l[i].id] = Date.now();
                root.hookClosed(l[i]);
            }
            root.arrivalMs = a;
        }

        onNotification: function(n) {
            // Notification déjà reçue avant un rechargement de l'île (keepOnReload la
            // ré-annonce) : on la garde suivie mais on ne la ré-affiche pas en toast.
            if (n.lastGeneration) {
                n.tracked = true;
                root.hookClosed(n);
                return;
            }
            // Copie inutile relayée par le téléphone : non suivie, donc abandonnée tout de suite.
            var a = Object.assign({}, root.arrivalMs);
            a[n.id] = Date.now();
            root.arrivalMs = a;
            // Message d'une appli dont la fenêtre est déjà au premier plan : lu d'office après 1,2 s (sinon il restait dans le centre,
            // la lecture automatique ne se déclenchait qu'au moment où la fenêtre prend le focus).
            readTimer.restart();
            n.tracked = true;
            root.hookClosed(n);
            // Confirmations de copie (ClipSmart.snack) : toast comme une notif, mais ni historique, ni pastille « non lu », ni son.
            var clipMsg = root.isEphemeral(n) || n.appName === "Presse-papiers";
            if (clipMsg) {
                var sn = Object.assign({}, root.seenIds); sn[n.id] = true; root.seenIds = sn;
                var ud = Object.assign({}, root.userDismissed); ud[n.id] = true; root.userDismissed = ud;
                if (!root.toastStays(n)) {
                    root.clipPending = root.clipPending.concat([n]);
                    clipTimer.restart();
                }
            }
            var critical = n.urgency === NotificationUrgency.Critical;
            var muted = root.isAppMuted((n.appName && n.appName.length) ? n.appName : "System") || (root.isConvMuted(root.convKey(n)) && !root.isCall(n));
            var coursHid = root.coursHide(n.appName, n.summary, n.body);
            if (!clipMsg) {
                if (Flags.notifDedup) root.mergeIncident(n);
            }
            // Priorité basse (mise à jour, téléchargement lancé) : reste dans le centre, mais ni toast ni son.
            var lowPrio = !clipMsg && root.priorityOf(n) === 0;
            var held = root.bootHold && n.appName !== "YubiKey";   // silence jusqu'à la fin de l'étape YubiKey au démarrage
            if (((!Flags.dnd && !muted) || (critical && Flags.notifCritical)) && !lowPrio && !coursHid && !held) {
                var ring = root.burstAdd(n);
                // Une appli qui remplace une notif existante (meme id : barre
                // de progression, appel entrant qui se met a jour...) ne doit
                // pas empiler un second toast a cote de l'ancien. Meme regle pour
                // la conversation : son dernier message remplace le precedent.
                var ck = root.convKey(n);
                var kept = root.popups.filter(function(p) { return p.id !== n.id && !(ck && root.convKey(p) === ck); });
                root.popups = kept.concat([n]).slice(-3);
                // Changement de mode (« Mode cours ») : le toast s'affiche, mais sans bruit.
                if ((!clipMsg || root.isMessenger(n)) && n.appName !== "Mode cours" && root.progressOf(n) < 0 && ring) Sounds.notify(root.isMessenger(n));   // pas de son à chaque palier d'une barre de progression
            }
        }
    }
}
