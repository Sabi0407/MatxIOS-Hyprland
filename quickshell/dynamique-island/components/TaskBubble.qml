// Bulle des tâches (GitHub, clé USB, mises à jour, homelab) : après 10 s à la place de l'heure, la tâche « rentre » ici
// (ArchMenu.inBubble). Icône + anneau d'avancement (arc qui tourne si l'avancement est inconnu) ; survol = texte ;
// clic = menu Arch. Fin : coche verte ou alerte + résultat, 6 s. Arrivée : part du centre de l'île et glisse à sa place.
import QtQuick
import QtQuick.Shapes
import "../Singletons"

Capsule {
    id: tb

    property var pill: null
    /** 1 en cours, 2 réussi, 3 échec (ArchMenu.tagState). */
    readonly property int st: ArchMenu.tagState
    readonly property real frac: st === 1 ? ArchMenu.tagFrac : 1
    readonly property color ringColor: st === 3 ? Theme.stateBad : (st === 2 ? Theme.stateGood : Theme.vermLit)
    /** Le résultat s'affiche seul (comme un torrent terminé) ; en cours, le texte vient au survol. */
    readonly property bool expanded: capHovered || st > 1
    waveAmp: 0
    width: expanded ? baseH + label.width + 12 * s : baseH
    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

    // ── Arrivée depuis l'île
    property real flyX: 0
    property real flyScale: 1
    transform: [
        Translate { x: tb.flyX },
        Scale { origin.x: tb.baseH / 2; origin.y: tb.height / 2; xScale: tb.flyScale; yScale: tb.flyScale }
    ]
    onShownChanged: if (shown && ArchMenu.justMoved && !Flags.reduceMotion) arrive.restart()
    ParallelAnimation {
        id: arrive
        NumberAnimation {
            target: tb; property: "flyX"
            from: tb.pill ? tb.pill.width / 2 - tb.x - tb.baseH / 2 : 0; to: 0
            duration: Motion.ms(560); easing.type: Easing.OutCubic
        }
        SequentialAnimation {
            NumberAnimation { target: tb; property: "flyScale"; from: 0.4; to: 1.12; duration: Motion.ms(400); easing.type: Easing.OutCubic }
            NumberAnimation { target: tb; property: "flyScale"; to: 1; duration: Motion.ms(220); easing.type: Easing.OutBack }
        }
    }

    Item {
        width: tb.baseH
        height: tb.baseH
        Shape {
            id: ring
            anchors.centerIn: parent
            width: tb.baseH - 8 * tb.s
            height: width
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.alpha(Theme.cream, 0.18)
                strokeWidth: 2 * tb.s
                fillColor: "transparent"
                PathAngleArc { centerX: ring.width / 2; centerY: centerX; radiusX: centerX - tb.s; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            }
            ShapePath {
                strokeColor: tb.ringColor
                strokeWidth: 2 * tb.s
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathAngleArc {
                    centerX: ring.width / 2; centerY: centerX; radiusX: centerX - tb.s; radiusY: radiusX
                    startAngle: tb.frac >= 0 ? -90 : spin.angle
                    sweepAngle: tb.frac >= 0 ? 360 * Math.max(0.02, tb.frac) : 90
                }
            }
        }
        // Avancement inconnu : un quart d'arc qui tourne.
        QtObject { id: spin; property real angle: -90 }
        NumberAnimation {
            target: spin; property: "angle"; from: -90; to: 270; duration: 1100; loops: Animation.Infinite
            running: tb.shown && tb.st === 1 && tb.frac < 0 && !Flags.reduceMotion
        }
        GlyphIcon {
            anchors.centerIn: parent
            width: 11 * tb.s
            height: 11 * tb.s
            name: tb.st === 2 ? "check" : tb.st === 3 ? "alert" : (ArchMenu.tagGlyph || "refresh")
            color: tb.st === 2 ? Theme.stateGood : tb.st === 3 ? Theme.stateBad : Theme.cream
            stroke: 2
            forceMaterial: true
        }
    }
    Text {
        id: label
        x: tb.baseH
        anchors.verticalCenter: parent.verticalCenter
        width: Math.min(implicitWidth, 260 * tb.s)
        elide: Text.ElideRight
        text: ArchMenu.tagText
        color: Theme.cream
        font.family: Theme.font
        font.pixelSize: 10.5 * tb.s
        font.weight: Font.Medium
        font.features: { "tnum": 1 }
        opacity: tb.expanded ? 1 : 0
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    }
    TapHandler {
        enabled: tb.shown
        cursorShape: Qt.PointingHandCursor
        // Tâche homelab (glyphe « server », en cours ou terminée) : la page Homelab des Réglages ; les autres (GitHub, clé USB,
        // mises à jour du PC) : le menu « Système et sauvegardes ».
        onTapped: {
            if (ArchMenu.tagGlyph === "server") IleBus.call("settingsPage", ["maintenance/homelab"]);
            else ArchMenu.toggle(tb.pill ? tb.pill.screenName : "");
        }
    }
}
