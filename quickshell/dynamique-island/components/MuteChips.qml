import QtQuick
import "../Singletons"

/** Couper une conversation : 1 h, jusqu'à demain matin (8 h) ou pour toujours. Commun à la bulle et au centre de notifications. */
Flow {
    id: root

    property real s: 1
    /** Clé de la conversation (Notifs.convKey). */
    required property string conv
    /** Durée choisie, ou retour. */
    signal done()

    spacing: 6 * s

    function pick(until) { Notifs.setConvMute(root.conv, until); root.done(); }

    NotifChip { s: root.s; label: "1 h"; onClicked: root.pick(Date.now() + 3600000) }
    NotifChip { s: root.s; label: new Date().getHours() < 8 ? "Jusqu'à 8 h" : "Jusqu'à demain"; onClicked: root.pick(DndHold.nextMorning()) }
    NotifChip { s: root.s; label: "Toujours"; onClicked: root.pick(0) }
    NotifChip { s: root.s; icon: "close"; onClicked: root.done() }
}
