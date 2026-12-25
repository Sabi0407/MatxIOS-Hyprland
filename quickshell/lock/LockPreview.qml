import QtQuick
import Quickshell

// Aperçu de l'écran de verrouillage dans Réglages › Verrouillage : le VRAI LockSurface (même code que `qs -c lock`)
// alimenté par les vraies données (palette, style, réseau, batterie, lecture en cours) mais avec un contexte factice :
// aucun PAM, aucune saisie, pas de focus clavier. Chargé par l'île (Loader), jamais par shell.qml du verrou.
Item {
    id: pv
    /** Fond de l'aperçu (image du fond d'écran), choisi par l'île. */
    property url wallSource: ""
    readonly property real stageW: 1280
    readonly property real stageH: 720
    implicitWidth: 720
    implicitHeight: width * stageH / stageW
    clip: true

    LockPalette { id: pvPal }
    LockStyle { id: pvSty }
    LockStatus { id: pvSt }
    QtObject {
        id: pvCtx
        property bool unlocking: false
        property bool busy: false
        property string buffer: ""
        property bool failed: false
        property int fails: 0
        property bool caps: false
        property string keyState: "touch"
        readonly property real startMs: Date.now() - 4 * 60000
        function poke() {}
        function submit() {}
        function checkCaps() {}
    }

    Item {
        width: pv.stageW
        height: pv.stageH
        scale: pv.width / pv.stageW
        transformOrigin: Item.TopLeft
        enabled: false
        Loader {
            anchors.fill: parent
            sourceComponent: !pvSty.loaded ? null : (pvSty.notch ? pvNotch : (pvSty.pill ? pvPill : pvClassic))
        }
        Component {
            id: pvPill
            LockSurfacePill { ctx: pvCtx; pal: pvPal; st: pvSt; sty: pvSty; preview: true; wallSource: pv.wallSource }
        }
        Component {
            id: pvNotch
            LockSurfaceNotch { ctx: pvCtx; pal: pvPal; st: pvSt; sty: pvSty; preview: true; wallSource: pv.wallSource }
        }
        Component {
            id: pvClassic
            LockSurface { ctx: pvCtx; pal: pvPal; st: pvSt; sty: pvSty; preview: true; wallSource: pv.wallSource }
        }
    }
}
