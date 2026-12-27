pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import "../Singletons"
import "../components"

/**
 * Page Météo, au dessin de Super+Y : le temps qu'il fait dans une grande case, puis dans de petites les mesures, les prochaines
 * heures, les prochains jours (repliés à chaque ouverture) et les villes suivies (Réglages › Météo). Prévisions Open-Meteo servies
 * par Weather, pluie par RainAlert. Un clic sur la ville met la recherche à la place des prévisions.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13

    implicitWidth: 360 * s
    implicitHeight: content.implicitHeight

    ameForm: "off"

    readonly property real gap: 8 * s
    readonly property real tight: 6 * s

    /** Menu dépliant « Prochains jours ». */
    property bool daysOpen: false
    /** Recherche d'une ville en cours, et proposition choisie au clavier ou à la souris. */
    property bool editing: false
    property int selIndex: 0
    onOpenChanged: if (!open) { daysOpen = false; stopEditing(); }

    readonly property var hours: Weather.hourly.slice(0, Flags.weatherHours)
    /** Villes suivies : relevé de RainAlert, sans la ville principale. */
    readonly property var followed: RainAlert.cities.filter(function (c) { return !c.main; })
    /** Pluie en cours ou imminente dans la ville affichée. */
    readonly property var wet: RainAlert.cities.find(function (c) { return c.main && (c.level > 0 || c.soon > 0); }) || null

    /** Clic sur une ville suivie : elle devient la ville de la météo, l'ancienne rejoint la liste. */
    function followSwap(name) {
        var l = [];
        try { l = JSON.parse(Flags.rainCities || "[]"); } catch (e) {}
        var i = l.findIndex(function (x) { return x.name === name; });
        if (i < 0) return;
        var c = l[i];
        l.splice(i, 1);
        if (Weather.located && Weather.city)
            l.splice(i, 0, { name: Weather.city, lat: Weather.lat, lon: Weather.lon });
        Flags.rainCities = JSON.stringify(l);
        Weather.setLocation(c.name, c.lat, c.lon);
    }

    function startEditing() {
        cityField.text = Flags.weatherCity;
        root.editing = true;
        cityField.forceActiveFocus();
        cityField.selectAll();
    }
    function stopEditing() {
        root.editing = false;
        root.selIndex = 0;
        Weather.clearSuggestions();
    }
    function pickCity(i) {
        const c = Weather.suggestions[i];
        if (!c) return;
        Weather.setLocation(c.name, c.lat, c.lon);
        root.stopEditing();
    }

    /** Case d'une heure ou d'un jour. La ligne de pluie garde sa place même vide : les degrés restent alignés d'une case à l'autre. */
    component Moment: Case {
        id: moment
        property string when: ""
        property string glyph: "cloud"
        property string temp: ""
        property string low: ""
        property int rain: 0
        property bool rainLine: false

        radius: 14 * s
        height: lines.implicitHeight + 20 * s

        Column {
            id: lines
            anchors.centerIn: parent
            spacing: 5 * moment.s

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: moment.when
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * moment.s
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
            GlyphIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 18 * moment.s
                height: 18 * moment.s
                name: moment.glyph
                color: Theme.cream
                stroke: 1.7
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: moment.temp
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 13 * moment.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
            Text {
                visible: moment.low.length > 0
                anchors.horizontalCenter: parent.horizontalCenter
                text: moment.low
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10.5 * moment.s
                font.weight: Font.Medium
                font.features: { "tnum": 1 }
            }
            Text {
                visible: moment.rainLine
                opacity: moment.rain >= 10 ? 1 : 0
                anchors.horizontalCenter: parent.horizontalCenter
                text: moment.rain + " %"
                color: Theme.vermLit
                font.family: Theme.font
                font.pixelSize: 9.5 * moment.s
                font.weight: Font.DemiBold
                font.features: { "tnum": 1 }
            }
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: root.gap

        PageHead {
            s: root.s
            title: root.editing ? "CHOISIR UNE VILLE" : "MÉTÉO"
            action: root.editing ? "Annuler" : (Weather.city.length ? Weather.city : "Choisir une ville")
            onActed: root.editing ? root.stopEditing() : root.startEditing()

            PageRefresh {
                id: refresh
                visible: !root.editing
                s: root.s
                busy: Weather.fetching
                onClicked: Weather.fetchWeather()

                Tooltip {
                    s: root.s
                    placement: "below"
                    title: Weather.fetching ? "Actualisation…" : "Actualiser"
                    desc: Weather.lastFetchMs > 0 ? ("Mis à jour " + Weather.updatedLabel()) : ""
                    show: refresh.hot
                }
            }
        }

        // ── Recherche d'une ville
        Column {
            visible: root.editing
            width: parent.width
            spacing: root.tight

            Case {
                s: root.s
                width: parent.width
                height: 38 * root.s
                radius: 14 * root.s

                TextField {
                    id: cityField
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 14 * root.s
                    anchors.rightMargin: 14 * root.s
                    anchors.verticalCenter: parent.verticalCenter
                    background: null
                    padding: 0
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 12.5 * root.s
                    selectByMouse: true
                    selectionColor: Theme.verm
                    onTextChanged: if (root.editing) { root.selIndex = 0; Weather.searchCity(text); }
                    onAccepted: {
                        if (Weather.suggestions.length > 0) {
                            root.pickCity(root.selIndex);
                        } else {
                            Flags.weatherCity = text.trim();
                            root.stopEditing();
                        }
                    }
                    Keys.onUpPressed: root.selIndex = Math.max(0, root.selIndex - 1)
                    Keys.onDownPressed: root.selIndex = Math.min(Weather.suggestions.length - 1, root.selIndex + 1)
                    Keys.onEscapePressed: root.stopEditing()
                    onActiveFocusChanged: if (!activeFocus) root.stopEditing()
                }
            }

            Repeater {
                model: Weather.suggestions

                delegate: Case {
                    id: found
                    required property int index
                    required property var modelData
                    s: root.s
                    width: parent.width
                    height: 42 * root.s
                    radius: 14 * root.s
                    lit: root.selIndex === found.index
                    clickable: true
                    onMoved: root.selIndex = found.index
                    onClicked: root.pickCity(found.index)

                    Column {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 14 * root.s
                        anchors.rightMargin: 14 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1 * root.s

                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: found.modelData.name
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 11.5 * root.s
                            font.weight: Font.DemiBold
                        }
                        Text {
                            width: parent.width
                            visible: text.length > 0
                            elide: Text.ElideRight
                            text: [found.modelData.admin1, found.modelData.country].filter(function (x) { return x && x.length; }).join(", ")
                            color: found.lit ? Theme.cream : Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 10 * root.s
                            font.weight: Font.Medium
                        }
                    }
                }
            }
        }

        // ── Prévisions
        Case {
            visible: !root.editing
            s: root.s
            width: parent.width
            height: 72 * root.s

            WeatherIcon {
                id: nowIcon
                visible: Weather.ready
                anchors.left: parent.left
                anchors.leftMargin: 16 * root.s
                anchors.verticalCenter: parent.verticalCenter
                width: 32 * root.s
                height: 32 * root.s
                name: Weather.glyphFor(Weather.codeNow, Weather.isDay)
                color: Theme.vermLit
                stroke: 1.6
            }
            Text {
                visible: Weather.ready
                anchors.left: nowIcon.right
                anchors.leftMargin: 12 * root.s
                anchors.verticalCenter: parent.verticalCenter
                text: Weather.tempText(Weather.tempNow)
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 36 * root.s
                font.weight: Font.DemiBold
                font.letterSpacing: -0.5 * root.s
                font.features: { "tnum": 1 }
            }
            Column {
                visible: Weather.ready
                anchors.right: parent.right
                anchors.rightMargin: 16 * root.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * root.s

                Text {
                    anchors.right: parent.right
                    text: root.wet && root.wet.level > 0 ? root.wet.label : Weather.labelFor(Weather.codeNow)
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 13 * root.s
                    font.weight: Font.DemiBold
                }
                Text {
                    anchors.right: parent.right
                    visible: text.length > 0
                    text: !root.wet ? ""
                        : root.wet.level > 0 ? RainAlert.fmt(root.wet.mmh)
                        : "pluie dans " + root.wet.soon + " min · " + RainAlert.fmt(root.wet.soonMmh)
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.Medium
                    font.features: { "tnum": 1 }
                }
            }
            Text {
                visible: !Weather.ready
                anchors.centerIn: parent
                text: Weather.fetchFailed ? "Connexion impossible" : "En attente des prévisions…"
                color: Weather.fetchFailed ? Theme.stateBad : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                font.weight: Font.Medium
            }
        }

        Text {
            visible: !root.editing && Weather.ready && Weather.fetchFailed
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: "Connexion impossible" + (Weather.lastFetchMs > 0 ? " · relevé " + Weather.updatedLabel() : "")
            color: Theme.stateBad
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: Font.Medium
        }

        Row {
            id: measures
            readonly property int count: (Flags.weatherShowFeelsLike ? 1 : 0) + (Flags.weatherShowHumidity ? 1 : 0) + (Flags.weatherShowWind ? 1 : 0)
            readonly property real tileW: (content.width - (count - 1) * spacing) / Math.max(1, count)
            visible: !root.editing && Weather.ready && count > 0
            spacing: root.gap

            CaseMesure {
                visible: Flags.weatherShowFeelsLike
                s: root.s
                width: measures.tileW
                value: Weather.tempText(Weather.apparentNow)
                label: "Ressenti"
            }
            CaseMesure {
                visible: Flags.weatherShowHumidity
                s: root.s
                width: measures.tileW
                value: Weather.humidity + " %"
                label: "Humidité"
            }
            CaseMesure {
                visible: Flags.weatherShowWind
                s: root.s
                width: measures.tileW
                value: Weather.windText(Weather.windNow)
                label: "Vent"
            }
        }

        Column {
            visible: !root.editing && Weather.ready && root.hours.length > 0
            width: parent.width
            topPadding: 6 * root.s
            spacing: root.gap

            PageHead { s: root.s; title: "PROCHAINES HEURES" }

            Grid {
                id: hourGrid
                readonly property bool rainLine: root.hours.some(function (h) { return h.rain >= 10; })
                columns: 6
                spacing: root.tight

                Repeater {
                    model: root.hours

                    delegate: Moment {
                        required property var modelData
                        s: root.s
                        width: (content.width - 5 * root.tight) / 6
                        when: parseInt(modelData.hour) + " h"
                        glyph: Weather.glyphFor(modelData.code, modelData.isDay !== false)
                        temp: Weather.tempText(modelData.temp)
                        rain: modelData.rain
                        rainLine: hourGrid.rainLine
                    }
                }
            }
        }

        Column {
            visible: !root.editing && Weather.ready && Weather.daily.length > 0
            width: parent.width
            topPadding: 6 * root.s
            spacing: root.gap

            PageHead {
                id: daysHead
                s: root.s
                title: "PROCHAINS JOURS"

                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 13 * root.s
                    height: 13 * root.s
                    name: "chevron-down"
                    color: daysArea.containsMouse ? Theme.cream : Theme.subtle
                    stroke: 1.9
                    rotation: root.daysOpen ? 180 : 0
                    Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                }
                MouseArea {
                    id: daysArea
                    parent: daysHead
                    anchors.fill: parent
                    anchors.margins: -4 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.daysOpen = !root.daysOpen
                }
            }

            Row {
                id: dayRow
                visible: root.daysOpen
                readonly property var days: root.daysOpen ? Weather.daily.slice(0, 5) : []
                readonly property bool rainLine: days.some(function (d) { return d.rain >= 10; })
                spacing: root.tight

                Repeater {
                    model: dayRow.days

                    delegate: Moment {
                        required property var modelData
                        s: root.s
                        width: (content.width - (dayRow.days.length - 1) * root.tight) / dayRow.days.length
                        when: modelData.day
                        glyph: Weather.glyphFor(modelData.code, true)
                        temp: Weather.tempText(modelData.tempMax)
                        low: Weather.tempText(modelData.tempMin)
                        rain: modelData.rain
                        rainLine: dayRow.rainLine
                    }
                }
            }
        }

        Column {
            visible: !root.editing && Weather.ready && root.followed.length > 0
            width: parent.width
            topPadding: 6 * root.s
            spacing: root.gap

            PageHead { s: root.s; title: "VILLES SUIVIES" }

            Grid {
                id: cityGrid
                columns: 2
                spacing: root.tight

                Repeater {
                    model: root.followed

                    delegate: Case {
                        id: town
                        required property var modelData
                        s: root.s
                        width: root.followed.length === 1 ? content.width : (content.width - root.tight) / 2
                        height: 48 * root.s
                        clickable: true
                        onClicked: root.followSwap(town.modelData.name)

                        WeatherIcon {
                            id: townIcon
                            anchors.left: parent.left
                            anchors.leftMargin: 12 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            width: 18 * root.s
                            height: 18 * root.s
                            name: Weather.glyphFor(town.modelData.code, town.modelData.isDay)
                            color: town.modelData.level > 0 ? Theme.vermLit : Theme.cream
                            stroke: 1.7
                        }
                        Column {
                            anchors.left: townIcon.right
                            anchors.leftMargin: 10 * root.s
                            anchors.right: townTemp.left
                            anchors.rightMargin: 6 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 1 * root.s

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: town.modelData.name
                                color: Theme.cream
                                font.family: Theme.font
                                font.pixelSize: 11 * root.s
                                font.weight: Font.DemiBold
                            }
                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                text: town.modelData.level > 0 ? town.modelData.label
                                    : town.modelData.soon > 0 ? "Pluie dans " + town.modelData.soon + " min"
                                    : Weather.labelFor(town.modelData.code)
                                color: Theme.subtle
                                font.family: Theme.font
                                font.pixelSize: 10 * root.s
                                font.weight: Font.Medium
                            }
                        }
                        Text {
                            id: townTemp
                            anchors.right: parent.right
                            anchors.rightMargin: 12 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            text: town.modelData.temp === null ? "–" : Weather.tempText(town.modelData.temp)
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 13 * root.s
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }
        }
    }
}
