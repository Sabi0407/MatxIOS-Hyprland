pragma Singleton
import QtQuick
import Quickshell

/**
 * Pilote des effets météo à l'écran (components/WeatherFx.qml) : pluie, neige,
 * brouillard et orage. Chaque effet démarre quand la condition commence dans
 * ta ville ou dans une ville suivie (Flags.weatherFxAllCities, relevé de
 * RainAlert.cities), reste la durée réglée
 * dans Réglages › Météo (en secondes, 0 = tant que ça dure), puis s'efface.
 * Les boutons « Tester » passent par preview(kind).
 */
Singleton {
    id: root

    readonly property int rainLevel: RainAlert.fxLevel
    property bool snow: false
    property bool fog: false
    property bool thunder: false
    /** Incrémenté à chaque éclair : WeatherFx lance un flash. */
    property int flashTick: 0
    /** Effet en aperçu ("rain", "snow", "fog", "thunder" ou ""). */
    property string previewing: RainAlert.preview > 0 ? "rain" : root._preview
    property string _preview: ""

    readonly property bool active: root.rainLevel > 0 || root.snow || root.fog || root.thunder

    function isSnow(c) { return (c >= 71 && c <= 77) || c === 85 || c === 86; }
    function isFog(c) { return c === 45 || c === 48; }
    function isThunder(c) { return c >= 95; }

    function dur(sec) { return (sec > 0 ? sec : 10) * 1000; }

    function preview(kind) {
        if (kind === "rain") { RainAlert.previewFx(3); return; }
        root.stopPreview();
        root._preview = kind;
        if (kind === "snow") { root.snow = true; previewTimer.interval = root.dur(Flags.weatherSnowSec); }
        else if (kind === "fog") { root.fog = true; previewTimer.interval = root.dur(Flags.weatherFogSec); }
        else if (kind === "thunder") { root.thunder = true; root.flashTick++; previewTimer.interval = root.dur(Flags.weatherThunderSec); }
        previewTimer.restart();
    }
    function stopPreview() {
        if (root._preview === "") return;
        var k = root._preview;
        root._preview = "";
        root.sync(k);
    }

    /** Villes qui déclenchent les effets. */
    function sources() {
        return RainAlert.cities.filter(function (c) { return c.main || Flags.weatherFxAllCities; });
    }
    function anyCity(test) { return root.sources().some(function (c) { return test(c.code); }); }

    /** Remet un effet dans l'état dicté par la météo réelle (fin d'aperçu). */
    function sync(kind) {
        if (kind === "snow") root.snow = Flags.weatherSnowFx && root.anyCity(root.isSnow) && (Flags.weatherSnowSec === 0);
        if (kind === "fog") root.fog = Flags.weatherFogFx && root.anyCity(root.isFog) && (Flags.weatherFogSec === 0);
        if (kind === "thunder") root.thunder = Flags.weatherThunderFx && root.anyCity(root.isThunder) && (Flags.weatherThunderSec === 0);
    }

    function start(kind, sec, timer) {
        if (kind === "snow") root.snow = true;
        if (kind === "fog") root.fog = true;
        if (kind === "thunder") { root.thunder = true; root.flashTick++; }
        if (sec > 0) { timer.interval = sec * 1000; timer.restart(); } else timer.stop();
    }

    /** Dernier code météo vu par ville : un effet part quand une ville y entre. */
    property var _last: ({})
    Connections {
        target: RainAlert
        function onCitiesChanged() {
            var list = root.sources();
            var last = root._last;
            function entered(test) {
                return list.some(function (c) { return test(c.code) && !test(last[c.name] === undefined ? -1 : last[c.name]); });
            }
            var snowIn = entered(root.isSnow), fogIn = entered(root.isFog), thunderIn = entered(root.isThunder);
            var next = {};
            for (var i = 0; i < list.length; i++) next[list[i].name] = list[i].code;
            root._last = next;
            if (root._preview !== "") return;
            if (Flags.weatherSnowFx && snowIn) root.start("snow", Flags.weatherSnowSec, snowTimer);
            else if (!root.anyCity(root.isSnow)) { root.snow = false; snowTimer.stop(); }
            if (Flags.weatherFogFx && fogIn) root.start("fog", Flags.weatherFogSec, fogTimer);
            else if (!root.anyCity(root.isFog)) { root.fog = false; fogTimer.stop(); }
            if (Flags.weatherThunderFx && thunderIn) root.start("thunder", Flags.weatherThunderSec, thunderTimer);
            else if (!root.anyCity(root.isThunder)) { root.thunder = false; thunderTimer.stop(); }
        }
    }
    Connections {
        target: Flags
        function onWeatherSnowFxChanged() { if (!Flags.weatherSnowFx) root.snow = false; }
        function onWeatherFogFxChanged() { if (!Flags.weatherFogFx) root.fog = false; }
        function onWeatherThunderFxChanged() { if (!Flags.weatherThunderFx) root.thunder = false; }
    }

    Timer { id: snowTimer; onTriggered: root.snow = false }
    Timer { id: fogTimer; onTriggered: root.fog = false }
    Timer { id: thunderTimer; onTriggered: root.thunder = false }
    Timer {
        id: previewTimer
        onTriggered: {
            var k = root._preview;
            root._preview = "";
            if (k === "snow") root.snow = false;
            if (k === "fog") root.fog = false;
            if (k === "thunder") root.thunder = false;
            root.sync(k);
        }
    }
    // Éclairs pendant l'orage : un toutes les 2 à 7 s.
    Timer {
        running: root.thunder
        repeat: true
        interval: 2000 + Math.floor(Math.random() * 5000)
        onTriggered: { root.flashTick++; interval = 2000 + Math.floor(Math.random() * 5000); }
    }
}
