import QtQuick
import "../Singletons"

/** Champ de mot de passe des cartes de l'île : œil pour l'afficher, flèche pour valider. */
CaseChamp {
    id: box

    property bool revealed: false
    /** Flèche de validation (absente quand un autre bouton valide). */
    property bool sendable: true
    property bool ready: text.length > 0

    function grab() { text = ""; revealed = false; input.forceActiveFocus(); }

    height: 36 * s
    secret: !revealed

    GlyphIcon {
        anchors.verticalCenter: parent.verticalCenter
        width: 13 * box.s
        height: 13 * box.s
        name: box.revealed ? "eye-off" : "eye"
        color: eye.containsMouse ? Theme.cream : Theme.subtle
        stroke: 1.8
        MouseArea {
            id: eye
            anchors.fill: parent
            anchors.margins: -6 * box.s
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { box.revealed = !box.revealed; box.input.forceActiveFocus(); }
        }
    }
    GlyphIcon {
        anchors.verticalCenter: parent.verticalCenter
        visible: box.sendable
        width: 13 * box.s
        height: 13 * box.s
        name: "arrow-up"
        rotation: 90
        color: !box.ready ? Theme.faint : go.containsMouse ? Theme.cream : Theme.vermLit
        stroke: 2.2
        MouseArea {
            id: go
            anchors.fill: parent
            anchors.margins: -6 * box.s
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: box.accepted()
        }
    }
}
