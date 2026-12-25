import QtQuick
import "../Singletons"

/**
 * Curseur unique de la fenêtre Réglages (opacité, flou, espacements, volume…) : piste fine à l'accent, pastille,
 * valeur dans une pastille à droite. Souris : clic, glisser, molette ; clavier : ← → (pas), Début / Fin.
 *
 * Par défaut il suit la souris en direct mais n'applique (`committed`) qu'au relâchement (ou 400 ms après la molette
 * ou une touche) pour ne pas recharger Hyprland à chaque pixel. `continuous: true` applique à chaque changement
 * (volume, luminosité…). `format(v)` donne le texte affiché (par défaut la valeur arrondie).
 */
Row {
    id: sl

    property real from: 0
    property real to: 1
    property real step: 0.01
    property real value: 0
    property var format: null
    /** Repères sur la piste (valeurs entre from et to). */
    property var marks: []
    /** Applique à chaque changement (au lieu du relâchement). */
    property bool continuous: false
    /** Couleur de la partie remplie (rouge pour un seuil d'alerte, par exemple). */
    property color accent: Theme.vermLit
    /** Largeur de la piste. */
    property real trackWidth: 200
    /** Afficher la valeur à droite. */
    property bool showValue: true
    signal committed(real v)

    property real live: value
    property bool dragging: false
    onValueChanged: if (!dragging && !commitTimer.running) live = value

    spacing: 12

    function snap(v) {
        var c = Math.max(sl.from, Math.min(sl.to, v));
        var r = Math.round((c - sl.from) / sl.step) * sl.step + sl.from;
        return Math.round(r * 10000) / 10000;
    }
    readonly property real frac: sl.to > sl.from ? (sl.live - sl.from) / (sl.to - sl.from) : 0
    function text(v) { return sl.format ? sl.format(v) : String(Math.round(v)); }
    /** Nouvelle valeur venant de la souris ou du clavier. */
    function setLive(v, afterDelay) {
        var n = sl.snap(v);
        if (n === sl.live) return;
        sl.live = n;
        if (sl.continuous) { sl.committed(n); return; }
        if (afterDelay) commitTimer.restart();
    }

    Item {
        id: track
        anchors.verticalCenter: parent.verticalCenter
        width: sl.trackWidth
        height: 24
        activeFocusOnTab: true
        Keys.onLeftPressed: sl.setLive(sl.live - sl.step * (sl.step < 1 ? 5 : 1), true)
        Keys.onRightPressed: sl.setLive(sl.live + sl.step * (sl.step < 1 ? 5 : 1), true)
        Keys.onDownPressed: sl.setLive(sl.live - sl.step, true)
        Keys.onUpPressed: sl.setLive(sl.live + sl.step, true)
        Keys.onPressed: (e) => {
            if (e.key === Qt.Key_Home) { sl.setLive(sl.from, true); e.accepted = true; }
            else if (e.key === Qt.Key_End) { sl.setLive(sl.to, true); e.accepted = true; }
        }

        // Anneau de focus clavier
        Rectangle {
            anchors.fill: parent
            anchors.margins: -2
            radius: height / 2
            color: "transparent"
            border.width: track.activeFocus ? 1 : 0
            border.color: Qt.alpha(sl.accent, 0.6)
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            height: 4
            radius: 2
            color: Theme.threadBg
            Rectangle {
                width: parent.width * Math.max(0, Math.min(1, sl.frac))
                height: parent.height
                radius: 2
                color: sl.accent
            }
        }
        Repeater {
            model: sl.marks
            Rectangle {
                required property var modelData
                anchors.verticalCenter: parent.verticalCenter
                x: (modelData - sl.from) / (sl.to - sl.from) * (track.width - 14) + 6
                width: 2
                height: 8
                radius: 1
                color: Theme.faint
                opacity: 0.7
            }
        }
        Rectangle {
            width: area.pressed ? 16 : 14
            height: width
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            x: Math.max(0, Math.min(1, sl.frac)) * (track.width - width)
            color: Theme.cream
            border.width: 2
            border.color: sl.accent
            Behavior on width { NumberAnimation { duration: Motion.fast } }

            /** Bulle de valeur pendant le glisser. */
            Rectangle {
                id: bubble
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.top
                anchors.bottomMargin: 6
                width: bubbleText.implicitWidth + 14
                height: 20
                radius: 12
                color: Theme.cream
                opacity: sl.dragging ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                Text {
                    id: bubbleText
                    anchors.centerIn: parent
                    text: sl.text(sl.live)
                    color: Theme.cardBot
                    font.family: Theme.fontUi
                    font.pixelSize: 11
                    font.weight: Font.Bold
                    font.features: { "tnum": 1 }
                }
            }
        }
        MouseArea {
            id: area
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            function at(mx) { sl.setLive(sl.from + Math.max(0, Math.min(1, mx / width)) * (sl.to - sl.from), false); }
            onPressed: (m) => { track.forceActiveFocus(); sl.dragging = true; at(m.x); }
            onPositionChanged: (m) => { if (pressed) at(m.x); }
            onReleased: {
                sl.dragging = false;
                if (!sl.continuous && sl.live !== sl.value) sl.committed(sl.live);
            }
            onWheel: (w) => sl.setLive(sl.live + (w.angleDelta.y > 0 ? 1 : -1) * sl.step * (sl.continuous && sl.step <= 0.01 ? 5 : 1), true)
        }
        Timer {
            id: commitTimer
            interval: 400
            onTriggered: if (sl.live !== sl.value) sl.committed(sl.live)
        }
    }

    Rectangle {
        visible: sl.showValue
        anchors.verticalCenter: parent.verticalCenter
        width: 56
        height: 24
        radius: height / 2
        color: Ui.tileOff
        border.width: Ui.flat ? 0 : 1
        border.color: Ui.tileEdge
        Text {
            anchors.centerIn: parent
            text: sl.text(sl.live)
            color: Theme.cream
            font.family: Theme.fontUi
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
        }
    }
}
