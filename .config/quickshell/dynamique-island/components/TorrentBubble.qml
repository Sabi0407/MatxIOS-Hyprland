import QtQuick
import "../Singletons"

/**
 * Bulle qBittorrent (Torrents), à côté de celle des téléchargements du
 * navigateur.
 * Repliée : aimant/flèche + nom (ou « N torrents ») + « 45 % · 12 min ·
 * 5,1 Mo/s ». Clic : ouvre qBittorrent (scratchpad, Mod+Q).
 * Survol : la liste — nom, état, « 1,2 / 3,4 Go · débit · temps restant »,
 * fine barre ; clic sur une ligne = pause / reprise.
 * Fini : coche verte + nom quelques secondes.
 */
Capsule {
    id: tb

    readonly property bool finished: !Torrents.busy && Torrents.done !== null
    waveAnimated: false
    readonly property var cur: Torrents.running.length ? Torrents.running[0] : (Torrents.active.length ? Torrents.active[0] : null)
    readonly property bool expanded: hh.hovered && Torrents.active.length > 0
    readonly property real openW: 300 * s

    width: Math.round(expanded ? Math.max(openW, head.implicitWidth + 18 * s) : head.implicitWidth + 18 * s)
    height: expanded ? baseH + list.implicitHeight + 10 * s : baseH
    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    HoverHandler { id: hh; onHoveredChanged: Torrents.hovered = hovered }

    function info(t) {
        if (!t) return "";
        var l = Torrents.label(t), pct = Math.floor(t.p * 100) + " %";
        if (l.length && !Torrents.isStalled(t)) return l + " · " + pct;
        var eta = Torrents.fmtEta(t.e), rate = Torrents.fmtRate(t.d);
        return pct + (eta ? " · " + eta : "") + (rate ? " · " + rate : (l.length ? " · " + l : ""));
    }

    // ── Ligne repliée
    Row {
        id: head
        x: Math.round(9 * tb.s)
        height: tb.baseH
        spacing: 7 * tb.s

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 12 * tb.s
            height: 14 * tb.s
            clip: true
            GlyphIcon {
                visible: !tb.finished
                width: 12 * tb.s
                height: 12 * tb.s
                name: "download"
                color: Torrents.busy ? Theme.vermLit : Theme.iconDim
                stroke: 2
                // Icône fixe : plus de va-et-vient (demande du 31/10/2026).
            }
            GlyphIcon {
                visible: tb.finished
                anchors.centerIn: parent
                width: 12 * tb.s
                height: 12 * tb.s
                name: "check"
                color: Theme.stateGood
                stroke: 2.2
            }
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 160 * tb.s)
            elide: Text.ElideMiddle
            text: tb.finished ? Torrents.done.name
                : Torrents.active.length > 1 ? Torrents.active.length + " torrents"
                : (tb.cur ? tb.cur.n : "")
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * tb.s
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: tb.finished ? "Terminé · " + Torrents.fmtBytes(Torrents.done.size)
                : Torrents.active.length > 1 ? (Torrents.totalSpeed > 0 ? Torrents.fmtRate(Torrents.totalSpeed) : "en attente")
                : tb.info(tb.cur)
            color: tb.finished ? Theme.stateGood : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * tb.s
            font.features: { "tnum": 1 }
        }
        // Croix discrète : au survol, ferme la bulle à la main.
        Item {
            visible: tb.expanded || hh.hovered || tb.finished
            anchors.verticalCenter: parent.verticalCenter
            width: 16 * tb.s
            height: 16 * tb.s
            z: 2
            GlyphIcon {
                anchors.centerIn: parent
                width: 12 * tb.s
                height: 12 * tb.s
                name: "close"
                color: closeArea.containsMouse ? Theme.cream : Theme.iconDim
                opacity: hh.hovered ? 0.85 : 0.6
                stroke: 1.9
            }
            MouseArea {
                id: closeArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Torrents.ignoreAll()
            }
        }
    }
    MouseArea {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: tb.baseH
        enabled: tb.shown
        z: -1
        cursorShape: Qt.PointingHandCursor
        onClicked: Torrents.openApp()
    }

    // ── Liste au survol
    Column {
        id: list
        visible: tb.expanded
        opacity: tb.expanded ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        x: 10 * tb.s
        y: 28 * tb.s
        width: tb.width - 20 * tb.s
        spacing: 8 * tb.s

        Repeater {
            model: Torrents.active
            Item {
                id: row
                required property var modelData
                width: list.width
                height: col.implicitHeight
                Column {
                    id: col
                    width: parent.width
                    spacing: 3 * tb.s
                    Item {
                        width: parent.width
                        height: nm.implicitHeight
                        Text {
                            id: nm
                            anchors.left: parent.left
                            anchors.right: st.left
                            anchors.rightMargin: 8 * tb.s
                            elide: Text.ElideMiddle
                            text: row.modelData.n
                            color: Torrents.isStopped(row.modelData) ? Theme.subtle : Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 10.5 * tb.s
                            font.weight: Font.DemiBold
                        }
                        Text {
                            id: st
                            anchors.right: parent.right
                            text: Math.floor(row.modelData.p * 100) + " %"
                            color: Theme.cream
                            font.family: Theme.font
                            font.pixelSize: 10 * tb.s
                            font.features: { "tnum": 1 }
                        }
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: {
                            var t = row.modelData, l = Torrents.label(t), eta = Torrents.fmtEta(t.e), rate = Torrents.fmtRate(t.d);
                            return Torrents.fmtBytes(t.s * t.p) + " / " + Torrents.fmtBytes(t.s)
                                + (rate ? " · " + rate : "") + (eta && !Torrents.isStopped(t) ? " · " + eta : "")
                                + (l.length ? " · " + l : "");
                        }
                        color: Torrents.isError(row.modelData) ? Theme.stateBad
                            : Torrents.isStalled(row.modelData) ? Theme.vermLit : Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 9.5 * tb.s
                        font.features: { "tnum": 1 }
                    }
                    // Style Material : barre en onde ; sinon la fine barre droite.
                    WavyBar {
                        visible: Ui.material
                        width: parent.width
                        height: 10 * tb.s
                        s: tb.s
                        value: Math.min(1, row.modelData.p)
                        fill: Torrents.isStopped(row.modelData) ? Theme.iconDim : Theme.vermLit
                        flowing: !Torrents.isStopped(row.modelData) && !Torrents.isError(row.modelData)
                        animated: false
                    }
                    Rectangle {
                        visible: !Ui.material
                        width: parent.width
                        height: 2.5 * tb.s
                        radius: height / 2
                        color: Theme.threadBg
                        Rectangle {
                            width: parent.width * Math.min(1, row.modelData.p)
                            height: parent.height
                            radius: parent.radius
                            color: Torrents.isStopped(row.modelData) ? Theme.iconDim : Theme.vermLit
                            Behavior on width { NumberAnimation { duration: Motion.standard } }
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: tb.expanded
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Torrents.toggle(row.modelData)
                }
                HoverHandler { id: rh }
                Tooltip {
                    s: tb.s
                    placement: "below"
                    title: Torrents.isStopped(row.modelData) ? "Reprendre" : "Mettre en pause"
                    show: rh.hovered
                }
            }
        }
    }
}
