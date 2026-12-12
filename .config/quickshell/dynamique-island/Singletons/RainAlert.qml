pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Alerte pluie : toutes les 10 min, un seul appel Open-Meteo (current +
 * minutely_15) pour la ville de Weather et les villes surveillées
 * (Flags.rainCities, JSON [{name, lat, lon}], Réglages › Notifications).
 * Notifications, avec l'intensité (mm/h) :
 *  - « Il pleut à X » quand la pluie commence ;
 *  - « Pluie plus forte à X » quand elle devient forte ;
 *  - « Pluie dans ~15 min à X » si elle arrive sous 30 min (une fois par
 *    averse, réarmée quand l'heure qui vient redevient sèche).
 * Flags.rainAlerts coupe les notifications (les données restent à jour).
 */
Singleton {
    id: root

    /** Minutes avant la pluie dans la ville principale (-1 : rien sous 30 min). */
    property int rainIn: -1
    property bool raining: false
    /** Niveau (0-4) de la pluie dans la ville principale, pour l'effet à l'écran. */
    property int mainLevel: 0
    /** Code météo WMO de la ville principale (neige, brouillard, orage : SkyFx). -1 = inconnu. */
    property int mainCode: -1
    /** Aperçu demandé depuis les réglages (niveau 1-4, 0 = aucun), coupé après 10 s. */
    property int preview: 0
    /** La pluie à l'écran est en cours (début d'averse → Flags.rainFxSec secondes ; 0 = tant qu'il pleut). */
    property bool fxShown: false
    /** Plus forte pluie parmi les villes qui déclenchent les effets (ta ville, et les
     *  villes suivies si Flags.weatherFxAllCities). */
    property int fxRainLevel: 0
    /** Ville qui a lancé la dernière pluie à l'écran. */
    property string fxCity: ""
    /** Niveau de la pluie à l'écran : l'aperçu, sinon la pluie réelle pendant la durée choisie. */
    readonly property int fxLevel: !Flags.rainFx ? 0 : (root.preview > 0 ? root.preview : (root.fxShown ? root.fxRainLevel : 0))

    /** Lance (ou relance) l'effet : il s'arrête seul après la durée choisie. */
    function startFx() {
        root.fxShown = true;
        if (Flags.rainFxSec > 0) {
            fxTimer.interval = Flags.rainFxSec * 1000;
            fxTimer.restart();
        } else {
            fxTimer.stop();
        }
    }

    function previewFx(level) {
        root.preview = level;
        previewTimer.interval = (Flags.rainFxSec > 0 ? Flags.rainFxSec : 10) * 1000;
        previewTimer.restart();
    }

    /** État par ville : [{name, main, mmh, level, label, soon, soonMmh}], ville principale en premier. */
    property var cities: []
    /** Mémoire entre deux relevés, par nom de ville : {level, armed}. */
    property var memo: ({})
    property var pending: []
    /** Relevés ratés de suite (réseau, API) : voir la reprise dans le Process. */
    property int fetchFails: 0

    /** La mémoire est gardée dans un fichier : sans lui, chaque redémarrage ou
     *  rechargement de l'île repartait de « pas de pluie avant » et croyait à une
     *  averse qui commence (notification « Il pleut… », pluie à l'écran, parfois
     *  à 0 mm quand seul le code météo dit bruine). Au-delà de memoMaxAge elle
     *  est jetée, comme une première mise en route. */
    readonly property string memoPath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/rain-memo.json"
    readonly property real memoMaxAge: 6 * 3600 * 1000
    FileView {
        id: memoFile
        path: root.memoPath
        blockLoading: true
        printErrors: false
    }
    function loadMemo() {
        try {
            var d = JSON.parse(memoFile.text());
            if (d && d.memo && Date.now() - d.savedAt < root.memoMaxAge)
                root.memo = d.memo;
        } catch (e) {}
    }
    function saveMemo() {
        Quickshell.execDetached(["sh", "-c",
            "mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$0\" > \"$1\"",
            JSON.stringify({ savedAt: Date.now(), memo: root.memo }), root.memoPath]);
    }
    Component.onCompleted: root.loadMemo()

    readonly property real wetMm: 0.1   // par quart d'heure
    /** Code météo de pluie (bruine, pluie, verglaçante, averses, orage) : la
     *  bruine fine passe souvent à 0,0 mm dans `precipitation` alors que le
     *  code dit « pluie faible » — elle compte alors comme pluie faible. */
    function rainCode(c) { return (c >= 51 && c <= 67) || (c >= 80 && c <= 82) || c >= 95; }

    /** Niveaux en mm/h (seuils Météo-France). */
    function levelOf(mmh) {
        if (mmh < 2.5) return 1;
        if (mmh < 7.6) return 2;
        if (mmh < 50) return 3;
        return 4;
    }
    function labelOf(level) {
        return ["Sec", "Pluie faible", "Pluie modérée", "Pluie forte", "Pluie violente"][level] || "";
    }
    function fmt(mmh) {
        if (!(mmh >= 0.05)) return "traces";   // jamais « 0,0 mm/h »
        return (mmh < 10 ? mmh.toFixed(1).replace(".", ",") : Math.round(mmh)) + " mm/h";
    }

    function watchList() {
        var out = [];
        var seen = {};
        if (Weather.located) {
            out.push({ name: Weather.city || "Ici", lat: Weather.lat, lon: Weather.lon, main: true });
            seen[(Weather.city || "").toLowerCase()] = true;
        }
        var extra = [];
        try { extra = JSON.parse(Flags.rainCities || "[]"); } catch (e) {}
        for (var i = 0; i < extra.length; i++) {
            var c = extra[i];
            if (!c || typeof c.lat !== "number" || seen[(c.name || "").toLowerCase()])
                continue;
            seen[(c.name || "").toLowerCase()] = true;
            out.push({ name: c.name, lat: c.lat, lon: c.lon, main: false });
        }
        return out;
    }

    function fetch() {
        if (proc.running)
            return;
        var list = root.watchList();
        if (list.length === 0)
            return;
        root.pending = list;
        proc.command = ["curl", "-s", "--max-time", "12", "--retry", "2", "--retry-delay", "4",
            "https://api.open-meteo.com/v1/forecast?latitude=" + list.map(function (c) { return c.lat; }).join(",")
            + "&longitude=" + list.map(function (c) { return c.lon; }).join(",")
            + "&current=precipitation,weather_code,temperature_2m,is_day&minutely_15=precipitation&forecast_minutely_15=6&past_minutely_15=2&timezone=auto"];
        proc.running = true;
    }

    function notify(title, body) {
        if (!Flags.rainAlerts)
            return;
        Quickshell.execDetached(["notify-send", "-a", "Météo", "-i", "weather-showers", title, body]);
    }

    /** Une ville : calcule son état, envoie la notification utile, met `memo` à jour. */
    function handle(c, d, memo) {
        var m = d.minutely_15;
        var cur = d.current;
        if (!cur || !m || !m.time || !m.precipitation)
            return null;
        var mmh = (cur.precipitation || 0) * 4;
        var off = (d.utc_offset_seconds || 0) * 1000;
        var now = Date.now();
        // Pluie mesurée dans la dernière demi-heure : Open-Meteo met parfois « pluie faible » (code 61…) avec 0,0 mm
        // mesuré ; ce code ne compte comme pluie que s'il a réellement plu juste avant (sinon : sec, pas d'animation).
        var recentWet = false;
        for (var k = 0; k < m.time.length; k++) {
            var mk = Math.round((Date.parse(m.time[k] + ":00Z") - off - now) / 60000);
            if (mk >= -29 && mk <= 0 && m.precipitation[k] >= root.wetMm) recentWet = true;
        }
        var level = cur.precipitation >= root.wetMm ? root.levelOf(mmh)
            : (root.rainCode(cur.weather_code) && recentWet ? 1 : 0);
        var soon = -1, soonMm = 0, dryHour = true;
        for (var i = 0; i < m.time.length; i++) {
            var mins = Math.round((Date.parse(m.time[i] + ":00Z") - off - now) / 60000);
            if (mins < -14 || mins > 60)
                continue;
            if (m.precipitation[i] >= root.wetMm) {
                dryHour = false;
                if (soon < 0 && mins > 0 && mins <= Flags.weatherRainAlertMin) {
                    soon = mins;
                    soonMm = m.precipitation[i] * 4;
                }
            }
        }

        // Ville jamais observée (premier lancement, mémoire périmée, nouvelle
        // ville) : ce qui est en cours est l'état de départ, pas une averse qui
        // commence — ni notification ni pluie à l'écran.
        var prev = memo[c.name] || { level: level, armed: true };
        // Pluie faible isolée (un seul relevé, souvent du bruit de mesure) : elle n'est prise en compte (notification,
        // animation) que si le relevé suivant la confirme. Pluie modérée ou plus : tout de suite.
        var pend = false;
        if (level === 1 && prev.level === 0 && !prev.pend) { level = 0; pend = true; }
        var armed = prev.armed;
        if (level > 0 && prev.level === 0) {
            root.notify("Il pleut à " + c.name, root.labelOf(level) + " · " + root.fmt(mmh));
            armed = false;
        } else if (level >= 3 && level > prev.level) {
            root.notify("Pluie plus forte à " + c.name, root.labelOf(level) + " · " + root.fmt(mmh));
        } else if (level === 0 && armed && soon > 0) {
            root.notify("Pluie dans ~" + soon + " min à " + c.name,
                root.labelOf(root.levelOf(soonMm)) + " · " + root.fmt(soonMm) + (c.main ? " · pense au parapluie" : ""));
            armed = false;
        }
        if (dryHour && level === 0)
            armed = true;
        memo[c.name] = { level: level, armed: armed, pend: pend };

        return { name: c.name, main: c.main, mmh: mmh, rose: level > prev.level, code: typeof cur.weather_code === "number" ? cur.weather_code : -1,
                 temp: typeof cur.temperature_2m === "number" ? Math.round(cur.temperature_2m) : null, isDay: cur.is_day !== 0, level: level, label: root.labelOf(level),
                 soon: level === 0 ? soon : -1, soonMmh: soonMm };
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var d = JSON.parse(this.text);
                    if (!Array.isArray(d))
                        d = [d];
                    if (d.length === 0 || d[0].error || !d[0].current)
                        throw new Error("réponse Open-Meteo invalide");
                    root.fetchFails = 0;
                    var memo = Object.assign({}, root.memo);
                    var out = [];
                    for (var i = 0; i < root.pending.length && i < d.length; i++) {
                        var r = root.handle(root.pending[i], d[i], memo);
                        if (r) out.push(r);
                    }
                    root.memo = memo;
                    root.saveMemo();
                    root.cities = out;
                    var main = out.length && out[0].main ? out[0] : null;
                    root.raining = main ? main.level > 0 : false;
                    var lvl = main ? main.level : 0;
                    root.mainLevel = lvl;
                    // Pluie à l'écran : dès que l'averse commence ou se renforce
                    // dans l'une des villes retenues.
                    var fx = out.filter(function (c) { return c.main || Flags.weatherFxAllCities; });
                    var top = 0, rose = null;
                    for (var j = 0; j < fx.length; j++) {
                        top = Math.max(top, fx[j].level);
                        if (fx[j].rose && fx[j].level > 0 && (!rose || fx[j].level > rose.level)) rose = fx[j];
                    }
                    root.fxRainLevel = top;
                    if (rose) { root.fxCity = rose.name; root.startFx(); }
                    else if (top === 0) { root.fxShown = false; fxTimer.stop(); }
                    root.mainCode = main ? main.code : -1;
                    root.rainIn = main ? main.soon : -1;
                } catch (e) {
                    // Réseau coupé ou API en panne : on garde le dernier état quelques relevés, puis on l'efface
                    // (au bout de 3 échecs, ~30 min) pour qu'une animation ou une alerte périmée ne reste pas.
                    root.fetchFails++;
                    if (root.fetchFails >= 3) {
                        root.fxShown = false; fxTimer.stop();
                        root.raining = false; root.mainLevel = 0; root.rainIn = -1; root.fxRainLevel = 0; root.cities = [];
                    }
                }
            }
        }
    }

    Timer {
        interval: 600000
        repeat: true
        running: true
        triggeredOnStart: true
        onTriggered: root.fetch()
    }
    Timer {
        id: fxTimer
        onTriggered: root.fxShown = false
    }
    Timer {
        id: previewTimer
        interval: 10000
        onTriggered: root.preview = 0
    }
    Timer {
        id: refetch
        interval: 1500
        onTriggered: root.fetch()
    }
    Connections {
        target: Weather
        function onLocatedChanged() { refetch.restart(); }
        function onCityChanged() { refetch.restart(); }
    }
    Connections {
        target: Flags
        function onRainCitiesChanged() { refetch.restart(); }
    }
}
