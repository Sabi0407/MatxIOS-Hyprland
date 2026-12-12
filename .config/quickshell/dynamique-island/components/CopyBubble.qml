import QtQuick
import "../Singletons"

/**
 * Bulle « Copie » (Copies) : une copie rsync suivie.
 * Repliée : disque + nom + « 42 % · 1 h 35 » ; « Copie terminée » en vert
 * ou « Échec » en rouge à la fin, avec × pour fermer.
 * Au survol : « 142 / 339 Go · 36 Mo/s » et une fine barre de progression ;
 * pour une copie par étapes (sauvegarde USB) : « Firefox · étape 4/24 ».
 */
Capsule {
    id: cb

    readonly property var c: Copies.cur
    readonly property bool done: c !== null && c.exit === 0
    waveAnimated: false
    readonly property bool failed: c !== null && c.exit !== null && c.exit !== 0
    readonly property bool expanded: hh.hovered && c !== null
    readonly property real openW: 250 * s

    width: expanded ? Math.max(openW, head.implicitWidth + 18 * s) : head.implicitWidth + 18 * s
    height: expanded ? baseH + detail.implicitHeight + 10 * s : baseH
    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    HoverHandler { id: hh }

    Row {
        id: head
        x: 9 * cb.s
        height: cb.baseH
        spacing: 7 * cb.s

        GlyphIcon {
            anchors.verticalCenter: parent.verticalCenter
            width: 12 * cb.s
            height: 12 * cb.s
            name: cb.done ? "check" : cb.failed ? "close" : "drive"
            color: cb.done ? Theme.stateGood : cb.failed ? Theme.stateBad : Theme.vermLit
            stroke: cb.done || cb.failed ? 2.2 : 1.9
            // Icône fixe : plus de pulsation (demande du 31/10/2026).
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 140 * cb.s)
            elide: Text.ElideMiddle
            text: cb.done ? "Copie terminée" : cb.failed ? "Copie en échec" : (cb.c ? cb.c.name : "")
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11 * cb.s
            font.weight: Font.DemiBold
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: text.length > 0
            text: !cb.c ? "" : cb.done ? cb.c.name : cb.failed ? "code " + cb.c.exit
                : cb.c.pct + " %" + (cb.c.eta >= 0 ? " · " + Copies.fmtEta(cb.c.eta) : "")
            color: cb.failed ? Theme.stateBad : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * cb.s
            font.features: { "tnum": 1 }
        }
        Item {
            visible: cb.done || cb.failed
            anchors.verticalCenter: parent.verticalCenter
            width: 16 * cb.s
            height: 16 * cb.s
            GlyphIcon {
                anchors.centerIn: parent
                width: 10 * cb.s
                height: 10 * cb.s
                name: "close"
                color: xArea.containsMouse ? Theme.cream : Theme.iconDim
                stroke: 2
            }
            MouseArea {
                id: xArea
                anchors.fill: parent
                anchors.margins: -4 * cb.s
                enabled: cb.shown
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Copies.dismiss(cb.c)
            }
        }
    }

    // ── Détail au survol
    Column {
        id: detail
        y: cb.baseH
        x: 12 * cb.s
        width: cb.width - 24 * cb.s
        spacing: 5 * cb.s
        visible: opacity > 0.01
        opacity: cb.expanded ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        Rectangle { width: parent.width; height: 1; color: Ui.flat ? "transparent" : Theme.hair }
        Text {
            width: parent.width
            elide: Text.ElideRight
            // Copie par étapes (backup-usb.sh) : étape en cours ; sinon octets et débit.
            text: !cb.c ? ""
                : cb.c.steps ? (cb.c.label || "Étape") + " · étape " + cb.c.steps[0] + "/" + cb.c.steps[1]
                : Copies.fmtBytes(cb.c.bytes)
                + (cb.c.total > 0 ? " / " + Copies.fmtBytes(cb.c.total) : "")
                + (cb.c.bps > 0 ? " · " + Copies.fmtRate(cb.c.bps) : "")
            color: Theme.faint
            font.family: Theme.font
            font.pixelSize: 9.5 * cb.s
            font.features: { "tnum": 1 }
        }
        Rectangle {
            width: parent.width
            height: 3 * cb.s
            radius: height / 2
            color: Theme.cardBot
            Rectangle {
                width: parent.width * (cb.c ? Math.min(1, cb.c.pct / 100) : 0)
                height: parent.height
                radius: parent.radius
                color: cb.failed ? Theme.stateBad : cb.done ? Theme.stateGood : Theme.vermLit
                Behavior on width { NumberAnimation { duration: Motion.standard } }
            }
        }
    }
}
