pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../Singletons"
import "../components"

/**
 * Surface calendrier : la grille du mois, et à droite le détail du jour choisi.
 *
 * La grille a l'en-tête (mois, année, flèches), la rangée des jours de la semaine et les cases du mois, sur
 * exactement le nombre de lignes nécessaire. Aujourd'hui garde son cadre, l'anneau Ame marque le jour choisi.
 * Un petit point sous le chiffre signale un événement, le chiffre prend la teinte d'accent un jour férié,
 * et une bande douce relie les jours de vacances scolaires (zone Flags.schoolZone, voir Holidays.qml).
 * Sous la grille : les comptes à rebours (examens, rendus).
 *
 * Choisir un jour ouvre à droite sa date, le férié ou les vacances, ses événements (Proton en lecture seule, les
 * rappels locaux ont une croix pour être supprimés) et « Ajouter dans Proton ». implicitWidth additionne les
 * panneaux visibles : la pilule s'élargit à l'ouverture du détail. La date affichée revient à aujourd'hui à
 * chaque ouverture.
 */
PillSurface {
    id: root

    mTop: 16
    mLeft: 18
    mRight: 18
    mBottom: 16

    readonly property var loc: Qt.locale("fr_FR")

    readonly property date today: sysClock.date
    property int viewYear: today.getFullYear()
    property int viewMonth: today.getMonth()

    readonly property int offset: firstWeekdayOffset(viewYear, viewMonth)
    readonly property int monthLen: daysInMonth(viewYear, viewMonth)
    readonly property int rows: Math.ceil((offset + monthLen) / 7)

    readonly property real cellH: 24 * s
    readonly property real rowGap: 2 * s

    readonly property real gridW: 282 * s
    readonly property real editorW: 196 * s
    readonly property real gutter: 16 * s

    readonly property bool editorShown: selectedDate.length > 0

    /** Jour choisi (« AAAA-MM-JJ », vide = aucun) : ouvre le détail à droite. */
    property string selectedDate: ""

    /** « sam. 5 déc. » (avec le jour de la semaine) ou « 5 déc. ». */
    function fmtDay(key, dow) {
        var p = key.split("-");
        var d = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]));
        return loc.toString(d, dow ? "ddd d MMM" : "d MMM");
    }

    /** « 22–25 déc. » dans un même mois, « 29 déc. – 2 janv. » à cheval sur deux. */
    function fmtSpan(loKey, hiKey) {
        var lp = loKey.split("-");
        var hp = hiKey.split("-");
        if (lp[0] === hp[0] && lp[1] === hp[1]) {
            var d = new Date(Number(lp[0]), Number(lp[1]) - 1, Number(lp[2]));
            return Number(lp[2]) + "–" + Number(hp[2]) + " " + loc.toString(d, "MMM");
        }
        return fmtDay(loKey, false) + " – " + fmtDay(hiKey, false);
    }

    /** Un élément par jour du mois affiché : {ev: événement ?, ferie: nom, vac: vacances ?}. Calculé une fois par mois (et à chaque
     *  synchro) au lieu d'une recherche par case ; les cases n'ont plus qu'à lire. */
    readonly property var monthInfo: {
        var out = [];
        for (var d = 1; d <= monthLen; d++) {
            var k = dateKey(d);
            out.push({ ev: Events.hasEvents(k), ferie: Holidays.ferie(k), vac: Holidays.vacation(k) !== "" });
        }
        return out;
    }
    function infoAt(day) { return monthInfo[day - 1] || null; }
    function vacAt(day) { var i = monthInfo[day - 1]; return i ? i.vac : false; }

    /** Comptes à rebours (examens, rendus : Agenda.countdowns) sous la grille. */
    readonly property real countdownH: Agenda.countdowns.length > 0 ? (10 + Agenda.countdowns.length * 16) * s : 0
    readonly property real gridHeight: grid.y + rows * cellH + (rows - 1) * rowGap + countdownH

    /** Le détail ajoute sa colonne et une gouttière de séparation seulement quand il est visible. */
    implicitWidth: gridW + (editorShown ? editorW + gutter : 0)

    implicitHeight: editorShown ? Math.max(gridHeight, edCol.implicitHeight) : gridHeight

    readonly property bool todayVisible: viewMonth === today.getMonth()
        && viewYear === today.getFullYear()

    /**
     * Ame est le curseur : il entoure le jour choisi, ou aujourd'hui quand le mois affiché le contient et que rien n'est
     * choisi. Sur un autre mois sans sélection, il se pose en braise sur le glyphe 暦 de l'en-tête plutôt que de flotter
     * au-dessus d'une case au hasard.
     */
    readonly property bool selectedInView: selectedDate.length > 0
        && Number(selectedDate.split("-")[1]) === viewMonth + 1
        && Number(selectedDate.split("-")[0]) === viewYear
    readonly property int focusDay: selectedInView
        ? Number(selectedDate.split("-")[2])
        : (todayVisible ? today.getDate() : 0)
    readonly property bool focused: focusDay > 0
    readonly property int focusIndex: offset + focusDay - 1
    readonly property real cellW: grid.width / 7
    readonly property real focusX: gridPane.x + grid.x + (focusIndex % 7 + 0.5) * cellW
    readonly property real focusY: gridPane.y + grid.y + (Math.floor(focusIndex / 7) + 0.5) * (cellH + rowGap) - rowGap / 2

    readonly property point soulPoint: {
        void width;
        void height;
        return monthLabel.mapToItem(root, -8 * s, monthLabel.height / 2);
    }

    ameForm: focused ? "ring" : "soul"
    amePoint: focused ? Qt.point(focusX, focusY) : soulPoint

    SystemClock {
        id: sysClock
        precision: SystemClock.Minutes
    }

    function firstWeekdayOffset(year, month) {
        var d = new Date(year, month, 1).getDay();
        return (d + 6) % 7;
    }

    function daysInMonth(year, month) {
        return new Date(year, month + 1, 0).getDate();
    }

    function isToday(day) {
        return day === today.getDate()
            && viewMonth === today.getMonth()
            && viewYear === today.getFullYear();
    }

    /** « AAAA-MM-JJ » pour un numéro de jour du mois affiché (clé à zéros devant). */
    function dateKey(day) {
        var m = viewMonth + 1;
        var mm = m < 10 ? "0" + m : "" + m;
        var dd = day < 10 ? "0" + day : "" + day;
        return viewYear + "-" + mm + "-" + dd;
    }

    function shiftMonth(delta) {
        var m = viewMonth + delta;
        var y = viewYear;
        while (m < 0) { m += 12; y -= 1; }
        while (m > 11) { m -= 12; y += 1; }
        viewMonth = m;
        viewYear = y;
        selectedDate = "";
    }

    function resetToday() {
        viewYear = today.getFullYear();
        viewMonth = today.getMonth();
        selectedDate = "";
    }

    /** Clic sur un jour : l'ouvre, ou referme le détail si c'était déjà le jour ouvert. */
    function selectDay(day) {
        var key = dateKey(day);
        selectedDate = selectedDate === key ? "" : key;
    }

    onActiveChanged: if (active) resetToday()

    Item {
        id: gridPane
        anchors.left: parent.left
        anchors.leftMargin: root.gutter / 2
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.gridW

        Item {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 24 * root.s

            Text {
                id: monthLabel
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: root.loc.standaloneMonthName(root.viewMonth, Locale.LongFormat)
                    + " " + root.viewYear
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 11 * root.s
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 1.0 * root.s
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2 * root.s

                Repeater {
                    model: [-1, 1]

                    Rectangle {
                        id: nav
                        required property int modelData
                        width: 22 * root.s
                        height: 22 * root.s
                        radius: Motion.rSmall * root.s
                        color: navArea.containsMouse ? Theme.frameBg : "transparent"
                        border.width: navArea.containsMouse ? 1 : 0
                        border.color: Theme.frameBorder

                        GlyphIcon {
                            anchors.centerIn: parent
                            width: 16 * root.s
                            height: 16 * root.s
                            name: nav.modelData < 0 ? "chevron-left" : "chevron-right"
                            color: navArea.containsMouse ? Theme.cream : Theme.iconDim
                            stroke: 1.8
                        }

                        transform: PressScale { item: nav; depth: 0.14; pressed: navArea.pressed }
                        MouseArea {
                            id: navArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.shiftMonth(nav.modelData)
                        }
                    }
                }
            }
        }

        Rectangle {
            id: divider
            anchors.top: header.bottom
            anchors.topMargin: 9 * root.s
            anchors.left: parent.left
            anchors.right: parent.right
            height: 1
            color: Ui.flat ? "transparent" : Theme.hair
        }

        Row {
            id: weekdays
            anchors.top: divider.bottom
            anchors.topMargin: 8 * root.s
            anchors.left: parent.left
            anchors.right: parent.right

            Repeater {
                model: 7

                Item {
                    id: wd
                    required property int index
                    readonly property bool weekend: index >= 5
                    width: weekdays.width / 7
                    height: 16 * root.s

                    Text {
                        anchors.centerIn: parent
                        text: root.loc.standaloneDayName((wd.index + 1) % 7, Locale.NarrowFormat)
                        color: wd.weekend ? Theme.faint : Theme.dim
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.Medium
                        font.letterSpacing: 0.5 * root.s
                    }
                }
            }
        }

        Grid {
            id: grid
            y: weekdays.y + weekdays.height + 4 * root.s
            anchors.left: parent.left
            anchors.right: parent.right
            columns: 7
            rowSpacing: root.rowGap
            columnSpacing: 0

            Repeater {
                model: root.rows * 7

                Item {
                    id: cell
                    required property int index
                    readonly property int weekday: index % 7
                    readonly property bool weekend: weekday >= 5
                    width: grid.width / 7
                    height: root.cellH

                    readonly property int dayNum: index - root.offset + 1
                    readonly property bool inMonth: dayNum >= 1 && dayNum <= root.monthLen
                    readonly property bool current: inMonth && root.isToday(dayNum)
                    readonly property var info: inMonth ? root.infoAt(dayNum) : null
                    readonly property bool hasEvent: info !== null && info.ev
                    readonly property string ferie: info !== null ? info.ferie : ""
                    readonly property bool vac: info !== null && info.vac
                    // Bande des vacances : arrondie à ses extrémités (et en bout de ligne).
                    readonly property bool vacPrev: vac && weekday > 0 && dayNum > 1 && root.vacAt(dayNum - 1)
                    readonly property bool vacNext: vac && weekday < 6 && dayNum < root.monthLen && root.vacAt(dayNum + 1)

                    Rectangle {
                        visible: cell.vac
                        anchors.verticalCenter: parent.verticalCenter
                        x: cell.vacPrev ? 0 : (parent.width - 22 * root.s) / 2
                        width: (cell.vacNext ? parent.width : (parent.width + 22 * root.s) / 2) - x
                        height: 20 * root.s
                        color: Qt.alpha(Theme.stateGood, 0.10)
                        topLeftRadius: cell.vacPrev ? 0 : height / 2
                        bottomLeftRadius: cell.vacPrev ? 0 : height / 2
                        topRightRadius: cell.vacNext ? 0 : height / 2
                        bottomRightRadius: cell.vacNext ? 0 : height / 2
                    }

                    // Cadre d'aujourd'hui, ou voile léger sous le pointeur (le jour choisi est marqué par l'anneau Ame).
                    Rectangle {
                        anchors.centerIn: parent
                        width: 24 * root.s
                        height: 24 * root.s
                        radius: Motion.rSmall * root.s
                        visible: cell.current || (cellArea.containsMouse && cell.inMonth)
                        color: cell.current ? Theme.frameBg : Qt.alpha(Theme.wash, 0.04)
                        border.width: cell.current ? 1 : 0
                        border.color: Theme.frameBorder
                    }

                    // Les jours du mois voisin restent vides : seul le mois affiché compte.
                    Text {
                        anchors.centerIn: parent
                        visible: cell.inMonth
                        text: cell.dayNum
                        color: cell.current ? Theme.todayWarm
                            : (cell.ferie !== "" ? Theme.vermLit
                                : (cell.weekend ? Theme.subtle : Theme.cream))
                        font.family: Theme.font
                        font.pixelSize: 11 * root.s
                        font.weight: cell.current || cell.ferie !== "" ? Font.DemiBold : Font.Normal
                        font.features: { "tnum": 1 }
                    }

                    // Point d'événement (aujourd'hui compris : son chiffre n'a plus de teinte propre).
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.verticalCenter
                        anchors.topMargin: 9 * root.s
                        visible: cell.hasEvent
                        width: 3 * root.s
                        height: 3 * root.s
                        radius: width / 2
                        color: Theme.flameGlow
                    }

                    MouseArea {
                        id: cellArea
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: cell.inMonth
                        cursorShape: cell.inMonth ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: if (cell.inMonth) root.selectDay(cell.dayNum)
                    }
                }
            }
        }

        Column {
            anchors.left: grid.left
            anchors.right: grid.right
            anchors.top: grid.bottom
            anchors.topMargin: 10 * root.s
            spacing: 2 * root.s
            Repeater {
                model: Agenda.countdowns
                delegate: Item {
                    id: cd
                    required property var modelData
                    width: parent.width
                    height: 14 * root.s
                    Text {
                        anchors.left: parent.left
                        anchors.right: cdWhen.left
                        anchors.rightMargin: 8 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        text: cd.modelData.text
                        elide: Text.ElideRight
                        color: Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.Medium
                    }
                    Text {
                        id: cdWhen
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        text: cd.modelData.label
                        color: cd.modelData.days <= 3 ? Theme.stateBad : Theme.vermLit
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.DemiBold
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }

        MouseArea {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: grid.bottom
            anchors.bottom: parent.bottom
            enabled: root.editorShown
            onClicked: root.selectedDate = ""
        }
    }

    Rectangle {
        id: editorSeam
        anchors.left: gridPane.right
        anchors.leftMargin: root.gutter / 2
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: 1
        color: Ui.flat ? "transparent" : Theme.hair
        visible: root.editorShown
        opacity: editor.opacity
    }

    Item {
        id: editor
        anchors.left: gridPane.right
        anchors.leftMargin: root.gutter
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        width: root.editorShown ? root.editorW : 0
        clip: true
        visible: width > 1
        opacity: root.editorShown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }

        /** Événements du jour choisi (Proton + rappels locaux), vide tant qu'aucun jour n'est choisi. */
        readonly property var dayEvents: root.selectedDate.length > 0
            ? Events.forDate(root.selectedDate) : []

        /** Un jour se lit « sam. 5 déc. ». */
        readonly property string heading: root.selectedDate.length === 0 ? "" : root.fmtDay(root.selectedDate, true)

        Column {
            id: edCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            spacing: 8 * root.s

            Text {
                width: parent.width
                text: editor.heading
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 12 * root.s
                font.weight: Font.DemiBold
                font.capitalization: Font.AllUppercase
                font.letterSpacing: 0.8 * root.s
                elide: Text.ElideRight
            }

            // Jour férié et vacances scolaires (Holidays.qml)
            Text {
                readonly property string ferie: Holidays.ferie(root.selectedDate)
                readonly property string vac: Holidays.vacation(root.selectedDate)
                visible: text.length > 0
                width: parent.width
                text: [ferie, vac].filter(function (x) { return x.length > 0; }).join(" · ")
                color: ferie.length ? Theme.vermLit : Theme.stateGood
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                elide: Text.ElideRight
            }

            // Créer l'événement dans Proton (il revient ici à la synchro suivante).
            Text {
                text: "+ Ajouter dans Proton"
                color: protonAdd.containsMouse ? Theme.vermLit : Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                MouseArea {
                    id: protonAdd
                    anchors.fill: parent
                    anchors.margins: -3 * root.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Agenda.openProton(root.selectedDate)
                }
            }

            Rectangle {
                width: parent.width
                height: 1
                color: Ui.flat ? "transparent" : Theme.hair
            }

            /** Hauteur plafonnée : un jour très chargé défile au lieu d'agrandir la surface. */
            Item {
                width: parent.width
                height: edFlick.height

                Flickable {
                    id: edFlick
                    width: parent.width
                    height: Math.min(edList.implicitHeight, 230 * root.s)
                    contentHeight: edList.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    onContentHeightChanged: returnToBounds()

                    Column {
                        id: edList
                        width: edFlick.width
                        spacing: 4 * root.s

                        Text {
                            visible: editor.dayEvents.length === 0
                            text: "Rien pour l'instant"
                            color: Theme.faint
                            font.family: Theme.font
                            font.pixelSize: 11 * root.s
                            font.weight: Font.Medium
                            font.italic: true
                        }

                        Repeater {
                            model: editor.dayEvents

                            Rectangle {
                                id: evRow
                                required property var modelData
                                width: edList.width
                                height: evBody.implicitHeight + 12 * root.s
                                radius: Motion.rSmall * root.s
                                color: evArea.hovered ? Theme.frameBg : "transparent"

                                /** « toute la journée » ou « 09:00–10:00 », précédé de la période pour un événement sur plusieurs jours. */
                                readonly property string meta: {
                                    var datePart = "";
                                    if (evRow.modelData.endDate && evRow.modelData.endDate.length > 0)
                                        datePart = root.fmtSpan(evRow.modelData.date, evRow.modelData.endDate);
                                    var t = evRow.modelData.time || "";
                                    var e = evRow.modelData.endTime || "";
                                    var timePart = t.length === 0 ? "toute la journée"
                                        : (e.length > 0 ? t + "–" + e : t);
                                    var base = datePart.length > 0 ? datePart + " · " + timePart : timePart;
                                    if (evRow.modelData.proton)
                                        return base + (evRow.modelData.location ? " · " + evRow.modelData.location : "");
                                    return base;
                                }

                                HoverHandler { id: evArea }

                                Column {
                                    id: evBody
                                    anchors.left: parent.left
                                    anchors.leftMargin: 8 * root.s
                                    anchors.right: evDel.left
                                    anchors.rightMargin: 6 * root.s
                                    anchors.top: parent.top
                                    anchors.topMargin: 6 * root.s
                                    spacing: 2 * root.s

                                    Text {
                                        text: evRow.modelData.text
                                        width: parent.width
                                        color: Theme.cream
                                        font.family: Theme.font
                                        font.pixelSize: 11 * root.s
                                        font.weight: Font.Medium
                                        wrapMode: Text.Wrap
                                        maximumLineCount: 4
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        text: evRow.meta
                                        width: parent.width
                                        color: evRow.modelData.proton ? evRow.modelData.color : Theme.flameGlow
                                        font.family: Theme.font
                                        font.pixelSize: 10 * root.s
                                        font.weight: Font.DemiBold
                                        font.features: { "tnum": 1 }
                                        wrapMode: Text.Wrap
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        visible: !!evRow.modelData.link
                                        text: "Rejoindre ↗"
                                        color: joinArea.containsMouse ? Theme.bright : Theme.vermLit
                                        font.family: Theme.font
                                        font.pixelSize: 10 * root.s
                                        font.weight: Font.Bold
                                        MouseArea {
                                            id: joinArea
                                            anchors.fill: parent
                                            anchors.margins: -3 * root.s
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Agenda.join(evRow.modelData.link)
                                        }
                                    }
                                }

                                Item {
                                    id: evDel
                                    anchors.right: parent.right
                                    anchors.rightMargin: 7 * root.s
                                    anchors.top: parent.top
                                    anchors.topMargin: 7 * root.s
                                    width: 16 * root.s
                                    height: 16 * root.s
                                    // Proton : lecture seule, seuls les rappels locaux se suppriment ici.
                                    visible: !evRow.modelData.proton
                                    opacity: evArea.hovered ? 1 : 0.32
                                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                                    GlyphIcon {
                                        anchors.fill: parent
                                        name: "close"
                                        color: delArea.containsMouse ? Theme.vermLit : Theme.iconDim
                                        stroke: 1.6
                                    }

                                    MouseArea {
                                        id: delArea
                                        anchors.fill: parent
                                        anchors.margins: -5 * root.s
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Events.remove(evRow.modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }

                WheelScroller {
                    anchors.fill: parent
                    s: root.s
                    flick: edFlick
                }
            }
        }
    }
}
