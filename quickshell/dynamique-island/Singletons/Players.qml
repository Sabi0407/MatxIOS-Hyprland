pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Hyprland
import Quickshell.Io

/**
 * The one now-playing source the pill views read: the media surface, the source
 * switcher and the OSD. Selection is by player object so the
 * pick survives metadata churn and falls away when that player's process dies.
 * `active` is the player you last picked by hand, else the one auto-tracked by
 * playback, which holds against a background tab that autoplays.
 */
Singleton {
    id: root

    function isProxy(p) {
        return (p && p.dbusName ? p.dbusName : "").toLowerCase().indexOf("playerctld") >= 0;
    }

    function isIdle(p) {
        if (!p || isProxy(p))
            return true;
        return !p.isPlaying && (!p.trackTitle || p.trackTitle.length === 0);
    }

    function otherPlaying(self) {
        var l = root.list;
        for (var i = 0; i < l.length; i++)
            if (l[i] !== self && l[i].isPlaying)
                return true;
        return false;
    }

    readonly property var list: {
        var all = Mpris.players.values;
        var out = [];
        for (var i = 0; i < all.length; i++)
            if (all[i] && !isProxy(all[i]))
                out.push(all[i]);
        return out;
    }

    readonly property var pickable: {
        var l = root.list;
        var out = [];
        for (var i = 0; i < l.length; i++)
            if (!isIdle(l[i]))
                out.push(l[i]);
        return out;
    }

    property var manualActive: null
    property var preferred: null

    property bool ready: false
    Component.onCompleted: {
        ready = true;
        resolveTwitch();
        resolveNetflix();
        mpvThumbProbe.running = true;
    }

    onListChanged: {
        if (manualActive && list.indexOf(manualActive) < 0)
            manualActive = null;
        if (preferred && list.indexOf(preferred) < 0)
            preferred = null;
    }

    /**
     * A playing player always wins, with the recently-played one preferred while
     * it plays. Only when nothing is playing do we hold the paused preferred, so
     * pausing your music doesn't hand the surface to a paused background tab, yet
     * actually starting another player switches to it.
     */
    readonly property var autoPick: {
        var l = root.list;
        if (l.length === 0)
            return null;
        if (preferred && l.indexOf(preferred) >= 0 && preferred.isPlaying)
            return preferred;
        for (var i = 0; i < l.length; i++)
            if (l[i].isPlaying && !isIdle(l[i]))
                return l[i];
        if (preferred && l.indexOf(preferred) >= 0 && !isIdle(preferred))
            return preferred;
        for (var j = 0; j < l.length; j++)
            if (!isIdle(l[j]) && l[j].trackTitle)
                return l[j];
        // Tout le monde est idle (ex: un onglet Brave qui a fini sans se
        // desenregistrer) : ne rien renvoyer plutot que l[0] au hasard, sinon
        // has/hasMedia restent vrais et la bulle/l'art media du strip ne
        // disparaissent jamais vraiment.
        return isIdle(l[0]) ? null : l[0];
    }

    readonly property var active: (manualActive && list.indexOf(manualActive) >= 0 && !isIdle(manualActive)) ? manualActive : autoPick

    function select(p) {
        root.manualActive = (p && list.indexOf(p) >= 0) ? p : null;
    }

    function norm(s) { return String(s || "").toLowerCase().replace(/[^a-z0-9]/g, ""); }

    /** Flux PipeWire d'un lecteur MPRIS : le nom de son entrée de bureau, son identité ou son nom D-Bus est comparé à ceux du flux
     *  (application.name, binaire, id). Un navigateur donne un flux par onglet ; tous sont rendus. */
    function streamsOf(p) {
        var out = [];
        if (!p) return out;
        var db = (p.dbusName || "").replace(/^org\.mpris\.MediaPlayer2\./, "").replace(/\.instance\d+$/, "");
        var cands = [norm(p.desktopEntry), norm(p.identity), norm(db)].filter(function (c) { return c.length >= 4; });
        var st = AudioApps.streams;
        for (var i = 0; i < st.length; i++) {
            var pr = st[i].properties || {};
            var keys = [pr["application.name"], pr["application.process.binary"], pr["application.id"], pr["pipewire.access.portal.app_id"]];
            var hit = false;
            for (var k = 0; k < keys.length && !hit; k++) {
                var kk = norm(keys[k]);
                if (kk.length < 4) continue;
                for (var c = 0; c < cands.length; c++)
                    if (kk === cands[c] || kk.indexOf(cands[c]) >= 0 || cands[c].indexOf(kk) >= 0) { hit = true; break; }
            }
            if (hit) out.push(st[i]);
        }
        return out;
    }

    /** Vrai si le volume du lecteur est à 0, ou s'il a au moins un flux audio et que tous sont muets ou à 0. */
    function isMuted(p) {
        if (p && p.volumeSupported && p.volume <= 0.001) return true;
        var s = streamsOf(p);
        if (s.length === 0) return false;
        for (var i = 0; i < s.length; i++)
            if (!(s[i].audio && (s[i].audio.muted || s[i].audio.volume <= 0.001))) return false;
        return true;
    }

    /** Bascule vers un autre média : l'ancien est mis en pause, sauf s'il est muet (il continue alors de tourner, sans le son). */
    function switchTo(p) {
        var prev = root.active;
        if (!p || list.indexOf(p) < 0 || p === prev) return;
        root.select(p);
        root.preferred = p;
        if (prev && prev.isPlaying && prev.canPause && !root.isMuted(prev))
            prev.pause();
    }

    Instantiator {
        model: Mpris.players
        delegate: QtObject {
            required property var modelData
            readonly property bool real: modelData && !Players.isProxy(modelData)
            readonly property bool playing: real ? modelData.isPlaying : false
            readonly property string title: real && modelData.trackTitle ? modelData.trackTitle : ""

            onPlayingChanged: {
                if (!Players.ready)
                    return;
                if (playing) {
                    if (!Players.isIdle(modelData) && !Players.otherPlaying(modelData))
                        Players.preferred = modelData;
                    Players.announce(modelData);
                } else if (modelData === Players.active) {
                    Players.announce(modelData);
                }
            }
            /**
             * Browser DRM players (Netflix in Brave) often land their title while
             * isPlaying still reads false and never cleanly toggle it, so the
             * active player announces on any real title, not only mid-playback.
             */
            onTitleChanged: {
                if (Players.ready && title.length > 0 && (playing || modelData === Players.active))
                    Players.announce(modelData);
            }
        }
    }

    readonly property bool has: active !== null
    readonly property bool playing: has && active.isPlaying
    /** Falls back to the service label so a titleless DRM stream still reads as its site. */
    readonly property string rawTitle: has ? refineTitle(active, active.trackTitle || labelOf(active)) : ""
    /** Vidéo locale (mpv) : nom de série / film propre + « Saison 5 ·
     *  Épisode 11 », sans la qualité ni l'équipe de release. */
    readonly property var video: has && isMpv(active) ? parseVideoName(rawTitle) : null
    readonly property string title: video ? video.name : rawTitle
    /** Nom du fichier lu tel que Thunar l'affiche (décodé, SANS l'extension) ; vide pour un flux ou une page web.
     *  Fichier renommé pendant la lecture : MPRIS garde l'ancienne adresse, mais mpv garde le fichier ouvert et
     *  /proc/<pid>/fd suit le renommage (voir fileProbe) : c'est ce nom-là qu'on affiche alors. */
    readonly property string fileName: {
        if (!has) return "";
        var u = urlOf(active);
        if (u.indexOf("file://") !== 0) return "";
        var name;
        if (livePath.length > 0 && livePathFor === u) {
            name = livePath.split("/").pop();
        } else {
            var seg = u.split("/").pop();
            try { name = decodeURIComponent(seg); } catch (e) { name = seg; }
        }
        // Sans l'extension (mkv, mp4…) : seules les extensions média connues, pour ne pas couper « Film.2020 ».
        return name.replace(/\.(mkv|mp4|avi|webm|mov|m4v|ts|m2ts|flv|wmv|mpg|mpeg|mp3|flac|ogg|opus|m4a|wav|aac|wma)$/i, "");
    }
    property string livePath: ""
    property string livePathFor: ""
    property string probeFor: ""
    /** Chemin décodé du fichier d'après l'adresse MPRIS (pour savoir s'il existe encore). */
    function pathOfUrl(u) {
        try { return decodeURIComponent(u.replace(/^file:\/\//, "")); } catch (e) { return u.replace(/^file:\/\//, ""); }
    }
    Timer {
        interval: 3000
        repeat: true
        triggeredOnStart: true
        running: root.has && root.isMpv(root.active) && root.urlOf(root.active).indexOf("file://") === 0
        onTriggered: {
            if (fileProbe.running) return;
            var u = root.urlOf(root.active);
            var path = root.pathOfUrl(u);
            root.probeFor = u;
            fileProbe.command = ["sh", "-c",
                // Fichier d'origine encore là : rien à corriger. Sinon, le fichier vidéo/audio de ce dossier que mpv a ouvert.
                "[ -e \"$2\" ] && exit 0; "
                + "for p in $(pgrep -x mpv); do for f in /proc/$p/fd/*; do t=$(readlink \"$f\" 2>/dev/null); t=${t% (deleted)}; "
                + "case \"$t\" in \"$1\"/*) case \"$t\" in *.mkv|*.mp4|*.avi|*.webm|*.mov|*.m4v|*.ts|*.m2ts|*.flv|*.wmv|*.mpg|*.mpeg|*.mp3|*.flac|*.ogg|*.opus|*.m4a|*.wav) "
                + "printf '%s\\n' \"$t\"; exit 0;; esac;; esac; done; done",
                "_", path.substring(0, path.lastIndexOf("/")), path];
            fileProbe.running = true;
        }
    }
    Process {
        id: fileProbe
        stdout: StdioCollector {
            onStreamFinished: {
                var p = this.text.trim();
                root.livePath = p;
                root.livePathFor = p.length > 0 ? root.probeFor : "";
            }
        }
    }
    /** Ce qu'affichent la capsule et la carte média : le nom du fichier pour une vidéo locale, sinon le titre. */
    readonly property string shownTitle: fileName.length > 0 ? fileName : title
    readonly property string artist: video
        ? video.sub
        : (has ? Theme.joinArtists(active.trackArtists, active.trackArtist) : "")
    readonly property string album: has ? (active.trackAlbum || "") : ""
    readonly property string trackUrl: urlOf(active)
    readonly property string artUrl: artUrlFor(active)
    /** Sans durée annoncée (radio, direct), `length` renvoie la position : à ne pas prendre pour une durée. */
    readonly property real lengthSec: has && active.lengthSupported && active.length > 0 ? active.length : 0
    /** A bogus near-INT64 length is how live streams report "no end". Un direct YouTube dans un navigateur
     *  annonce souvent une durée finie qui suit le direct (fenêtre de retour en arrière) : on le reconnaît
     *  (1) à une durée qui GRANDIT pendant la lecture, (2) à un titre « LIVE » / « EN DIRECT » / 🔴 avec la
     *  lecture au bord du direct. */
    readonly property bool live: has && (lengthSec <= 0 || lengthSec > 86400 || liveGrowing || liveTitle)
    property bool liveGrowing: false
    readonly property bool liveTitle: has && serviceOf(active) === "youtube"
        && /\u{1F534}|\blive\b|en direct/iu.test(rawTitle) && lengthSec > 0 && (lengthSec - livePos) < 25
    property real _lenPrev: 0
    property int _growHits: 0
    property string _growKey: ""
    Timer {
        interval: 2000
        repeat: true
        running: root.has && root.playing
        onTriggered: {
            var l = root.lengthSec;
            if (root.trackKey !== root._growKey) {
                root._growKey = root.trackKey; root._lenPrev = l; root._growHits = 0; root.liveGrowing = false;
                return;
            }
            // +1 s à +30 s en 2 s : la durée suit le direct (un saut plus grand est un changement de média)
            if (l > root._lenPrev + 1 && l - root._lenPrev < 30) root._growHits++;
            else if (l < root._lenPrev - 1) { root._growHits = 0; root.liveGrowing = false; }
            root._lenPrev = l;
            if (root._growHits >= 2) root.liveGrowing = true;
        }
    }
    readonly property string source: serviceOf(active)
    /** Logo de la bulle média : "spotify" | "jellyfin" | "mpv" | "youtube",
     *  "" = note de musique par défaut (voir brandOf). */
    readonly property string brand: brandOf(active)
    readonly property string serviceLabel: source.length > 0
        ? source.charAt(0).toUpperCase() + source.slice(1) : ""

    /** Browsers reuse one art path per video, so fold player and title in to catch a new song. */
    function keyFor(p) {
        return p ? ((p.dbusName || "") + "|" + (p.trackTitle || "") + "|" + artUrlFor(p)) : "";
    }
    readonly property string trackKey: has ? keyFor(active) : ""

    /**
     * Position partagée, à un seul endroit plutôt que dupliquée dans chaque
     * widget média (carte wifi + bulle média) : MPRIS ne pousse pas position
     * en continu pendant la lecture (seulement sur seek/changement de piste),
     * donc un relevé actif toutes les secondes est nécessaire pour une barre
     * qui avance vraiment, pas seulement par à-coups. onPositionChanged
     * couvre les sauts nets (seek, nouvelle piste) pour un retour instantané.
     */
    property real livePos: has ? active.position : 0
    Timer {
        interval: 1000
        repeat: true
        running: root.has && root.playing
        triggeredOnStart: true
        onTriggered: root.livePos = root.active ? root.active.position : 0
    }
    Connections {
        target: root.active
        function onPositionChanged() { root.livePos = root.active.position; }
    }
    /**
     * Sans ca, l'anneau de progression (bulle média) pouvait s'afficher
     * plein un instant à l'ouverture d'une nouvelle vidéo : le navigateur ne
     * pousse pas toujours un positionChanged net au changement de piste, donc
     * livePos gardait la position (proche de la fin) de la vidéo précédente
     * pendant que lengthSec avait déjà basculé sur la durée de la nouvelle —
     * un ancien "58:30 restant" divisé par une nouvelle durée de 3 minutes,
     * anneau plein jusqu'à ce que le tick d'une seconde ou un vrai
     * positionChanged corrige. trackKey (déjà pensé pour repérer un
     * changement de piste) force une relecture immédiate plutôt que
     * d'attendre.
     */
    onTrackKeyChanged: root.livePos = root.active ? root.active.position : 0


    function seekTo(fraction) {
        if (!has || lengthSec <= 0 || !active.canSeek)
            return;
        var np = Math.max(0, Math.min(1, fraction)) * lengthSec;
        active.position = np;
        livePos = np;
    }

    /**
     * Fired when a player starts, pauses or changes track in a way worth a flash.
     * The OSD listens and announces that player, even one that is not the active
     * surface source, so starting a video over your music still tells you.
     */
    signal announce(var player)

    function urlOf(p) {
        return (p && p.metadata) ? (p.metadata["xesam:url"] || "") : "";
    }

    /**
     * « South Park S05E11 MULTi 1080p BluRay x264-GLaDOS.mkv »
     *   → { name: "South Park", sub: "Saison 5 · Épisode 11" }
     * « The.Matrix.1999.1080p.BluRay.x264-GRP » → { name: "The Matrix (1999)", sub: "" }
     * « Lesbian Step-Daughters 8 - Scene 2 - … » → { name: "Lesbian Step-Daughters 8", sub: "Scène 2" }
     * Même logique que ~/.config/mpv/scripts/titre-propre.lua.
     */
    readonly property var videoTags: ({ multi: 1, vff: 1, vfq: 1, vf: 1, vfi: 1, vo: 1, vostfr: 1, truefrench: 1, french: 1, subfrench: 1,
        "2160p": 1, "1080p": 1, "1080i": 1, "720p": 1, "576p": 1, "480p": 1, "4k": 1, uhd: 1, hdr: 1, hdr10: 1, dv: 1, sdr: 1,
        bluray: 1, "blu-ray": 1, bdrip: 1, brrip: 1, remux: 1, web: 1, "web-dl": 1, webdl: 1, webrip: 1, hdtv: 1, dvdrip: 1, dvd: 1, hdlight: 1,
        x264: 1, x265: 1, h264: 1, h265: 1, "h.264": 1, "h.265": 1, hevc: 1, avc: 1, av1: 1, xvid: 1, divx: 1, "10bit": 1, "8bit": 1,
        aac: 1, ac3: 1, eac3: 1, dts: 1, truehd: 1, atmos: 1, ddp: 1, "ddp5.1": 1, "dd5.1": 1, "5.1": 1, "7.1": 1, "2.0": 1, mp3: 1, opus: 1,
        proper: 1, repack: 1, internal: 1, complete: 1, integrale: 1 })
    function parseVideoName(raw) {
        var s = String(raw || "").replace(/\.(mkv|mp4|avi|m4v|webm|mov|ts|wmv|mpe?g)$/i, "");
        s = s.replace(/^www\.\S+\s*-\s*/i, "").replace(/\[[^\]]*\]|\{[^}]*\}/g, " ");
        if (s.indexOf(" ") < 0) s = s.replace(/[._]/g, " ");
        s = s.replace(/_/g, " ");
        // « x264-GROUPE » collé : garder le tag, il coupe la suite
        s = s.replace(/(\S+)-(\w+)$/, function (m, a) { return root.videoTags[a.toLowerCase()] ? a : m; });
        var words = s.split(/\s+/), out = [];
        for (var i = 0; i < words.length; i++) {
            if (root.videoTags[words[i].toLowerCase().replace(/[()]/g, "")]) break;
            out.push(words[i]);
        }
        s = out.join(" ");
        var sub = "", m = s.match(/^(.*?)[\s.-]*\b[Ss](\d{1,2})[\s.]*[Ee](\d{1,3})\b(.*)$/);
        if (m) {
            sub = "Saison " + parseInt(m[2]) + " · Épisode " + parseInt(m[3]);
            var rest = m[4].replace(/^[\s.-]+/, "").trim();
            if (rest.length) sub += " · " + rest;
            s = m[1];
        } else if ((m = s.match(/^(.*?)\s*-?\s*\b[Ss]cene\s*(\d+)(.*)$/))) {
            sub = "Scène " + m[2];
            var r2 = m[3].replace(/^[\s.-]+/, "").trim();
            if (r2.length) sub += " · " + r2;
            s = m[1];
        } else {
            s = s.replace(/\s\(?([12][90]\d\d)\)?$/, " ($1)");
        }
        s = s.replace(/\s+-\s+/g, " · ").replace(/\s+/g, " ").replace(/^[\s·.-]+|[\s·.-]+$/g, "");
        return { name: s.length ? s : String(raw || ""), sub: sub };
    }

    function isMpv(p) {
        if (!p)
            return false;
        var id = (p.desktopEntry || p.identity || "").toLowerCase();
        return id === "mpv";
    }

    /**
     * mpv-mpris ne remonte jamais de pochette (confirmé via un dump du dbus
     * Metadata : ni mpris:artUrl ni équivalent), donc un fichier local joué
     * dans mpv n'avait que l'icône générique de l'appli en repli. Un script
     * mpv (scripts/live-thumbnail.lua) écrit UNE capture par fichier, 5 s
     * après le début (ou 1 s après la reprise s'il était en pause), dans ce
     * chemin fixe. mpvThumbGen ne change qu'une fois par fichier, juste après
     * cette capture, pour recharger l'Image (une URL de fichier identique ne
     * se recharge pas toute seule) : le fond de la pilule reste fixe ensuite.
     */
    readonly property string mpvThumbPath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/mpv-live-thumb.jpg"
    property int mpvThumbGen: 0
    /** Fichier mpv en cours ("" si le lecteur actif n'est pas mpv). */
    readonly property string mpvUrl: root.has && root.isMpv(root.active) ? root.urlOf(root.active) : ""
    /** Capture du fichier en cours pas encore rechargée (vidéo en pause à 5 s). */
    property bool mpvShotPending: false
    /** Si une capture existe déjà (île relancée pendant une lecture), on l'affiche tout de suite. */
    Process {
        id: mpvThumbProbe
        command: ["test", "-f", root.mpvThumbPath]
        onExited: (code) => { if (code === 0 && root.mpvThumbGen === 0) root.mpvThumbGen = 1; }
    }
    onMpvUrlChanged: {
        if (root.mpvUrl.length > 0 && root.mpvThumbGen === 0) mpvThumbProbe.running = true;
        root.mpvShotPending = root.mpvUrl.length > 0;
        mpvShotTimer.interval = 6000;
        mpvShotTimer.restart();
    }
    onPlayingChanged: if (root.playing && root.mpvShotPending) {
        mpvShotTimer.interval = 2000;
        mpvShotTimer.restart();
    }
    Timer {
        id: mpvShotTimer
        onTriggered: if (root.mpvShotPending && root.playing) {
            root.mpvShotPending = false;
            root.mpvThumbGen++;
        }
    }

    function serviceOf(p) {
        if (!p)
            return "";
        var site = siteName(urlOf(p));
        if (site.length === 0)
            site = siteFromTitle(p.trackTitle ? p.trackTitle : "");
        if (site.length > 0)
            return site;
        var n = p.identity ? p.identity : (p.desktopEntry ? p.desktopEntry : "");
        return n.toLowerCase();
    }

    /** Marque reconnue d'un lecteur : appli (identité / entrée de bureau),
     *  sinon site (url, titre « … - YouTube ») ; Jellyfin aussi reconnu dans
     *  le navigateur par l'adresse du serveur (:8096) dans l'url ou la pochette. */
    function brandOf(p) {
        if (!p)
            return "";
        var id = ((p.desktopEntry || "") + " " + (p.identity || "")).toLowerCase();
        var u = urlOf(p).toLowerCase(), art = String(p.trackArtUrl || "").toLowerCase();
        if (id.indexOf("spotify") >= 0 || serviceOf(p) === "spotify")
            return "spotify";
        if (id.indexOf("jellyfin") >= 0 || /:8096|jellyfin/.test(u) || /:8096|jellyfin/.test(art))
            return "jellyfin";
        if (id.indexOf("vlc") >= 0)
            return "vlc";
        if (id.indexOf("telegram") >= 0)
            return "telegram";
        if (isMpv(p))
            return "mpv";
        if (serviceOf(p) === "youtube")
            return "youtube";
        return "";
    }

    function labelOf(p) {
        var s = serviceOf(p);
        if (s.length > 0)
            return s.charAt(0).toUpperCase() + s.slice(1);
        return p && p.identity ? p.identity : "";
    }


    /**
     * The player's own themed app icon, matched off its desktop entry so any
     * source carries its real logo. Matching is the same window-to-entry pass the
     * tray uses, with a direct icon-theme lookup as the fallback. The result is
     * always a valid provider URL the icon image resolves at load time, so a
     * theme without the exact name still yields the generic app icon.
     */
    function appIconFor(p) {
        if (!p)
            return "";
        // Cache : la recherche parcourt toutes les entrées de bureau ; elle n'est refaite que si la liste des applis change.
        var key = (p.desktopEntry || "") + "|" + (p.identity || "");
        var c = root._iconCache;
        if (key in c)
            return c[key];
        var r = root._appIconUncached(p);
        if (DesktopEntries.applications.values.length > 0)
            c[key] = r;
        return r;
    }

    property var _iconCache: ({})
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { root._iconCache = ({}); }
    }

    function _appIconUncached(p) {
        var id = (p.desktopEntry && p.desktopEntry.length > 0) ? p.desktopEntry : (p.identity || "");
        if (id.length === 0)
            return "";
        var apps = DesktopEntries.applications.values;
        for (var i = 0; i < apps.length; i++) {
            var e = apps[i];
            if (e && e.id && e.id.toLowerCase() === id.toLowerCase() && e.icon)
                return root.iconSourceFor(e.icon);
        }
        /**
         * Browsers expose no desktop entry, only an identity like "Mozilla zen";
         * match the entry whose id or name carries one of its words so the real
         * logo wins over the generic fallback.
         */
        if (p.identity && p.identity.length > 0) {
            var identityWords = p.identity.toLowerCase().split(/[^a-z0-9]+/);
            for (var w = 0; w < identityWords.length; w++) {
                var word = identityWords[w];
                if (word.length < 3)
                    continue;
                for (var j = 0; j < apps.length; j++) {
                    var je = apps[j];
                    if (!je || !je.icon || !je.id)
                        continue;
                    var entryWords = je.id.toLowerCase().replace(/\.desktop$/, "").split(/[^a-z0-9]+/);
                    var nameWords = String(je.name || "").toLowerCase().split(/[^a-z0-9]+/);
                    var hit = false;
                    for (var k = 0; k < entryWords.length; k++)
                        if (entryWords[k] === word) { hit = true; break; }
                    if (!hit)
                        for (var m = 0; m < nameWords.length; m++)
                            if (nameWords[m] === word) { hit = true; break; }
                    if (hit)
                        return root.iconSourceFor(je.icon);
                }
            }
        }
        /**
         * Registry still filling (it populates asynchronously): a raw identity
         * or entry name here would resolve to nothing useful yet and warn, so
         * stay empty and let the bindings re-evaluate once entries arrive.
         */
        if (apps.length === 0)
            return "";
        return root.iconSourceFor(id.toLowerCase());
    }

    /**
     * A provider URL the icon image resolves at load time. Only names the icon
     * theme and its inherited parents actually carry load cleanly; anything else
     * makes the provider warn and render a blank, so stay empty and let the
     * glyph fallback take over.
     */
    function iconSourceFor(name) {
        if (!name || name.length === 0)
            return "";
        if (Quickshell.hasThemeIcon(name))
            return Quickshell.iconPath(name, "application-x-executable");
        return "";
    }

    function artUrlFor(p) {
        if (!p)
            return "";
        if (p.trackArtUrl)
            return p.trackArtUrl;
        var u = urlOf(p);
        if (p === active && twitchAvatar.length > 0 && isTwitch(u))
            return twitchAvatar;
        var nid = netflixIdOf(u);
        if (nid.length > 0 && nid === netflixId && netflixArt.length > 0)
            return netflixArt;
        var d = derivedThumb(u);
        if (d.length > 0)
            return d;
        // mpvThumbGen > 0 : la capture n'existe qu'après la première prise de vue (sinon « Cannot open » en boucle).
        if (isMpv(p) && u.indexOf("file://") === 0 && mpvThumbGen > 0)
            return "file://" + mpvThumbPath + "#" + mpvThumbGen;
        return "";
    }

    function siteName(url) {
        var m = url.match(/^https?:\/\/(?:www\.)?([^\/]+)/);
        if (!m)
            return "";
        var host = m[1].toLowerCase();
        if (host === "youtu.be")
            return "youtube";
        var parts = host.split(".");
        return parts.length >= 2 ? parts[parts.length - 2] : parts[0];
    }

    /** Browsers with no page url tag the site onto the title ("... | Spotify"); trust only known sites. */
    function siteFromTitle(t) {
        var m = t.match(/[|\-–—]\s*([A-Za-z][A-Za-z0-9]+)\s*$/);
        if (!m)
            return "";
        var s = m[1].toLowerCase();
        var known = { youtube: 1, spotify: 1, twitch: 1, soundcloud: 1, bandcamp: 1 };
        return known[s] ? s : "";
    }

    function youtubeId(url) {
        var m = url.match(/^https?:\/\/(?:www\.|m\.|music\.)?youtube\.com\/watch\?(?:.*&)?v=([\w-]{11})/)
            || url.match(/^https?:\/\/youtu\.be\/([\w-]{11})/);
        return m ? m[1] : "";
    }

    function twitchChannelOf(url) {
        var m = url.match(/^https?:\/\/(?:www\.)?twitch\.tv\/([^\/?#]+)/);
        if (!m)
            return "";
        var ch = m[1].toLowerCase();
        var reserved = { videos: 1, directory: 1, u: 1, p: 1, settings: 1, subscriptions: 1, following: 1, downloads: 1 };
        return reserved[ch] ? "" : ch;
    }

    function isTwitch(url) {
        return twitchChannelOf(url).length > 0;
    }

    function derivedThumb(url) {
        var yid = youtubeId(url);
        if (yid)
            return "https://img.youtube.com/vi/" + yid + "/mqdefault.jpg";
        var ch = twitchChannelOf(url);
        if (ch)
            return "https://static-cdn.jtvnw.net/previews-ttv/live_user_" + ch + "-320x180.jpg";
        return "";
    }

    /**
     * Netflix MPRIS is a stub: xesam:title is the literal page title "Netflix"
     * and there is no art. The public title page still ships og:title/og:image
     * for any video id, so resolve the real show name and its cover async and
     * swap them in wherever the raw metadata would just say "Netflix".
     */
    property string netflixName: ""
    property string netflixArt: ""
    property string netflixId: ""

    function netflixIdOf(url) {
        var m = url.match(/^https?:\/\/(?:www\.)?netflix\.com\/(?:watch|title)\/(\d+)/);
        return m ? m[1] : "";
    }

    function resolveNetflix() {
        var id = netflixIdOf(trackUrl);
        if (id === netflixId)
            return;
        netflixId = id;
        netflixName = "";
        netflixArt = "";
        if (id.length === 0)
            return;
        var xhr = new XMLHttpRequest();
        xhr.timeout = 8000;
        xhr.onreadystatechange = function() {
            if (xhr.readyState !== XMLHttpRequest.DONE || xhr.status !== 200 || root.netflixId !== id)
                return;
            var t = xhr.responseText.match(/property="og:title"\s+content="([^"]+)"|og:title"\s+content="([^"]+)"/);
            var i = xhr.responseText.match(/property="og:image"\s+content="([^"]+)"|og:image"\s+content="([^"]+)"/);
            var name = t ? (t[1] || t[2] || "") : "";
            name = name.replace(/^Watch\s+/i, "").replace(/\s*\|\s*Netflix\s*$/i, "");
            if (name.length > 0)
                root.netflixName = name;
            var img = i ? (i[1] || i[2] || "") : "";
            if (img.indexOf("https:") === 0)
                root.netflixArt = img;
        };
        xhr.open("GET", "https://www.netflix.com/title/" + id);
        xhr.send();
    }

    /** Un titre sans espace qui ressemble a un nom de domaine ("www.x.to",
     *  "y.world"...) plutot qu'a un vrai titre : frequent sur les rips dont la
     *  metadonnee "title" embarque le site de telechargement au lieu du nom
     *  du film. Un vrai titre contient (quasi) toujours un espace. */
    function looksLikeJunkDomain(t) {
        if (!t || /\s/.test(t))
            return false;
        return /^(https?:\/\/)?(www\.)?[a-z0-9-]+\.[a-z]{2,}$/i.test(t.trim());
    }

    /** Nom de fichier nettoye (extension retiree, points/underscores -> espaces)
     *  pour un lecteur sur fichier local — bien plus parlant qu'un titre
     *  metadonnee pollue, quand ce dernier est detecte comme du bruit. */
    function filenameTitleFor(p) {
        var u = urlOf(p);
        if (u.indexOf("file://") !== 0)
            return "";
        var path = decodeURIComponent(u.substring(7));
        var name = path.substring(path.lastIndexOf("/") + 1);
        name = name.replace(/\.[a-z0-9]{2,4}$/i, "");
        name = name.replace(/[._]+/g, " ").trim();
        return name;
    }

    /** Swaps a stub browser title for the resolved show name where one exists,
     *  or a metadata title that's actually a site watermark for the local
     *  filename (mpv-mpris ne fait que relayer fidelement la metadonnee du
     *  fichier — le nettoyage doit se faire ici, cote affichage). */
    function refineTitle(p, raw) {
        if (p && netflixId.length > 0 && netflixName.length > 0
            && netflixIdOf(urlOf(p)) === netflixId
            && (!raw || raw === "Netflix"))
            return netflixName;
        if (looksLikeJunkDomain(raw)) {
            var fn = filenameTitleFor(p);
            if (fn.length > 0)
                return fn;
        }
        return raw;
    }

    /** Twitch exposes no MPRIS art; resolve the streamer avatar async, live preview stands in. */
    property string twitchAvatar: ""
    property string twitchChannel: ""
    onTrackUrlChanged: {
        resolveTwitch();
        resolveNetflix();
    }

    function resolveTwitch() {
        var ch = twitchChannelOf(trackUrl);
        if (ch === twitchChannel)
            return;
        twitchChannel = ch;
        twitchAvatar = "";
        if (ch.length === 0)
            return;
        var xhr = new XMLHttpRequest();
        xhr.onreadystatechange = function() {
            if (xhr.readyState === XMLHttpRequest.DONE && xhr.status === 200) {
                var r = xhr.responseText.trim();
                if (r.indexOf("https:") === 0 && r.length > 12 && root.twitchChannel === ch)
                    root.twitchAvatar = r;
            }
        };
        xhr.open("GET", "https://decapi.me/twitch/avatar/" + ch);
        xhr.send();
    }

    GlobalShortcut {
        appid: "quickshell"
        name: "mediaToggle"
        description: "Play or pause the active media player"
        onPressed: { var a = root.active; if (a && a.canTogglePlaying) a.togglePlaying(); }
    }
    GlobalShortcut {
        appid: "quickshell"
        name: "mediaNext"
        description: "Skip to the next track"
        onPressed: { var a = root.active; if (a && a.canGoNext) a.next(); }
    }
    GlobalShortcut {
        appid: "quickshell"
        name: "mediaPrev"
        description: "Skip to the previous track"
        onPressed: { var a = root.active; if (a && a.canGoPrevious) a.previous(); }
    }
}
