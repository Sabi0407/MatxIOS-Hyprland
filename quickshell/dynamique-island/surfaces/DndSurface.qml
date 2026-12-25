// DndSurface.qml — sous-vue « Ne pas déranger » de la carte (clic droit sur la tuile Silence, 24/12/2026) : silence pour
// une durée (1 h, 3 h, jusqu'à 8 h, jusqu'à la fin de l'événement du calendrier en cours) ou sans limite.
import QtQuick
import "../Singletons"
import "../components"

PillSurface {
    id: root

    mTop: 16
    mLeft: 19
    mRight: 19
    mBottom: 16

    implicitHeight: content.implicitHeight

    function hhmm(ms) { return Qt.formatTime(new Date(ms), "HH:mm"); }
    /** Prochain 8 h 00 (aujourd'hui avant 8 h, sinon demain). */
    readonly property real morning: {
        var d = new Date();
        if (d.getHours() >= 8) d.setDate(d.getDate() + 1);
        d.setHours(8, 0, 0, 0);
        return d.getTime();
    }
    /** Événement du calendrier en cours (cours, TP…), ou null. */
    readonly property var current: {
        var now = Date.now(), list = Agenda.timed || [];
        for (var i = 0; i < list.length; i++)
            if (list[i].start.getTime() <= now && now < list[i].end.getTime()) return list[i];
        return null;
    }
    function pick(ms) { DndHold.setUser(ms); root.requestClose(); }

    /** Puce de choix (même dessin que la sous-vue du filtre de nuit). */
    component Chip: Rectangle {
        id: chip
        property string label: ""
        property bool picked: false
        signal clicked()
        implicitWidth: lab.implicitWidth + 18 * root.s
        implicitHeight: 26 * root.s
        radius: height / 2
        color: picked ? Qt.alpha(Theme.vermLit, 0.28) : (area.containsMouse ? Qt.alpha(Theme.cream, 0.12) : Qt.alpha(Theme.cream, 0.07))
        border.width: picked ? 1 : 0
        border.color: Qt.alpha(Theme.vermLit, 0.6)
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        Text {
            id: lab
            anchors.centerIn: parent
            text: chip.label
            color: chip.picked ? Theme.cream : Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: chip.picked ? Font.Bold : Font.Medium
            font.features: { "tnum": 1 }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 12 * root.s

        Item {
            width: parent.width
            height: 18 * root.s
            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "NE PAS DÉRANGER"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.DemiBold
                font.letterSpacing: 1.6 * root.s
            }
            Text {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                text: !Flags.dnd ? "INACTIF" : (Flags.dndUntil > 0 ? "JUSQU'À " + root.hhmm(Flags.dndUntil) : "ACTIF")
                color: Flags.dnd ? Theme.onGlow : Theme.dim
                font.family: Theme.font
                font.pixelSize: 10 * root.s
                font.weight: Font.Bold
            }
        }

        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            text: "Les notifications critiques passent quand même. Le silence se coupe tout seul à l'heure choisie."
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 11 * root.s
        }

        Flow {
            width: parent.width
            spacing: 6 * root.s
            Chip { label: "1 h"; onClicked: root.pick(Date.now() + 3600000) }
            Chip { label: "3 h"; onClicked: root.pick(Date.now() + 3 * 3600000) }
            Chip { label: "Jusqu'à 8 h"; onClicked: root.pick(root.morning) }
            Chip {
                visible: root.current !== null
                label: root.current ? "Fin de « " + (root.current.text.length > 16 ? root.current.text.slice(0, 15) + "…" : root.current.text)
                    + " » · " + root.hhmm(root.current.end.getTime()) : ""
                onClicked: if (root.current) root.pick(root.current.end.getTime())
            }
            Chip { label: "Sans limite"; picked: Flags.dnd && Flags.dndUntil <= 0; onClicked: root.pick(0) }
            Chip { visible: Flags.dnd; label: "Désactiver"; onClicked: { DndHold.stopUser(); root.requestClose(); } }
        }
    }
}
