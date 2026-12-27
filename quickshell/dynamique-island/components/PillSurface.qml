import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Shared morph-surface base for the pill's standard surfaces. Each surface fills
 * the pill body inset by its own margins (scaled by `s`), fades in with the morph
 * as it nears full openness, and is only enabled while open. The host sets `open`,
 * `s` and `morphCloseness`; the surface sets its own `mTop`/`mLeft`/`mRight`/
 * `mBottom` insets. `active` mirrors `open` for the older `onActiveChanged` hooks.
 * `requestClose()` asks the pill to dismiss. Osd and Toast use a different
 * lifecycle and do not derive from this base.
 */
Item {
    id: surface

    property real s: 1
    property bool open: false
    property real morphCloseness: 1

    property real mTop: 0
    property real mLeft: 0
    property real mRight: 0
    property real mBottom: 0

    signal requestClose()

    /** Page qui a son propre titre (PageHead). Dans la carte du centre de contrôle (`inCard`, mis par elle), ce titre porte la flèche de retour. */
    property bool titled: false
    property bool inCard: false
    signal requestBack()

    /**
     * Ame anchor. Each surface declares the flame's form and dock point (in
     * surface-local coords) for its open state; the host maps the point into
     * pill space and feeds the active surface's pair to Ame. Left non-readonly
     * so a deriving surface can re-bind. Base default is off at the centre.
     */
    property string ameForm: "off"
    property point amePoint: Qt.point(width / 2, height / 2)

    readonly property bool active: open

    /**
     * Latched true once the open morph has first settled. The morphCloseness gate
     * is only there for the rest-to-surface open fade. A relayout inside an open
     * surface (a collapsible dropdown snapping its height into implicitHeight) also
     * jumps the pill's target geometry, so closeness craters and the whole surface
     * dims for one frame until the body height Behavior catches up. That one frame
     * is the flicker on the Display, Recorder and Appearance collapsibles. After
     * the surface has settled, hold full opacity and let the body morph alone do
     * the reveal. Reset on close so the next open still fades in.
     */
    property bool settled: false
    onOpenChanged: if (!open) settled = false
    onMorphClosenessChanged: if (open && morphCloseness > 0.92) settled = true

    anchors.fill: parent
    anchors.topMargin: mTop * s
    anchors.leftMargin: mLeft * s
    anchors.rightMargin: mRight * s
    anchors.bottomMargin: mBottom * s

    enabled: open
    // Le contenu suit la forme : visible au rythme de la taille à l'ouverture, effacé avant que la boîte ne rétrécisse.
    property real gate: open ? 1 : 0
    Behavior on gate { NumberAnimation { duration: Motion.ms(90) } }
    opacity: gate * (settled || !open ? 1 : Math.pow(morphCloseness, 1.3))
    // Verre liquide : le contenu arrive flou et devient net quand la forme se pose.
    layer.enabled: Motion.island && open && !settled && opacity > 0.01
    layer.effect: MultiEffect {
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 32
        blur: Math.max(0, Math.min(1, 1 - surface.morphCloseness))
    }
    visible: opacity > 0.01
}
