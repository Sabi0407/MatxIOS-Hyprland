import QtQuick
import "../Singletons"
import "../components"

/**
 * Page « Ne pas déranger » du centre de contrôle (clic droit sur la tuile Silence) : silence pour une durée (1 h, 3 h, jusqu'à 8 h,
 * jusqu'à la fin de l'événement du calendrier en cours) ou sans limite.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 13
    titled: true
    implicitHeight: content.implicitHeight

    readonly property real gap: 6 * s
    readonly property real half: (content.width - gap) / 2

    function hhmm(ms) { return Qt.formatTime(new Date(ms), "HH:mm"); }
    /** Événement du calendrier en cours (cours, TP…), ou null. */
    readonly property var current: {
        const now = Date.now();
        return (Agenda.timed || []).find(e => e.start.getTime() <= now && now < e.end.getTime()) || null;
    }
    function pick(ms) { DndHold.setUser(ms); root.requestClose(); }

    Column {
        id: content
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        spacing: 8 * root.s

        PageHead {
            s: root.s
            title: "NE PAS DÉRANGER"
            back: root.inCard
            onBacked: root.requestBack()
            info: !Flags.dnd ? "Inactif" : (Flags.dndUntil > 0 ? "Jusqu'à " + root.hhmm(Flags.dndUntil) : "Actif")
            infoColor: Flags.dnd ? Theme.vermLit : Theme.subtle
        }

        Flow {
            width: parent.width
            spacing: root.gap

            CaseChoix { s: root.s; width: root.half; label: "1 h"; onClicked: root.pick(Date.now() + 3600000) }
            CaseChoix { s: root.s; width: root.half; label: "3 h"; onClicked: root.pick(Date.now() + 3 * 3600000) }
            CaseChoix { s: root.s; width: root.half; label: "Jusqu'à 8 h"; onClicked: root.pick(DndHold.nextMorning()) }
            CaseChoix { s: root.s; width: root.half; label: "Sans limite"; lit: Flags.dnd && Flags.dndUntil <= 0; onClicked: root.pick(0) }
            CaseChoix {
                s: root.s
                width: content.width
                visible: root.current !== null
                label: root.current ? "Jusqu'à la fin de « " + root.current.text + " »" : ""
                onClicked: root.pick(root.current.end.getTime())
            }
            CaseChoix { s: root.s; width: content.width; visible: Flags.dnd; label: "Désactiver"; onClicked: { DndHold.stopUser(); root.requestClose(); } }
        }

        Text {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: "Les notifications critiques passent quand même"
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: 10.5 * root.s
            font.weight: Font.Medium
        }
    }
}
