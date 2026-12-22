pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * Mascotte de l'île : une petite boule accrochée sous l'île (ou posée dessus si l'île est en bas). Après un moment sans rien faire
 * elle sort la tête, regarde autour d'elle et cligne des yeux ; si l'inactivité dure, elle bâille puis s'endort (yeux fermés,
 * respiration lente, des « z » qui montent). Au premier mouvement, elle sursaute, ouvre grand les yeux et se remet à l'abri.
 * Les durées viennent de MascotWatch (IdleMonitor) ; ici, seulement le dessin et les animations. Purement visuelle : aucun clic.
 * `allowed` : faux quand l'île n'est pas au repos (carte ouverte, notification, plein écran…).
 */
Item {
    id: m

    property real s: 1
    property bool atBottom: false
    property bool allowed: true

    readonly property bool shown: allowed && MascotWatch.present
    /** Elle dort : yeux fermés, une fois le bâillement fini. */
    property bool asleep: false
    readonly property bool yawning: MascotWatch.sleepy && !asleep && shown
    readonly property bool startled: MascotWatch.startled && !MascotWatch.peek

    width: 58 * s
    height: 48 * s
    visible: appear > 0.01
    opacity: Math.min(1, appear * 1.4)

    /** 0 = cachée derrière l'île, 1 = sortie. */
    property real appear: shown ? 1 : 0
    Behavior on appear { NumberAnimation { duration: m.shown ? 650 : 420; easing.type: m.shown ? Easing.OutBack : Easing.InCubic } }

    property real hopY: 0
    transform: Translate { y: (1 - m.appear) * (m.atBottom ? 1 : -1) * m.height * 0.95 + m.hopY }

    // ── Sommeil : après le bâillement ; un réveil la réveille tout de suite
    onYawningChanged: if (yawning) sleepTimer.restart(); else sleepTimer.stop()
    Timer { id: sleepTimer; interval: 1700; onTriggered: m.asleep = true }
    onShownChanged: if (!shown) m.asleep = false
    Connections {
        target: MascotWatch
        function onSleepyChanged() { if (!MascotWatch.sleepy) m.asleep = false; }
    }
    onStartledChanged: if (startled) hop.restart()
    SequentialAnimation {
        id: hop
        NumberAnimation { target: m; property: "hopY"; to: (m.atBottom ? 5 : -5) * m.s; duration: 110; easing.type: Easing.OutQuad }
        NumberAnimation { target: m; property: "hopY"; to: 0; duration: 260; easing.type: Easing.OutBounce }
    }

    // ── Regard et clignements (éveillée seulement)
    property real lookX: 0
    property real lookY: 0
    Behavior on lookX { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Behavior on lookY { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    Timer {
        interval: 2600
        repeat: true
        running: m.shown && !m.asleep && !m.yawning
        onTriggered: {
            var r = Math.random();
            m.lookX = r < 0.3 ? -3 * m.s : (r < 0.6 ? 3 * m.s : 0);
            m.lookY = Math.random() < 0.3 ? 2 * m.s : 0;
            interval = 1800 + Math.floor(Math.random() * 3200);
        }
    }
    property real lid: 1
    Timer {
        interval: 3200
        repeat: true
        running: m.shown && !m.asleep && !m.yawning
        onTriggered: { blink.restart(); interval = 2500 + Math.floor(Math.random() * 4500); }
    }
    SequentialAnimation {
        id: blink
        NumberAnimation { target: m; property: "lid"; to: 0.05; duration: 70 }
        NumberAnimation { target: m; property: "lid"; to: 1; duration: 110 }
    }
    // Yeux : grands ouverts au sursaut, mi-clos pendant le bâillement, fermés pendant le sommeil
    readonly property real lidTarget: asleep ? 0.05 : (yawning ? 0.2 : 1)
    onLidTargetChanged: lid = lidTarget
    Behavior on lid { enabled: m.yawning || m.asleep; NumberAnimation { duration: 700; easing.type: Easing.InOutQuad } }
    readonly property bool closed: lid < 0.3

    // ── Corps (respire quand elle dort)
    Rectangle {
        id: body
        anchors.fill: parent
        radius: height * 0.46
        transformOrigin: m.atBottom ? Item.Bottom : Item.Top
        scale: 1
        SequentialAnimation on scale {
            running: m.asleep
            loops: Animation.Infinite
            NumberAnimation { to: 1.045; duration: 1300; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 1300; easing.type: Easing.InOutSine }
        }
        gradient: Gradient {
            GradientStop { position: 0.0; color: Theme.vermLit }
            GradientStop { position: 1.0; color: Qt.tint(Theme.vermLit, Qt.alpha(Theme.vermDeep, 0.35)) }
        }
        border.width: Math.max(1, Math.round(m.s))
        border.color: Qt.alpha(Theme.cardTop, 0.55)

        // Joues
        Rectangle { x: 6 * m.s; y: parent.height * 0.58; width: 9 * m.s; height: 6 * m.s; radius: height / 2; color: Qt.alpha(Theme.vermDeep, 0.45) }
        Rectangle { x: parent.width - 15 * m.s; y: parent.height * 0.58; width: 9 * m.s; height: 6 * m.s; radius: height / 2; color: Qt.alpha(Theme.vermDeep, 0.45) }

        // Yeux
        Repeater {
            model: [-1, 1]
            delegate: Item {
                id: eye
                required property int modelData
                x: body.width / 2 + modelData * 11 * m.s - width / 2
                y: body.height * 0.34
                width: 13 * m.s
                height: 15 * m.s
                // Blanc + pupille (éveillée)
                Rectangle {
                    anchors.centerIn: parent
                    visible: !m.closed
                    width: parent.width * (m.startled ? 1.2 : 1)
                    height: parent.height * m.lid * (m.startled ? 1.2 : 1)
                    radius: width / 2
                    color: Theme.bright
                    Rectangle {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: m.lookX
                        anchors.verticalCenterOffset: m.lookY
                        width: parent.width * 0.5
                        height: Math.min(parent.height * 0.5, width * 1.2)
                        radius: width / 2
                        color: Theme.cardTop
                    }
                }
                // Paupière fermée : un trait (clignement, bâillement, sommeil)
                Rectangle {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: 2 * m.s
                    visible: m.closed
                    width: parent.width * 0.85
                    height: Math.max(2, 2.4 * m.s)
                    radius: height / 2
                    color: Theme.cardTop
                }
            }
        }

        // Bouche : petit trait, grande ouverte au bâillement, petit « o » qui respire pendant le sommeil
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.70
            width: (m.yawning ? 11 : (m.asleep ? 6 : 8)) * m.s
            height: (m.yawning ? 13 : (m.asleep ? 5 : 3)) * m.s
            radius: m.yawning || m.asleep ? width / 2 : height / 2
            color: Qt.alpha(Theme.cardTop, m.yawning ? 0.85 : 0.7)
            Behavior on width { NumberAnimation { duration: 500; easing.type: Easing.InOutQuad } }
            Behavior on height { NumberAnimation { duration: 500; easing.type: Easing.InOutQuad } }
        }
    }

    // ── « z » qui montent pendant le sommeil
    Repeater {
        model: 3
        delegate: Text {
            id: z
            required property int index
            readonly property real k: index
            x: m.width * 0.78 + k * 7 * m.s
            text: "z"
            color: Theme.cream
            style: Text.Outline
            styleColor: Qt.alpha(Theme.cardTop, 0.85)
            font.family: Theme.fontUi
            font.weight: Font.Bold
            font.pixelSize: (9 + k * 2.5) * m.s
            opacity: 0
            property real rise: 0
            y: m.height * 0.55 - rise * 26 * m.s
            SequentialAnimation {
                running: m.asleep
                loops: Animation.Infinite
                PauseAnimation { duration: z.index * 800 }
                ParallelAnimation {
                    NumberAnimation { target: z; property: "rise"; from: 0; to: 1; duration: 2400; easing.type: Easing.OutQuad }
                    SequentialAnimation {
                        NumberAnimation { target: z; property: "opacity"; to: 1; duration: 500 }
                        PauseAnimation { duration: 1000 }
                        NumberAnimation { target: z; property: "opacity"; to: 0; duration: 900 }
                    }
                }
                PauseAnimation { duration: (2 - z.index) * 800 }
                onRunningChanged: if (!running) { z.opacity = 0; z.rise = 0; }
            }
        }
    }
}
