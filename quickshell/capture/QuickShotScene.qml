import QtQuick
import QtQuick.Effects
import "dynamique-island/Singletons"

/**
 * Fond du sélecteur de capture (partagé par les modes Zone/Texte et Fenêtre) : hors de la zone, l'écran figé flouté,
 * voilé à la teinte de la palette et assombri ; dans la zone, l'image nette ; contour fin à l'accent avec lueur douce.
 * Le flou n'arrive qu'une fois une zone posée (tant qu'on vise, l'écran reste net pour viser juste).
 * Shader : HyprQuickShot-scene.frag (recompiler avec qsb après modification).
 */
Item {
    id: scene

    /** Image figée de l'écran (FreezeScreen.frozenView). */
    property var sourceView: null
    /** Zone nette, en pixels de l'écran. */
    property real selX: 0
    property real selY: 0
    property real selW: 0
    property real selH: 0
    property real radius: 10
    property real dimOpacity: 0.3
    /** Voile d'accent dans la zone (mode Fenêtre). */
    property real fillAmt: 0
    property real outlineThickness: 1.6
    /** Flou hors zone : activé seulement quand une zone existe. */
    property bool blurOutside: true

    readonly property bool hasSel: selW > 0 && selH > 0
    property real blurAmt: hasSel && blurOutside ? 1 : 0
    Behavior on blurAmt { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
    property real glowAmt: hasSel ? 1 : 0
    Behavior on glowAmt { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

    // L'image figée arrive un peu après l'ouverture : le flou est recalculé une fois qu'elle est là (sinon il reste sur une image vide).
    readonly property bool ready: sourceView !== null && sourceView.hasContent
    onReadyChanged: if (ready) refresh.restart()
    Timer {
        id: refresh
        interval: 60
        onTriggered: {
            blurFx.source = null;
            blurFx.source = sharpTex;
            blurTex.scheduleUpdate();
        }
    }

    ShaderEffectSource {
        id: sharpTex
        sourceItem: scene.sourceView
        width: scene.width
        height: scene.height
        live: true
        // Pas « visible: false » (la texture resterait vide) : opacité quasi nulle, invisible à l'écran.
        opacity: 0.002
    }
    MultiEffect {
        id: blurFx
        source: sharpTex
        width: scene.width
        height: scene.height
        blurEnabled: true
        blur: 1.0
        blurMax: 44
        autoPaddingEnabled: false
    }
    // Le flou est lu comme une texture ; hideSource évite de l'afficher.
    ShaderEffectSource {
        id: blurTex
        sourceItem: blurFx
        width: scene.width
        height: scene.height
        hideSource: true
        live: true
        opacity: 0.002
    }

    ShaderEffect {
        anchors.fill: parent
        property variant sharp: sharpTex
        property variant blurred: blurTex
        property vector4d selectionRect: Qt.vector4d(scene.selX, scene.selY, scene.selW, scene.selH)
        property color accent: Qt.alpha(Dyn.primary, 0.95)
        readonly property color tintCol: Qt.darker(Dyn.primaryContainer, 1.5)
        property vector4d tint: Qt.vector4d(tintCol.r, tintCol.g, tintCol.b, 0.16)
        property vector2d screenSize: Qt.vector2d(scene.width, scene.height)
        property real radius: scene.radius
        property real dim: scene.dimOpacity
        property real blurAmt: scene.blurAmt
        property real glow: scene.glowAmt
        property real fill: scene.fillAmt
        property real outline: scene.outlineThickness
        property real hasSel: scene.hasSel ? 1 : 0
        fragmentShader: Qt.resolvedUrl("HyprQuickShot-scene.frag.qsb")
    }
}
