pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import "../Singletons"
import "../components"

/**
 * 天 WEATHER surface: a live read-out of the Open-Meteo forecast already served
 * by the Weather singleton, so no extra dependency or network hops are added
 * here. Current conditions lead (hero glyph, temperature, humidity), then the
 * next few hours as a slider-free grid and a five-day daily forecast beneath a
 * hairline. Delegate data is read through `required property var modelData` and
 * column widths are derived from the container, so nothing reads undefined and
 * nothing escapes the pill. Before the first fetch lands only the header and a
 * dim waiting hint are shown.
 */
PillSurface {
    id: root

    mTop: 16
    mLeft: 19
    mRight: 19
    mBottom: 16

    implicitWidth: 272 * s
    implicitHeight: content.implicitHeight

    ameForm: "off"

    /** Menu dépliant « Prochains jours » : replié à chaque ouverture de la carte. */
    property bool daysOpen: false
    onOpenChanged: if (!open) daysOpen = false

    /** Villes suivies (Réglages › Météo) : relevé de RainAlert, sans la ville principale. */
    readonly property var followed: RainAlert.cities.filter(function (c) { return !c.main; })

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

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 0

        Item {
            id: header
            width: parent.width
            height: 22 * root.s

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8 * root.s

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "METEO"
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * root.s
                    font.weight: Font.DemiBold
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.6 * root.s
                }
            }

            Item {
                id: refreshBtn
                anchors.right: cityBox.left
                anchors.rightMargin: 8 * root.s
                anchors.verticalCenter: parent.verticalCenter
                width: 14 * root.s
                height: 14 * root.s

                GlyphIcon {
                    id: refreshGlyph
                    anchors.fill: parent
                    name: "refresh"
                    color: Weather.fetching ? Theme.flameGlow : (refreshArea.containsMouse ? Theme.cream : Theme.iconDim)
                    stroke: 1.9

                    RotationAnimator {
                        target: refreshGlyph
                        running: Weather.fetching
                        from: 0
                        to: 360
                        duration: Motion.ms(900)
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) refreshGlyph.rotation = 0
                    }
                }

                Tooltip {
                    s: root.s
                    placement: "below"
                    title: Weather.fetching ? "Actualisation…" : "Actualiser"
                    desc: Weather.lastFetchMs > 0 ? ("Mis a jour " + Weather.updatedLabel()) : ""
                    show: refreshArea.containsMouse
                }

                MouseArea {
                    id: refreshArea
                    anchors.fill: parent
                    anchors.margins: -6 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Weather.fetchWeather()
                }
            }

            Item {
                id: cityBox
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(cityText.implicitWidth, cityField.implicitWidth) + 4
                height: 14 * root.s

                property bool editing: false
                property int selIndex: 0

                function closeEditing() {
                    cityBox.editing = false;
                    cityBox.selIndex = 0;
                    Weather.clearSuggestions();
                }

                function pickSuggestion(i) {
                    var s = Weather.suggestions[i];
                    if (!s) return;
                    Weather.setLocation(s.name, s.lat, s.lon);
                    cityBox.closeEditing();
                }

                Text {
                    id: cityText
                    visible: !cityBox.editing
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: Weather.city.length ? Weather.city : "definir ville"
                    color: cityArea.containsMouse ? Theme.subtle : Theme.dim
                    font.family: Theme.font
                    font.pixelSize: 9.5 * root.s
                    font.weight: Font.DemiBold
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 0.8 * root.s
                    elide: Text.ElideRight
                }
                MouseArea {
                    id: cityArea
                    visible: !cityBox.editing
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        cityField.text = Flags.weatherCity;
                        cityBox.editing = true;
                        cityField.forceActiveFocus();
                        cityField.selectAll();
                    }
                }
                TextField {
                    id: cityField
                    visible: cityBox.editing
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(cityText.implicitWidth, 96 * root.s)
                    background: null
                    padding: 0
                    horizontalAlignment: TextInput.AlignRight
                    verticalAlignment: TextInput.AlignVCenter
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 9.5 * root.s
                    font.weight: Font.DemiBold
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 0.8 * root.s
                    placeholderText: "ville"
                    placeholderTextColor: Theme.faint
                    selectByMouse: true
                    selectionColor: Theme.verm
                    onTextChanged: if (cityBox.editing) { cityBox.selIndex = 0; Weather.searchCity(text); }
                    onAccepted: {
                        if (Weather.suggestions.length > 0) {
                            cityBox.pickSuggestion(cityBox.selIndex);
                        } else {
                            Flags.weatherCity = text.trim();
                            cityBox.closeEditing();
                        }
                    }
                    Keys.onUpPressed: cityBox.selIndex = Math.max(0, cityBox.selIndex - 1)
                    Keys.onDownPressed: cityBox.selIndex = Math.min(Weather.suggestions.length - 1, cityBox.selIndex + 1)
                    Keys.onEscapePressed: cityBox.closeEditing()
                    onActiveFocusChanged: if (!activeFocus) cityBox.closeEditing()
                }

                Item {
                    id: citySuggest
                    visible: cityBox.editing && Weather.suggestions.length > 0
                    z: 60
                    anchors.top: cityBox.bottom
                    anchors.topMargin: 6 * root.s
                    anchors.right: parent.right
                    width: card.width
                    height: card.height

                    Rectangle {
                        anchors.fill: card
                        radius: card.radius
                        color: Theme.cardBot
                        visible: citySuggest.visible
                        layer.enabled: true
                        layer.effect: MultiEffect {
                            shadowEnabled: true
                            shadowColor: Theme.shadow
                            shadowBlur: 0.6
                            shadowVerticalOffset: 4 * root.s
                        }
                    }

                    Rectangle {
                        id: card
                        anchors.top: parent.top
                        anchors.right: parent.right
                        width: 190 * root.s
                        height: Weather.suggestions.length * (26 * root.s) + 4 * root.s
                        radius: 8 * root.s
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Ui.flat ? (Theme.cardTop) : (Theme.cardTop) }
                            GradientStop { position: 1.0; color: Ui.flat ? (Theme.cardTop) : (Theme.cardBot) }
                        }
                        border.width: 1
                        border.color: Theme.frameBorder

                        Column {
                            anchors.fill: parent
                            anchors.margins: 2 * root.s
                            spacing: 0

                            Repeater {
                                model: Weather.suggestions

                                delegate: Rectangle {
                                    id: sugRow
                                    required property int index
                                    required property var modelData

                                    width: parent.width
                                    height: 26 * root.s
                                    radius: 8 * root.s
                                    color: sugRow.index === cityBox.selIndex ? Qt.alpha(Theme.cream, 0.10) : "transparent"

                                    Column {
                                        anchors.left: parent.left
                                        anchors.leftMargin: 8 * root.s
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - 16 * root.s
                                        spacing: 1 * root.s

                                        Text {
                                            width: parent.width
                                            text: sugRow.modelData.name
                                            color: Theme.cream
                                            font.family: Theme.font
                                            font.pixelSize: 10.5 * root.s
                                            font.weight: sugRow.index === cityBox.selIndex ? Font.Bold : Font.DemiBold
                                            elide: Text.ElideRight
                                        }
                                        Text {
                                            width: parent.width
                                            visible: text.length > 0
                                            text: [sugRow.modelData.admin1, sugRow.modelData.country].filter(function(x) { return x && x.length; }).join(", ")
                                            color: Qt.alpha(Theme.cream, 0.55)
                                            font.family: Theme.font
                                            font.pixelSize: 8.5 * root.s
                                            font.weight: Font.Medium
                                            elide: Text.ElideRight
                                        }
                                    }

                                    HoverHandler {
                                        onHoveredChanged: if (hovered) cityBox.selIndex = sugRow.index
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: cityBox.pickSuggestion(sugRow.index)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        Column {
            width: parent.width
            topPadding: 15 * root.s
            spacing: 13 * root.s
            visible: Weather.ready

            Row {
                width: parent.width
                spacing: 14 * root.s

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 1 * root.s

                    Text {
                        text: Weather.tempText(Weather.tempNow)
                        color: Weather.codeNow >= 95 ? Theme.vermLit : Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 42 * root.s
                        font.weight: Font.Bold
                        font.letterSpacing: -1 * root.s
                        font.features: { "tnum": 1 }
                    }
                    Text {
                        visible: Flags.weatherShowFeelsLike && Weather.apparentNow !== Weather.tempNow
                        text: "Ressenti " + Weather.tempText(Weather.apparentNow)
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 9.5 * root.s
                        font.weight: Font.Medium
                        font.features: { "tnum": 1 }
                    }
                }

                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 4 * root.s

                    Row {
                        spacing: 7 * root.s
                        WeatherIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 22 * root.s
                            height: 22 * root.s
                            name: Weather.glyphFor(Weather.codeNow, Weather.isDay)
                            color: Theme.flameGlow
                            stroke: 1.7
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.labelFor(Weather.codeNow)
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 13 * root.s
                            font.weight: Font.DemiBold
                        }
                    }

                    Row {
                        spacing: 12 * root.s

                        Row {
                            visible: Flags.weatherShowHumidity
                            spacing: 5 * root.s
                            GlyphIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 11 * root.s
                                height: 11 * root.s
                                name: "droplet"
                                color: Theme.subtle
                                stroke: 1.6
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Weather.humidity + "%"
                                color: Theme.subtle
                                font.family: Theme.font
                                font.pixelSize: 10 * root.s
                                font.weight: Font.Medium
                                font.features: { "tnum": 1 }
                            }
                        }

                        Row {
                            visible: Flags.weatherShowWind
                            spacing: 5 * root.s
                            GlyphIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 11 * root.s
                                height: 11 * root.s
                                name: "wind"
                                color: Theme.subtle
                                stroke: 1.6
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Weather.windText(Weather.windNow)
                                color: Theme.subtle
                                font.family: Theme.font
                                font.pixelSize: 10 * root.s
                                font.weight: Font.Medium
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                }
            }

            Text {
                visible: Weather.fetchFailed
                width: parent.width
                text: "Connexion impossible · " + (Weather.lastFetchMs > 0 ? ("dernieres donnees " + Weather.updatedLabel()) : "aucune donnee")
                color: Theme.vermLit
                font.family: Theme.font
                font.pixelSize: 9.5 * root.s
                wrapMode: Text.Wrap
            }

            // Pluie en cours ou imminente dans la ville et les villes surveillées (RainAlert).
            Column {
                id: rainCol
                readonly property var wet: RainAlert.cities.filter(function (c) { return c.main && (c.level > 0 || c.soon > 0); })
                visible: rainCol.wet.length > 0
                width: parent.width
                spacing: 3 * root.s

                Repeater {
                    model: rainCol.wet
                    Row {
                        id: rainRow
                        required property var modelData
                        spacing: 6 * root.s
                        GlyphIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 11 * root.s
                            height: 11 * root.s
                            name: "cloud-rain"
                            color: rainRow.modelData.level >= 3 ? Theme.vermLit : Theme.flameGlow
                            stroke: 1.7
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: rainRow.modelData.name + " · " + (rainRow.modelData.level > 0
                                ? rainRow.modelData.label + " · " + RainAlert.fmt(rainRow.modelData.mmh)
                                : "pluie dans ~" + rainRow.modelData.soon + " min · " + RainAlert.fmt(rainRow.modelData.soonMmh))
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 10 * root.s
                            font.weight: Font.Medium
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Ui.flat ? "transparent" : Theme.hair
            }

            Column {
                width: parent.width
                spacing: 7 * root.s

                Text {
                    text: "PROCHAINES HEURES"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 8.5 * root.s
                    font.weight: Font.DemiBold
                    font.capitalization: Font.AllUppercase
                    font.letterSpacing: 1.2 * root.s
                }

                Repeater {
                    model: Weather.hourly.slice(0, Flags.weatherHours)

                    Row {
                        id: hourRow
                        required property var modelData
                        width: parent.width
                        height: 24 * root.s
                        spacing: 8 * root.s

                        Text {
                            width: 34 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            text: hourRow.modelData.hour + "h"
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 9.5 * root.s
                            font.weight: Font.Medium
                            font.features: { "tnum": 1 }
                        }
                        GlyphIcon {
                            width: 16 * root.s
                            height: 16 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            name: Weather.glyphFor(hourRow.modelData.code, true)
                            color: Theme.iconDim
                            stroke: 1.7
                        }
                        Text {
                            width: parent.width - 34 * root.s - 16 * root.s - 34 * root.s - 40 * root.s - 32 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.labelFor(hourRow.modelData.code)
                            color: Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 9.5 * root.s
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                        }
                        Text {
                            width: 34 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            visible: hourRow.modelData.rain >= 10
                            text: hourRow.modelData.rain + "%"
                            color: Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 9 * root.s
                            font.weight: Font.Medium
                            font.features: { "tnum": 1 }
                        }
                        Text {
                            width: 40 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            text: Weather.tempText(hourRow.modelData.temp)
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 11 * root.s
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Ui.flat ? "transparent" : Theme.hair
            }

            Column {
                width: parent.width
                spacing: 6 * root.s

                Item {
                    width: parent.width
                    height: 20 * root.s

                    Rectangle {
                        anchors.fill: parent
                        anchors.leftMargin: -6 * root.s
                        anchors.rightMargin: -6 * root.s
                        radius: 8 * root.s
                        color: daysArea.containsMouse ? Theme.frameBg : "transparent"
                    }
                    Text {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        text: "PROCHAINS JOURS"
                        color: daysArea.containsMouse ? Theme.subtle : Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 8.5 * root.s
                        font.weight: Font.DemiBold
                        font.letterSpacing: 1.2 * root.s
                    }
                    GlyphIcon {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 13 * root.s
                        height: 13 * root.s
                        name: "chevron-down"
                        color: daysArea.containsMouse ? Theme.cream : Theme.iconDim
                        stroke: 1.9
                        rotation: root.daysOpen ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
                    }
                    MouseArea {
                        id: daysArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.daysOpen = !root.daysOpen
                    }
                }

                Repeater {
                    model: root.daysOpen ? Weather.daily : []

                    Row {
                        id: dayRow
                        required property var modelData
                        width: parent.width
                        height: 26 * root.s
                        spacing: 6 * root.s

                        Text {
                            width: 40 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            text: dayRow.modelData.day
                            color: Theme.dim
                            font.family: Theme.font
                            font.pixelSize: 10.5 * root.s
                            font.weight: Font.Medium
                            font.capitalization: Font.AllUppercase
                        }
                        GlyphIcon {
                            width: 16 * root.s
                            height: 16 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            name: Weather.glyphFor(dayRow.modelData.code, true)
                            color: Theme.iconDim
                            stroke: 1.7
                        }
                        Text {
                            width: parent.width - 40 * root.s - 16 * root.s - 34 * root.s - 66 * root.s - 24 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            text: Weather.labelFor(dayRow.modelData.code)
                            color: Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 10 * root.s
                            font.weight: Font.Medium
                            elide: Text.ElideRight
                            maximumLineCount: 1
                        }
                        Text {
                            width: 34 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignRight
                            visible: dayRow.modelData.rain >= 10
                            text: dayRow.modelData.rain + "%"
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 9.5 * root.s
                            font.weight: Font.Medium
                            font.features: { "tnum": 1 }
                        }
                        Row {
                            width: 66 * root.s
                            anchors.verticalCenter: parent.verticalCenter
                            layoutDirection: Qt.RightToLeft
                            spacing: 5 * root.s

                            Text {
                                width: 28 * root.s
                                horizontalAlignment: Text.AlignRight
                                anchors.verticalCenter: parent.verticalCenter
                                text: Weather.tempText(dayRow.modelData.tempMax)
                                color: Theme.cream
                                font.family: Theme.font
                                font.pixelSize: 11.5 * root.s
                                font.weight: Font.DemiBold
                                font.features: { "tnum": 1 }
                            }
                            Text {
                                width: 24 * root.s
                                horizontalAlignment: Text.AlignRight
                                anchors.verticalCenter: parent.verticalCenter
                                text: Weather.tempText(dayRow.modelData.tempMin)
                                color: Theme.faint
                                font.family: Theme.font
                                font.pixelSize: 10.5 * root.s
                                font.weight: Font.Medium
                                font.features: { "tnum": 1 }
                            }
                        }
                    }
                }
            }

            Rectangle {
                visible: root.followed.length > 0
                width: parent.width
                height: 1
                color: Ui.flat ? "transparent" : Theme.hair
            }

            // Villes suivies : icône, état (avec la pluie), température ; clic = ville principale.
            Column {
                visible: root.followed.length > 0
                width: parent.width
                spacing: 4 * root.s

                Text {
                    text: "VILLES SUIVIES"
                    color: Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 8.5 * root.s
                    font.weight: Font.DemiBold
                    font.letterSpacing: 1.2 * root.s
                }

                Repeater {
                    model: root.followed

                    Item {
                        id: cityRow
                        required property var modelData
                        width: parent.width
                        height: 26 * root.s

                        Rectangle {
                            anchors.fill: parent
                            anchors.leftMargin: -6 * root.s
                            anchors.rightMargin: -6 * root.s
                            radius: 8 * root.s
                            color: cityArea2.containsMouse ? Theme.frameBg : "transparent"
                        }
                        Row {
                            anchors.left: parent.left
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 8 * root.s
                            WeatherIcon {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 16 * root.s
                                height: 16 * root.s
                                name: Weather.glyphFor(cityRow.modelData.code, cityRow.modelData.isDay)
                                color: cityRow.modelData.level >= 3 ? Theme.vermLit : Theme.iconDim
                                stroke: 1.7
                            }
                            Column {
                                anchors.verticalCenter: parent.verticalCenter
                                Text {
                                    text: cityRow.modelData.name
                                    color: Theme.cream
                                    font.family: Theme.font
                                    font.pixelSize: 10.5 * root.s
                                    font.weight: Font.DemiBold
                                }
                                Text {
                                    text: cityRow.modelData.level > 0 ? cityRow.modelData.label + " · " + RainAlert.fmt(cityRow.modelData.mmh)
                                        : cityRow.modelData.soon > 0 ? "Pluie dans ~" + cityRow.modelData.soon + " min"
                                        : Weather.labelFor(cityRow.modelData.code)
                                    color: cityRow.modelData.level > 0 ? Theme.flameGlow : Theme.faint
                                    font.family: Theme.font
                                    font.pixelSize: 9 * root.s
                                }
                            }
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            text: cityRow.modelData.temp === null ? "–" : Weather.tempText(cityRow.modelData.temp)
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 12 * root.s
                            font.weight: Font.DemiBold
                            font.features: { "tnum": 1 }
                        }
                        MouseArea {
                            id: cityArea2
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.followSwap(cityRow.modelData.name)
                        }
                    }
                }
            }
        }

        Column {
            width: parent.width
            topPadding: 15 * root.s
            spacing: 5 * root.s
            visible: !Weather.ready

            Text {
                width: parent.width
                text: Weather.city.length ? Weather.city : "Meteo"
                color: Theme.dim
                font.family: Theme.font
                font.pixelSize: 14 * root.s
                font.weight: Font.DemiBold
            }
            Text {
                width: parent.width
                text: Weather.fetchFailed ? "Connexion impossible" : "En attente des previsions…"
                color: Weather.fetchFailed ? Theme.vermLit : Theme.faint
                font.family: Theme.font
                font.pixelSize: 10.5 * root.s
            }
        }
    }
}
