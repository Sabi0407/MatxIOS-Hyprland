pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Live weather for the pill's hover glance, served by Open-Meteo with no API key.
 * Location resolves once and is cached so a restart never re-hits the network for
 * coordinates: by default the city, latitude and longitude come from a keyless IP
 * lookup (ip-api), but a non-empty `Flags.weatherCity` override geocodes that name
 * via Open-Meteo's geocoder instead. Once coordinates are known the forecast runs
 * immediately and then every 20 minutes, exposing the current conditions plus a
 * 24-hour hourly strip.
 *
 * Everything is async through `Process` + `curl`, mirroring how Sysmon and Devices
 * fetch, so startup never blocks on a slow or absent connection. Every JSON parse
 * is guarded: a partial body or network blip leaves the last good values in place.
 * The last successful forecast is also cached to disk, so the instant the deferred
 * singleton arms on first hover the glance renders instantly from cache and the
 * fresh fetch lands ~1 second later in the background.
 *
 * Conditions render as on-brand kanji rather than icons — 晴 clear, 曇 cloud,
 * 雨 rain, 雪 snow, 霧 fog, 雷 thunder, 月 a clear night — keyed off the WMO weather
 * code via `glyphFor`, with `labelFor` giving the short english word.
 */
Singleton {
    id: root

    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/weather"

    property int tempNow: 0
    property int apparentNow: 0
    property int codeNow: 0
    property int humidity: 0
    property real windNow: 0
    property bool isDay: true
    property string city: ""
    property var hourly: []
    property var daily: []
    property bool ready: false

    /** True once a fetch has come back without usable data (bad JSON, curl
     *  failure, missing `current` block) — kept separate from `ready` so a
     *  network blip shows "dernière mise à jour" on stale data instead of
     *  silently freezing the chip with no explanation. Cleared on the next
     *  success. */
    property bool fetchFailed: false
    property int retryCount: 0
    property real lastFetchMs: 0
    readonly property alias fetching: wxProc.running
    property int tick: 0

    property real lat: 0
    property real lon: 0
    property bool located: false

    /**
     * Set the first time any weather UI is demanded (pill expands / a surface
     * opens). Until then nothing touches the network: the chip renders from the
     * disk cache, and the 20-minute refresh stays silent. This keeps the
     * always-built chip layout-stable and instant from the first frame.
     */
    property bool needed: false

    /**
     * Maps a WMO weather code to its on-brand kanji. Clear skies show 月 at night
     * so the glance reads day-versus-night at a glance; every other condition is
     * the same glyph round the clock.
     */
    function glyphFor(code, day) {
        if (code === 0)
            return day ? "sun" : "moon";
        if (code <= 3)
            return "cloud";
        if (code === 45 || code === 48)
            return "cloud-fog";
        if (code >= 95)
            return "cloud-lightning";
        if ((code >= 71 && code <= 77) || code === 85 || code === 86)
            return "cloud-snow";
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82))
            return "cloud-rain";
        return "cloud";
    }

    /** Température selon l'unité choisie (Réglages › Météo › Dans l'île). */
    function tempText(c) {
        return Flags.weatherTempUnit === "F" ? Math.round(c * 9 / 5 + 32) + "°" : Math.round(c) + "°";
    }
    /** Vent selon l'unité choisie. */
    function windText(kmh) {
        if (Flags.weatherWindUnit === "ms") return Math.round(kmh / 3.6) + " m/s";
        if (Flags.weatherWindUnit === "mph") return Math.round(kmh * 0.621) + " mph";
        return Math.round(kmh) + " km/h";
    }

    /** "il y a 12min" style label off `lastFetchMs`, re-evaluated by `tick`. */
    function updatedLabel() {
        void root.tick;
        if (!root.lastFetchMs)
            return "";
        var m = Math.floor((Date.now() - root.lastFetchMs) / 60000);
        if (m < 1) return "à l'instant";
        if (m < 60) return "il y a " + m + " min";
        return "il y a " + Math.floor(m / 60) + " h";
    }

    /** Short french word for a WMO weather code, for labels and accessibility. */
    function labelFor(code) {
        if (code === 0)
            return "Dégagé";
        if (code <= 3)
            return "Nuageux";
        if (code === 45 || code === 48)
            return "Brouillard";
        if (code >= 95)
            return "Orage";
        if ((code >= 71 && code <= 77) || code === 85 || code === 86)
            return "Neige";
        if ((code >= 51 && code <= 67) || (code >= 80 && code <= 82))
            return "Pluie";
        return "Nuageux";
    }

    /** Persist resolved coordinates so a restart skips the location round-trip. */
    function writeLoc() {
        if (root.cours) return;
        locCache.setText(JSON.stringify({ city: root.city, lat: root.lat, lon: root.lon }));
    }

    /**
     * Persists the last good forecast so a fresh session shows conditions instantly
     * instead of a blank chip while the first fetch runs.
     */
    function writeWeather() {
        if (root.cours) return;
        weatherCache.setText(JSON.stringify({
            tempNow: root.tempNow,
            apparentNow: root.apparentNow,
            codeNow: root.codeNow,
            humidity: root.humidity,
            windNow: root.windNow,
            isDay: root.isDay,
            hourly: root.hourly,
            daily: root.daily,
            lastFetchMs: root.lastFetchMs,
            ts: Date.now()
        }));
    }

    /**
     * Applies the cached forecast synchronously (blockLoading) at instantiation.
     * No network is touched; the in-flight fetch overwrites these within ~1 s.
     */
    function loadWeatherCache() {
        try {
            var c = JSON.parse(weatherCache.text());
            if (c && typeof c.codeNow === "number") {
                root.tempNow = c.tempNow || 0;
                root.apparentNow = c.apparentNow || 0;
                root.codeNow = c.codeNow;
                root.humidity = c.humidity || 0;
                root.windNow = c.windNow || 0;
                root.isDay = c.isDay !== false;
                root.hourly = Array.isArray(c.hourly) ? c.hourly : [];
                root.daily = Array.isArray(c.daily) ? c.daily : [];
                root.lastFetchMs = c.lastFetchMs || 0;
                root.ready = true;
            }
        } catch (e) {}
    }

    /** Échec : nouvel essai bientôt (1, 2, 5, puis 10 min) au lieu
     *  d'attendre l'heure suivante avec « Connexion impossible ». */
    function noteResult(ok) {
        root.fetchFailed = !ok;
        if (ok) {
            root.retryCount = 0;
            retryTimer.stop();
        } else if (!retryTimer.running) {
            retryTimer.interval = [60000, 120000, 300000, 600000][Math.min(root.retryCount, 3)];
            root.retryCount++;
            retryTimer.restart();
        }
    }

    function fetchWeather() {
        if (!root.needed || !located || wxProc.running)
            return;
        wxProc.running = true;
    }

    // ── Mode cours : la météo est celle de l'école (Paris 12e) ─────────────────────────────────
    // Rien n'est écrit dans les réglages ni dans les caches (writeLoc / writeWeather sortent en mode cours) : à la sortie,
    // la position habituelle (ville choisie ou suivie) et sa dernière prévision reviennent telles quelles.
    readonly property bool cours: Cours.active
    readonly property string coursCity: "Paris 12e"
    readonly property real coursLat: 48.8409
    readonly property real coursLon: 2.3876

    /** Relance une prévision tout de suite, même si personne n'a encore ouvert la météo (changement de lieu demandé). */
    function refreshNow() {
        if (!wxProc.running)
            wxProc.running = true;
    }

    function applyCours() {
        if (root.cours) {
            root.city = root.coursCity;
            root.lat = root.coursLat;
            root.lon = root.coursLon;
            root.located = true;
        } else {
            try {
                var c = JSON.parse(locCache.text());
                if (c && typeof c.lat === "number" && typeof c.lon === "number") {
                    root.city = c.city || "";
                    root.lat = c.lat;
                    root.lon = c.lon;
                    root.located = true;
                }
            } catch (e) {}
            root.loadWeatherCache();
        }
        root.refreshNow();
        if (!root.cours)
            root.locate();
    }

    Connections {
        target: Cours
        function onActiveChanged() { root.applyCours(); }
    }

    /** First weather demand arms the network path (loads fresh data on hover). */
    onNeededChanged: {
        if (root.needed) {
            if (root.located)
                root.fetchWeather();
            else
                root.locate();
        }
    }

    /**
     * Loads cached coordinates synchronously (blockLoading) but defers location
     * lookup and the forecast fetch until `needed` (first hover / surface open).
     * The cached forecast already made `ready` true, so the arm shows instantly.
     */
    Component.onCompleted: {
        root.loadWeatherCache();
        try {
            var c = JSON.parse(locCache.text());
            if (c && typeof c.lat === "number" && typeof c.lon === "number") {
                root.city = c.city || "";
                root.lat = c.lat;
                root.lon = c.lon;
                root.located = true;
            }
        } catch (e) {}
        if (root.cours)
            root.applyCours();
    }

    FileView {
        id: locCache
        path: root.cacheDir + "/weather-loc.json"
        blockLoading: true
        printErrors: false
    }

    FileView {
        id: weatherCache
        path: root.cacheDir + "/weather-cache.json"
        blockLoading: true
        printErrors: false
    }

    /** Resolve coordinates: geocode the manual city override, else fall back to IP. */
    function locate() {
        if (!root.needed || root.cours)
            return;
        if (Flags.weatherCity && Flags.weatherCity.trim().length > 0)
            geoProc.running = true;
        else
            ipProc.running = true;
    }

    /** True while setLocation() is assigning Flags.weatherCity itself, so the
     *  Connections below don't fire a redundant re-geocode (which could land
     *  on a different candidate than the one just explicitly picked from the
     *  suggestion list, e.g. an ambiguous city name shared by several places). */
    property bool suppressLocate: false

    Connections {
        target: Flags
        function onWeatherCityChanged() { if (!root.suppressLocate) root.locate(); }
    }

    /** Applies a suggestion picked from the city search dropdown directly,
     *  skipping the geocode round-trip since its coordinates are already known. */
    function setLocation(name, lat, lon) {
        root.suppressLocate = true;
        Flags.weatherCity = name;
        root.suppressLocate = false;
        if (root.cours) return;
        root.city = name;
        root.lat = lat;
        root.lon = lon;
        root.located = true;
        root.writeLoc();
        root.fetchWeather();
    }

    /** Live city-search-as-you-type: debounced multi-result geocode for the
     *  suggestion dropdown (separate from `locate()`'s single-result resolve). */
    property var suggestions: []
    property string pendingQuery: ""
    property string queuedQuery: ""
    readonly property alias searching: searchProc.running

    function searchCity(q) {
        var query = (q || "").trim();
        root.pendingQuery = query;
        if (query.length < 2) {
            root.suggestions = [];
            searchDebounce.stop();
            root.queuedQuery = "";
            return;
        }
        searchDebounce.restart();
    }

    function clearSuggestions() {
        root.suggestions = [];
        root.pendingQuery = "";
        root.queuedQuery = "";
        searchDebounce.stop();
    }

    Timer {
        id: searchDebounce
        interval: 300
        onTriggered: {
            if (searchProc.running) {
                root.queuedQuery = root.pendingQuery;
                return;
            }
            searchProc.running = true;
        }
    }

    Process {
        id: searchProc
        command: ["curl", "-s", "--max-time", "8", "-G",
            "https://geocoding-api.open-meteo.com/v1/search",
            "--data-urlencode", "name=" + root.pendingQuery,
            "--data-urlencode", "count=6",
            "--data-urlencode", "language=fr"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(this.text);
                    var out = [];
                    if (Array.isArray(d.results)) {
                        for (var i = 0; i < d.results.length; i++) {
                            var r = d.results[i];
                            if (typeof r.latitude !== "number" || typeof r.longitude !== "number")
                                continue;
                            out.push({
                                name: r.name || "",
                                admin1: r.admin1 || "",
                                country: r.country || "",
                                lat: r.latitude,
                                lon: r.longitude
                            });
                        }
                    }
                    root.suggestions = out;
                } catch (e) { root.suggestions = []; }
                if (root.queuedQuery.length) {
                    root.pendingQuery = root.queuedQuery;
                    root.queuedQuery = "";
                    searchProc.running = true;
                }
            }
        }
    }

    Process {
        id: ipProc
        command: ["curl", "-s", "--max-time", "8", "http://ip-api.com/json?fields=lat,lon,city"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(this.text);
                    if (typeof d.lat === "number" && typeof d.lon === "number" && !Vpn.protonConnected)
                        root.moveTo(d.city || "", d.lat, d.lon);
                } catch (e) {}
            }
        }
    }

    Process {
        id: geoProc
        command: ["curl", "-s", "--max-time", "8", "-G",
            "https://geocoding-api.open-meteo.com/v1/search",
            "--data-urlencode", "name=" + (Flags.weatherCity || ""),
            "--data-urlencode", "count=1"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(this.text);
                    var r = d.results && d.results[0];
                    if (root.cours) return;
                    if (r && typeof r.latitude === "number" && typeof r.longitude === "number") {
                        root.city = r.name || "";
                        root.lat = r.latitude;
                        root.lon = r.longitude;
                        root.located = true;
                        root.writeLoc();
                        root.fetchWeather();
                    } else {
                        root.ipProc.running = true;
                    }
                } catch (e) { root.ipProc.running = true; }
            }
        }
    }

    Process {
        id: wxProc
        // --retry : Open-Meteo renvoie parfois un 503 passager (surtout depuis
        // une IP ProtonVPN partagée) ; curl réessaie seul les 429/5xx.
        command: ["curl", "-s", "--max-time", "10", "--retry", "3", "--retry-delay", "4",
            "https://api.open-meteo.com/v1/forecast?latitude=" + root.lat
            + "&longitude=" + root.lon
            + "&current=temperature_2m,weather_code,is_day,relative_humidity_2m,apparent_temperature,wind_speed_10m"
            + "&hourly=temperature_2m,weather_code,precipitation_probability,is_day&forecast_hours=24"
            + "&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max&forecast_days=6&timezone=auto"]
        onExited: function(exitCode) {
            if (exitCode !== 0)
                root.noteResult(false);
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(this.text);
                    var cur = d.current;
                    if (!cur) {
                        root.noteResult(false);
                        return;
                    }
                    var rows = [];
                    var h = d.hourly;
                    if (h && h.time && h.temperature_2m && h.weather_code) {
                        var hp = h.precipitation_probability || [];
                        var n = Math.min(h.time.length, h.temperature_2m.length, h.weather_code.length);
                        for (var i = 0; i < n; i++) {
                            rows.push({
                                hour: h.time[i].slice(11, 13),
                                temp: Math.round(h.temperature_2m[i]),
                                code: h.weather_code[i],
                                rain: typeof hp[i] === "number" ? hp[i] : 0,
                                isDay: !h.is_day || h.is_day[i] !== 0
                            });
                        }
                    }
                    var days = [];
                    var dd = d.daily;
                    if (dd && dd.time && dd.weather_code && dd.temperature_2m_max && dd.temperature_2m_min) {
                        var dn = ["Dim", "Lun", "Mar", "Mer", "Jeu", "Ven", "Sam"];
                        var dp = dd.precipitation_probability_max || [];
                        var m = Math.min(dd.time.length, dd.weather_code.length, dd.temperature_2m_max.length, dd.temperature_2m_min.length);
                        // Open-Meteo's day 0 is today, déjà couvert par PROCHAINES
                        // HEURES juste au-dessus : "5 JOURS" ne doit montrer que
                        // les jours à venir, pas aujourd'hui une seconde fois sous
                        // un nom qui prête à confusion (ex: "Mar" un mardi).
                        for (var j = 1; j < m; j++) {
                            days.push({
                                day: dn[new Date(dd.time[j]).getDay()],
                                code: dd.weather_code[j],
                                tempMax: Math.round(dd.temperature_2m_max[j]),
                                tempMin: Math.round(dd.temperature_2m_min[j]),
                                rain: typeof dp[j] === "number" ? Math.round(dp[j]) : 0
                            });
                        }
                    }
                    root.tempNow = Math.round(cur.temperature_2m);
                    root.apparentNow = Math.round(cur.apparent_temperature !== undefined ? cur.apparent_temperature : cur.temperature_2m);
                    root.codeNow = cur.weather_code;
                    root.humidity = Math.round(cur.relative_humidity_2m);
                    root.windNow = Math.round(cur.wind_speed_10m || 0);
                    root.isDay = cur.is_day === 1;
                    // Only replace hourly/daily when this response actually carried
                    // them: a response with a valid `current` block but a missing or
                    // malformed hourly/daily block must not blank out an already-good
                    // forecast (matches the "last good values in place" guarantee above).
                    if (rows.length > 0)
                        root.hourly = rows;
                    if (days.length > 0)
                        root.daily = days;
                    root.noteResult(true);
                    root.lastFetchMs = Date.now();
                    root.ready = true;
                    root.writeWeather();
                } catch (e) { root.noteResult(false); }
            }
        }
    }

    Timer {
        interval: 30000
        running: root.ready
        repeat: true
        onTriggered: root.tick++
    }

    Timer {
        interval: 3600000
        running: true
        repeat: true
        onTriggered: root.fetchWeather()
    }

    // ── Suivre ma position (Réglages › Météo) ─────────────────────────────
    // En mode automatique (Flags.weatherCity vide), la position est relue
    // toutes les 10 min et à la déconnexion de ProtonVPN. Avec ProtonVPN
    // connecté, l'IP est celle du serveur (autre pays) : on reprend alors la
    // position déjà vue sur ce Wi-Fi, sinon on garde la dernière.
    property var ssidLoc: ({})

    function relocate() {
        if (root.cours || (Flags.weatherCity && Flags.weatherCity.trim().length) || !Flags.weatherFollowMe || relocProc.running)
            return;
        relocProc.running = true;
    }

    /** Distance approximative en km (suffisant pour ignorer les petits écarts de l'IP). */
    function km(lat1, lon1, lat2, lon2) {
        var x = (lon2 - lon1) * Math.cos((lat1 + lat2) * Math.PI / 360) * 111.32;
        var y = (lat2 - lat1) * 110.57;
        return Math.sqrt(x * x + y * y);
    }

    function moveTo(city, lat, lon) {
        if (root.cours) return;
        if (root.located && root.km(root.lat, root.lon, lat, lon) < 40)
            return;   // même coin : l'IP d'un FAI peut se tromper de 20 km, on ne change rien
        var first = !root.located;
        root.city = city;
        root.lat = lat;
        root.lon = lon;
        root.located = true;
        root.writeLoc();
        root.fetchWeather();
        if (!first)
            Quickshell.execDetached(["notify-send", "-a", "Météo", "-i", "find-location", "Nouvelle position", "Météo et alertes suivent maintenant " + city]);
    }

    FileView {
        id: ssidCache
        path: root.cacheDir + "/ssid-loc.json"
        blockLoading: true
        printErrors: false
        onLoaded: { try { root.ssidLoc = JSON.parse(ssidCache.text()) || {}; } catch (e) {} }
    }

    Process {
        id: relocProc
        command: ["bash", "-c", "LC_ALL=C nmcli -t -f active,ssid dev wifi 2>/dev/null | sed -n 's/^yes://p' | head -1; curl -s --max-time 8 'http://ip-api.com/json?fields=status,lat,lon,city'"]
        stdout: StdioCollector {
            onStreamFinished: {
                var lines = this.text.split("\n");
                var ssid = (lines[0] || "").trim();
                var loc = null;
                try { loc = JSON.parse(lines.slice(1).join("\n")); } catch (e) {}
                if (Vpn.protonConnected) {
                    var known = ssid ? root.ssidLoc[ssid] : null;
                    if (known) root.moveTo(known.city, known.lat, known.lon);
                    return;
                }
                if (!loc || loc.status !== "success" || typeof loc.lat !== "number")
                    return;
                if (ssid) {
                    var m = Object.assign({}, root.ssidLoc);
                    m[ssid] = { city: loc.city || "", lat: loc.lat, lon: loc.lon };
                    root.ssidLoc = m;
                    ssidCache.setText(JSON.stringify(m));
                }
                root.moveTo(loc.city || "", loc.lat, loc.lon);
            }
        }
    }
    Timer {
        interval: 600000
        repeat: true
        running: Flags.weatherFollowMe
        triggeredOnStart: true
        onTriggered: root.relocate()
    }
    Connections {
        target: Vpn
        function onProtonConnectedChanged() { if (!Vpn.protonConnected) relocDelay.restart(); }
    }
    Timer { id: relocDelay; interval: 5000; onTriggered: root.relocate() }

    Timer {
        id: retryTimer
        repeat: false
        onTriggered: root.fetchWeather()
    }
}
