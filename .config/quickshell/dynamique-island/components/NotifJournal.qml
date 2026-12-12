pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Journal des notifications : tout ce qui est arrivé depuis N jours (Flags.notifJournalDays), même ce qui a été effacé du
 * centre ou lu automatiquement. Recherche dans le texte, filtre par appli (puces), « Vider ». Données : Notifs.journal.
 */
Item {
    id: root

    property real s: 1
    property real maxHeight: 340 * s
    property string appFilter: ""
    readonly property string query: search.text.trim().toLowerCase()


    /** [{ app, n }] des applis les plus actives du journal. */
    readonly property var apps: {
        var c = {}, j = Notifs.journalShown;
        for (var i = 0; i < j.length; i++) c[j[i].app] = (c[j[i].app] || 0) + 1;
        return Object.keys(c).sort(function (a, b) { return c[b] - c[a]; }).slice(0, 6).map(function (a) { return { app: a, n: c[a] }; });
    }
    readonly property var shown: {
        var out = [], j = Notifs.journalShown, q = root.query;
        for (var i = 0; i < j.length; i++) {
            var e = j[i];
            if (root.appFilter.length && e.app !== root.appFilter) continue;
            if (q.length && (e.app + " " + e.summary + " " + e.body).toLowerCase().indexOf(q) < 0) continue;
            out.push(e);
            if (out.length >= 200) break;
        }
        return out;
    }

    function stamp(ts) {
        var d = new Date(ts), now = new Date();
        var day0 = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime();
        if (ts >= day0) return Qt.formatTime(d, "HH:mm");
        if (ts >= day0 - 86400000) return "hier " + Qt.formatTime(d, "HH:mm");
        return Qt.formatDateTime(d, "ddd HH:mm");
    }

    implicitHeight: head.height + 8 * s + Math.min(flick.contentHeight, maxHeight - head.height - 8 * s)

    Column {
        id: head
        width: parent.width
        spacing: 6 * root.s

        SearchField {
            id: search
            s: root.s
            width: parent.width
            placeholder: "Rechercher dans le journal"
        }

        Flow {
            width: parent.width
            spacing: 5 * root.s

            Repeater {
                model: [{ app: "", n: Notifs.journalShown.length }].concat(root.apps)

                delegate: Rectangle {
                    id: chip
                    required property var modelData
                    readonly property bool on: root.appFilter === modelData.app
                    height: Ui.chipH * root.s
                    width: lbl.implicitWidth + 18 * root.s
                    radius: height / 2
                    color: on ? Qt.alpha(Theme.vermLit, 0.24) : (chipArea.containsMouse ? Ui.tileOffHover : Ui.tileOff)
                    border.width: on ? 1 : 0
                    border.color: Qt.alpha(Theme.vermLit, 0.5)
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    Text {
                        id: lbl
                        anchors.centerIn: parent
                        text: (chip.modelData.app.length ? chip.modelData.app : "Tout") + "  " + chip.modelData.n
                        color: chip.on ? Theme.vermLit : Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 9.5 * root.s
                        font.weight: Font.DemiBold
                    }
                    MouseArea {
                        id: chipArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.appFilter = chip.modelData.app
                    }
                }
            }
        }
    }

    Flickable {
        id: flick
        anchors.top: head.bottom
        anchors.topMargin: 8 * root.s
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        contentHeight: list.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: list
            width: flick.width
            spacing: 2 * root.s

            Text {
                visible: root.shown.length === 0
                width: parent.width
                height: 40 * root.s
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
                text: Notifs.journalShown.length === 0 ? "Journal vide" : "Aucun résultat"
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10.5 * root.s
            }

            Repeater {
                model: root.shown

                delegate: Item {
                    id: row
                    required property var modelData
                    width: list.width
                    height: Math.max(36 * root.s, txt.implicitHeight + 12 * root.s)

                    Rectangle {
                        anchors.fill: parent
                        radius: 12 * root.s
                        color: rowHover.hovered ? Theme.frameBg : "transparent"
                    }
                    HoverHandler { id: rowHover }

                    Rectangle {
                        visible: row.modelData.urgency === 2 || row.modelData.prio === 2
                        anchors.left: parent.left
                        anchors.leftMargin: 4 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        width: 2.5 * root.s
                        height: parent.height - 14 * root.s
                        radius: 999
                        color: row.modelData.urgency === 2 ? Theme.vermLit : Theme.stateGood
                    }

                    Text {
                        id: when
                        anchors.right: parent.right
                        anchors.rightMargin: 10 * root.s
                        anchors.top: parent.top
                        anchors.topMargin: 8 * root.s
                        text: root.stamp(row.modelData.ts)
                        color: Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 9 * root.s
                        font.features: { "tnum": 1 }
                    }
                    Column {
                        id: txt
                        anchors.left: parent.left
                        anchors.leftMargin: 14 * root.s
                        anchors.right: when.left
                        anchors.rightMargin: 8 * root.s
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 1 * root.s
                        Text {
                            width: parent.width
                            text: row.modelData.app + (Notifs.hiddenFor(row.modelData.app) ? "" : "  ·  " + row.modelData.summary)
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 10.5 * root.s
                            font.weight: Font.DemiBold
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            textFormat: Text.PlainText
                        }
                        Text {
                            width: parent.width
                            visible: text.length > 0
                            text: Notifs.hiddenFor(row.modelData.app) ? "Contenu masqué" : (row.modelData.body || "")
                            color: Theme.subtle
                            font.family: Theme.font
                            font.pixelSize: 9.5 * root.s
                            wrapMode: Text.Wrap
                            elide: Text.ElideRight
                            maximumLineCount: 2
                            textFormat: Text.PlainText
                        }
                    }
                }
            }
        }
    }

    WheelScroller {
        anchors.fill: flick
        s: root.s
        flick: flick
    }
}
