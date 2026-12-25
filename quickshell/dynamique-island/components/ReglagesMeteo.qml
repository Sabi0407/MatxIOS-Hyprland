pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Page « Météo » de la fenêtre Réglages, en deux onglets (les effets à l'écran
 * — pluie, neige, brouillard, orage, averses de saison — ont été supprimés le 22/12/2026) :
 *  - Ville et alertes : ville de la météo, villes surveillées, notifications ;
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
