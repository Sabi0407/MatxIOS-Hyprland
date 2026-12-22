pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Page « Météo » de la fenêtre Réglages, en trois onglets :
 *  - Ville et alertes : ville de la météo, villes surveillées, notifications ;
 *  - Effets à l'écran : pluie, neige, brouillard, orage (SkyFx + WeatherFx),
 *    chacun avec Tester, durée en secondes et opacité ;
 *  - Dans l'île : unités, éléments visibles, heures affichées, icône animée.
 */
Column {
    id: page

    property string tab: "ville"

    width: parent ? parent.width : 0
    spacing: 18

    readonly property var rainList: { try { return JSON.parse(Flags.rainCities || "[]"); } catch (e) { return []; } }

    function rainSub(name) {
        var c = RainAlert.cities.find(function (x) { return x.name === name; });
        if (!c) return "Relevé en attente…";
        var t = c.temp === null || c.temp === undefined ? "" : Weather.tempText(c.temp) + " · ";
        if (c.level > 0) return t + c.label + " · " + RainAlert.fmt(c.mmh);
        if (c.soon > 0) return t + "pluie dans ~" + c.soon + " min";
        return t + Weather.labelFor(c.code);
    }
    function makeMain(i) {
        var l = page.rainList.slice();
        var c = l[i];
        l.splice(i, 1);
        if (Weather.located && Weather.city)
            l.splice(i, 0, { name: Weather.city, lat: Weather.lat, lon: Weather.lon });
        Flags.rainCities = JSON.stringify(l);
        Weather.setLocation(c.name, c.lat, c.lon);
    }
    function addRainCity(s) {
        var l = page.rainList.slice();
        if (!l.find(function (x) { return x.name.toLowerCase() === s.name.toLowerCase(); }))
            l.push({ name: s.name, lat: s.lat, lon: s.lon });
        Flags.rainCities = JSON.stringify(l);
    }
    function removeRainCity(i) {
        var l = page.rainList.slice();
        l.splice(i, 1);
        Flags.rainCities = JSON.stringify(l);
    }


    // ══ VILLE ET ALERTES ═════════════════════════════════════════════════════

    ReglagesGroupe {
        visible: page.tab === "ville"
        title: "Ville"

        SettingsRow {
            name: Weather.city.length ? Weather.city : "Ville non définie"
            status: Flags.weatherCity.length ? "Choisie à la main · ne bouge pas" : (Flags.weatherFollowMe ? "Ta position · suit tes déplacements" : "Ta position · détectée une fois")
            icon: "map-pin"
            last: !citySearch.open && Flags.weatherCity.length > 0
            Row {
                spacing: 8
                ReglagesBouton {
                    label: Flags.weatherCity.length ? "Automatique" : "Automatique ✓"
                    enabled: Flags.weatherCity.length > 0
                    onClicked: { Flags.weatherCity = ""; Weather.needed = true; Weather.locate(); Weather.relocate(); }
                }
                ReglagesBouton {
                    label: citySearch.open ? "Annuler" : "Changer"
                    icon: citySearch.open ? "" : "search"
                    primary: !citySearch.open
                    onClicked: citySearch.toggle()
                }
            }
        }
        CitySearch {
            id: citySearch
            onPicked: (s) => { Weather.setLocation(s.name, s.lat, s.lon); }
        }
        SettingsRow {
            info: "Sans ville choisie, la météo suit ta position approximative."
            flag: "weatherFollowMe"
            visible: Flags.weatherCity.length === 0
            name: "Suivre mes déplacements"
            icon: "map-pin"
            last: true
            LinkToggle { on: Flags.weatherFollowMe; onToggled: { Flags.weatherFollowMe = !Flags.weatherFollowMe; if (Flags.weatherFollowMe) Weather.relocate(); } }
        }
    }

    ReglagesGroupe {
        visible: page.tab === "ville"
        title: "Alertes"

        SettingsRow {
            info: "Prévient quand la pluie approche."
            flag: "rainAlerts"
            name: "Notifications de pluie"
            icon: "bell"
            LinkToggle { on: Flags.rainAlerts; onToggled: Flags.rainAlerts = !Flags.rainAlerts }
        }
        SettingsRow {
            info: "Combien de minutes à l'avance être prévenu."
            flag: "weatherRainAlertMin"
            name: "Prévenir avant la pluie"
            icon: "clock"
            last: true
            ReglagesSlider {
                from: 10; to: 60; step: 5
                format: function (v) { return Math.round(v) + " min"; }
                value: Flags.weatherRainAlertMin
                onCommitted: (v) => Flags.weatherRainAlertMin = Math.round(v)
            }
        }
    }

    // ══ EFFETS À L'ÉCRAN ═════════════════════════════════════════════════════


    // Effets : un interrupteur par type, puis des réglages communs (durée, opacité, densité, vent) appliqués à tous.
    ReglagesGroupe {
        visible: page.tab === "effets"
        title: "Effets à l'écran"

        EffectHead {
            name: "Pluie"
            icon: "cloud-rain"
            last: false
            on: Flags.rainFx
            running: SkyFx.previewing === "rain"
            onToggled: Flags.rainFx = !Flags.rainFx
            onTest: RainAlert.previewFx(3)
        }
        EffectHead {
            name: "Neige"
            icon: "cloud-snow"
            last: false
            on: Flags.weatherSnowFx
            running: SkyFx.previewing === "snow"
            onToggled: Flags.weatherSnowFx = !Flags.weatherSnowFx
            onTest: SkyFx.preview("snow")
        }
        EffectHead {
            name: "Brouillard"
            icon: "cloud-fog"
            last: false
            on: Flags.weatherFogFx
            running: SkyFx.previewing === "fog"
            onToggled: Flags.weatherFogFx = !Flags.weatherFogFx
            onTest: SkyFx.preview("fog")
        }
        EffectHead {
            name: "Orage"
            icon: "cloud-lightning"
            last: true
            on: Flags.weatherThunderFx
            running: SkyFx.previewing === "thunder"
            onToggled: Flags.weatherThunderFx = !Flags.weatherThunderFx
            onTest: SkyFx.preview("thunder")
        }
    }

    // Averses de saison : neige à Noël, confettis au Nouvel an, braises à Halloween, feuilles à l'automne, pétales au printemps.
    ReglagesGroupe {
        visible: page.tab === "effets"
        title: "Saisons et fêtes"

        SettingsRow {
            info: "Effets animés à l'écran selon la saison et les fêtes."
            flag: "seasonFx"
            name: "Averse de saison"
            status: Season.today !== "" ? "Aujourd'hui : " + Season.names[Season.today] + " · 45 s toutes les 2 h" : "Rien de prévu aujourd'hui"
            icon: "sparkles"
            last: !Flags.seasonFx
            LinkToggle { on: Flags.seasonFx; onToggled: Flags.seasonFx = !Flags.seasonFx }
        }
        SettingsRow {
            info: "Lance un effet tout de suite pour le voir."
            visible: Flags.seasonFx
            name: "Essayer"
            icon: "play"
            last: true
            ReglagesSelect {
                placeholder: "Choisir…"
                options: [{ label: "Noël (neige)", value: "noel" }, { label: "Nouvel an (confettis)", value: "nouvelan" },
                          { label: "Halloween (braises)", value: "halloween" }, { label: "Automne (feuilles)", value: "automne" },
                          { label: "Printemps (pétales)", value: "printemps" }]
                value: Season.active ? Season.fx : ""
                onPicked: (v) => Season.preview(v)
            }
        }
    }

    ReglagesGroupe {
        folded: true
        readonly property bool anyFx: Flags.rainFx || Flags.weatherSnowFx || Flags.weatherFogFx || Flags.weatherThunderFx
        visible: page.tab === "effets" && anyFx
        title: "Réglages communs"

        SettingsRow {
            info: "Force de la pluie pour l'essai."
            visible: Flags.rainFx
            name: "Intensité d'essai (pluie)"
            icon: "play"
            ReglagesSelect {
                options: [{ label: "Faible", value: 1 }, { label: "Modérée", value: 2 }, { label: "Forte", value: 3 }, { label: "Violente", value: 4 }]
                value: RainAlert.preview
                onPicked: (v) => RainAlert.previewFx(v)
            }
        }
        SettingsRow {
            info: "Combien de temps l'effet reste à l'écran."
            name: "Durée de l'effet"
            icon: "clock"
            DurationPick {
                value: Flags.rainFxSec
                onPicked: (v) => {
                    Flags.rainFxSec = v; Flags.weatherSnowSec = v; Flags.weatherFogSec = v; Flags.weatherThunderSec = v;
                    if (RainAlert.fxShown) RainAlert.startFx();
                }
            }
        }
        SettingsRow {
            info: "Transparence de l'effet."
            name: "Opacité de l'effet"
            icon: "eye"
            ReglagesSlider {
                from: 0.2; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: Flags.rainFxOpacity
                onCommitted: (v) => { Flags.rainFxOpacity = v; Flags.weatherSnowOpacity = v; Flags.weatherFogOpacity = v; }
            }
        }
        SettingsRow {
            info: "Quantité de gouttes ou de flocons."
            visible: Flags.rainFx || Flags.weatherSnowFx
            name: "Densité"
            icon: "droplet"
            ReglagesSlider {
                from: 0.4; to: 2; step: 0.1
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: Flags.rainFxDensity
                onCommitted: (v) => { Flags.rainFxDensity = v; Flags.weatherSnowDensity = v; }
            }
        }
        SettingsRow {
            info: "Inclinaison de la pluie sous le vent."
            visible: Flags.rainFx || Flags.weatherSnowFx
            name: "Force du vent"
            icon: "wind"
            last: !Flags.weatherThunderFx
            ReglagesSlider {
                from: -1; to: 1; step: 0.1
                format: function (v) { return Math.abs(v) < 0.05 ? "Aucun" : (v > 0 ? "→ " : "← ") + Math.round(Math.abs(v) * 100) + " %"; }
                value: Flags.rainFxWind / 25
                onCommitted: (v) => { Flags.rainFxWind = Math.round(v * 25); Flags.weatherSnowWind = Math.round(v * 60); }
            }
        }
        SettingsRow {
            info: "Intensité des éclairs pendant l'orage."
            flag: "weatherThunderStrength"
            visible: Flags.weatherThunderFx
            name: "Force des éclairs"
            icon: "sun"
            last: true
            ReglagesSlider { from: 0.2; to: 1; step: 0.05; format: function (v) { return Math.round(v * 100) + " %"; }; value: Flags.weatherThunderStrength; onCommitted: (v) => Flags.weatherThunderStrength = v }
        }
    }

    // ══ DANS L'ÎLE ═══════════════════════════════════════════════════════════

    ReglagesGroupe {
        visible: page.tab === "ilemeteo"
        title: "Unités"
        folded: true

        SettingsRow {
            flag: "weatherTempUnit"
            name: "Température"
            icon: "thermometer"
            SettingsSeg {
plain: true
                options: [{ label: "°C", value: "C" }, { label: "°F", value: "F" }]
                value: Flags.weatherTempUnit
                onPicked: (v) => Flags.weatherTempUnit = v
            }
        }
        SettingsRow {
            flag: "weatherWindUnit"
            name: "Vent"
            icon: "wind"
            last: true
            SettingsSeg {
plain: true
                options: [{ label: "km/h", value: "kmh" }, { label: "m/s", value: "ms" }, { label: "mph", value: "mph" }]
                value: Flags.weatherWindUnit
                onPicked: (v) => Flags.weatherWindUnit = v
            }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.tab === "ville"
        title: "Villes suivies"
        folded: true

        SettingsRow {
            name: (Weather.city || "Ta ville")
            status: page.rainSub(Weather.city || "Ici") + "  ·  ville principale"
            icon: "map-pin"
        }
        Repeater {
            model: page.rainList
            delegate: SettingsRow {
                id: crow
                required property var modelData
                required property int index
                name: crow.modelData.name
                status: page.rainSub(crow.modelData.name)
                icon: "cloud-rain"
                Row {
                    spacing: 8
                    ReglagesBouton { label: "Principale"; icon: "map-pin"; onClicked: page.makeMain(crow.index) }
                    ReglagesBouton { label: "Retirer"; icon: "trash"; danger: true; onClicked: page.removeRainCity(crow.index) }
                }
            }
        }
        SettingsRow {
            name: "Ajouter une ville"
            status: page.rainList.length + " ville" + (page.rainList.length > 1 ? "s" : "") + " en plus de la tienne"
            icon: "plus"
            last: !addSearch.open
            ReglagesBouton {
                label: addSearch.open ? "Annuler" : "Ajouter"
                primary: !addSearch.open
                onClicked: addSearch.toggle()
            }
        }
        CitySearch {
            id: addSearch
            onPicked: (s) => page.addRainCity(s)
        }
    }

    // ══ Composants internes ══════════════════════════════════════════════════

    /** En-tête d'un effet : nom, description, bouton Tester et interrupteur. */
    component EffectHead: SettingsRow {
        id: head
        property bool on: false
        property bool running: false
        signal toggled()
        signal test()
        last: !head.on
        Row {
            spacing: 10
            ReglagesBouton {
                anchors.verticalCenter: parent.verticalCenter
                visible: head.on
                label: head.running ? "En cours…" : "Tester"
                icon: "play"
                enabled: !head.running
                onClicked: head.test()
            }
            LinkToggle {
                anchors.verticalCenter: parent.verticalCenter
                on: head.on
                onToggled: head.toggled()
            }
        }
    }

    /** Choix d'une durée en secondes : raccourcis (5 s… 1 min, ∞) ou n'importe
     *  quel nombre tapé dans la case. 0 = tant que ça dure. */
    component DurationPick: Row {
        id: dp
        property int value: 10
        property bool infinite: true
        signal picked(int v)
        readonly property var presets: dp.infinite ? [5, 10, 30, 60, 0] : [5, 10, 15, 30, 60]
        spacing: 8

        SettingsSeg {
plain: true
            anchors.verticalCenter: parent.verticalCenter
            options: dp.presets.map(function (v) { return { label: v === 0 ? "∞" : v >= 60 ? (v / 60) + " min" : v + " s", value: v }; })
            value: dp.value
            onPicked: (v) => dp.picked(v)
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 62
            height: 26
            radius: Ui.rField
            color: Ui.field
            border.width: Ui.material && !dpInput.activeFocus ? 0 : 1
            border.color: dpInput.activeFocus ? Qt.alpha(Theme.vermLit, 0.6)
                : dp.presets.indexOf(dp.value) < 0 ? Qt.alpha(Theme.vermLit, 0.45) : "transparent"
            TextInput {
                id: dpInput
                anchors.left: parent.left
                anchors.leftMargin: 8
                anchors.right: dpUnit.left
                anchors.rightMargin: 3
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: TextInput.AlignRight
                text: dp.value > 0 ? dp.value : ""
                color: Theme.cream
                font.family: Theme.fontUi
                font.pixelSize: 12
                selectByMouse: true
                selectionColor: Theme.vermLit
                validator: IntValidator { bottom: 1; top: 3600 }
                onEditingFinished: { var v = parseInt(text); if (v > 0) dp.picked(v); else text = dp.value > 0 ? dp.value : ""; }
            }
            ReglagesNote {
                id: dpUnit
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: "s"
            }
        }
    }

    /** Recherche de ville dépliable (géocodeur Open-Meteo via Weather). */
    component CitySearch: Item {
        id: cs
        property bool open: false
        signal picked(var s)
        function toggle() {
            cs.open = !cs.open;
            Weather.clearSuggestions();
            csInput.text = "";
            if (cs.open) csInput.forceActiveFocus();
        }
        function choose(s) { cs.picked(s); cs.open = false; Weather.clearSuggestions(); }

        visible: cs.open
        width: parent ? parent.width : 0
        height: cs.open ? csCol.implicitHeight + 16 : 0

        Column {
            id: csCol
            x: 16
            y: 4
            width: parent.width - 32
            spacing: 4

            Rectangle {
                width: parent.width
                height: 34
                radius: Ui.material ? 17 : 10
                color: Ui.field
                border.width: Ui.material && !csInput.activeFocus ? 0 : 1
                border.color: csInput.activeFocus ? Qt.alpha(Theme.vermLit, 0.6) : "transparent"
                GlyphIcon {
                    id: csIcon
                    anchors.left: parent.left
                    anchors.leftMargin: 11
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13
                    height: 13
                    name: "search"
                    color: Theme.faint
                    stroke: 2
                }
                TextInput {
                    id: csInput
                    anchors.left: csIcon.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 12
                    selectByMouse: true
                    selectionColor: Theme.vermLit
                    clip: true
                    onTextEdited: Weather.searchCity(text)
                    onAccepted: if (Weather.suggestions.length > 0) cs.choose(Weather.suggestions[0])
                    Keys.onEscapePressed: cs.toggle()
                    ReglagesNote {
                        visible: csInput.text === ""
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Nom de la ville…"
                        font: csInput.font
                    }
                }
            }
            ReglagesNote {
                visible: csInput.text.length >= 2 && !Weather.searching && Weather.suggestions.length === 0
                leftPadding: 4
                text: "Aucune ville trouvée"
            }
            Repeater {
                model: cs.open ? Weather.suggestions : []
                delegate: Rectangle {
                    id: sug
                    required property var modelData
                    width: csCol.width
                    height: 32
                    radius: Ui.shape(8)
                    color: sugArea.containsMouse ? Theme.frameBg : "transparent"
                    Row {
                        anchors.left: parent.left
                        anchors.leftMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 8
                        Text {
                            text: sug.modelData.name
                            color: Theme.cream
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                            font.weight: Font.Medium
                        }
                        ReglagesNote {
                            text: [sug.modelData.admin1, sug.modelData.country].filter(function (x) { return x; }).join(", ")
                        }
                    }
                    MouseArea {
                        id: sugArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: cs.choose(sug.modelData)
                    }
                }
            }
        }
    }
}
