import QtQuick
import "../Singletons"

/**
 * Icône météo de l'île (GlyphIcon) avec une petite animation selon le temps
 * (Réglages › Météo › Dans l'île) : le soleil tourne lentement, la lune et
 * les nuages flottent, la pluie, la neige et l'orage tombent par à-coups.
 * L'animation ne tourne que si l'icône est visible.
 */
Item {
    id: wi

    property string name: "cloud"
    property color color: Theme.subtle
    property real stroke: 1.8

    /** Faux quand l'icône est « visible » mais cachée par l'opacité d'un conteneur (carte de survol au repos) :
     *  sans cela l'animation tourne en permanence et force un rendu à 60 images/s. */
    property bool live: true
    readonly property bool anim: Flags.weatherIconAnim && wi.visible && wi.live
    readonly property bool spins: wi.name === "sun"
    readonly property bool falls: wi.name === "cloud-rain" || wi.name === "cloud-snow" || wi.name === "cloud-lightning"

    GlyphIcon {
        id: glyph
        width: wi.width
        height: wi.height
        name: wi.name
        color: wi.color
        stroke: wi.stroke
        transformOrigin: Item.Center

        RotationAnimator on rotation {
            running: wi.anim && wi.spins
            from: 0
            to: 360
            duration: Motion.ms(24000)
            loops: Animation.Infinite
            onRunningChanged: if (!running) glyph.rotation = 0
        }
        SequentialAnimation on y {
            running: wi.anim && !wi.spins
            loops: Animation.Infinite
            onRunningChanged: if (!running) glyph.y = 0
            NumberAnimation { to: wi.falls ? wi.height * 0.08 : -wi.height * 0.07; duration: wi.falls ? 900 : 1800; easing.type: Easing.InOutSine }
            NumberAnimation { to: 0; duration: wi.falls ? 900 : 1800; easing.type: Easing.InOutSine }
        }
    }
}
