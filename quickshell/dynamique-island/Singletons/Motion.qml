pragma Singleton
import QtQuick
import Quickshell

Singleton {
    readonly property real mult: Flags.reduceMotion ? 0.4
        : Flags.islandMotion === "rapide" ? 0.7
        : Flags.islandMotion === "lente" ? 1.35 : 1
    readonly property int fast:     Math.round(140 * mult)
    readonly property int standard: Math.round(300 * mult)
    readonly property int morph:    Math.round(420 * mult)
    readonly property int shapeshift: Math.round(820 * mult)
    readonly property int glide:    Math.round(260 * mult)
    readonly property int heat:     Math.round(1100 * mult)
    /** Type de mouvement (Réglages › Fenêtres › Animations) : doux = amorti,
     *  rebond = léger dépassement puis retour, vif = départ sec. */
    readonly property int easeStandard: Flags.islandEasing === "rebond" ? Easing.OutBack
        : Flags.islandEasing === "vif" ? Easing.OutQuint
        : Flags.uiStyle !== "classic" ? Easing.OutQuint : Easing.OutCubic
    readonly property int easeMorph:    Easing.BezierSpline

    /**
     * Liquid morph curve, cubic-bezier(0.16, 1, 0.3, 1). Front-loaded like an
     * exponential chase but with a long, visible settle tail. Use with
     * easeMorph (BezierSpline).
     */
    /** Verre liquide : l'île s'ouvre façon Dynamic Island (dépasse à peine puis se pose), quel que soit le type de mouvement. */
    readonly property bool island: Flags.uiStyle === "classic" && Flags.glassEffect && !Flags.reduceMotion
    // Dépassement réduit le 22/12/2026 (1.2 → 1.1) : à peine 1 à 2 %, comme le ressort d'Hyprland en verre liquide (≈ 0,8).
    readonly property var morphCurve: island ? [0.3, 1.1, 0.45, 1, 1, 1]
        : Flags.islandEasing === "rebond" ? [0.34, 1.4, 0.64, 1, 1, 1]
        : Flags.islandEasing === "vif" ? [0.2, 0.9, 0.1, 1, 1, 1] : [0.16, 1, 0.3, 1, 1, 1]
    /** Ouverture d'une notification façon Dynamic Island d'Apple : ressort doux (léger dépassement puis retour), un peu plus long qu'un morph ordinaire. */
    readonly property var toastCurve: [0.34, 1.32, 0.64, 1, 1, 1]
    readonly property int toastMorph: Math.round(520 * mult)
    readonly property real rSmall: 7
    readonly property real rTile:  13

    /** Durée en dur à garder telle quelle au réglage normal, mais qui suit « Animations » (rapide / lente / mouvement réduit). */
    function ms(n) { return Math.round(n * mult); }
    /** Durées des animations de changement d'écran (ScreenZoom, DisplayFx) : vitesse choisie dans Réglages › Bureau, en plus du réglage général. */
    function fx(n) { return Math.round(n * mult * Flags.displaySpeedMult); }

    // ── Material Design 3 : paliers de durée (court 50–200, moyen 250–400, long 450–600 ms), suivent « Animations ».
    readonly property int short1: ms(50)
    readonly property int short2: ms(100)
    readonly property int short3: ms(150)
    readonly property int short4: ms(200)
    readonly property int medium1: ms(250)
    readonly property int medium2: ms(300)
    readonly property int medium3: ms(350)
    readonly property int medium4: ms(400)
    readonly property int long1: ms(450)
    readonly property int long2: ms(500)
    readonly property int long3: ms(550)
    readonly property int long4: ms(600)
    /** Courbes M3 (BezierSpline) : emphasized (entrée), emphasized accelerate (sortie), standard. */
    readonly property var curveEmphasized: [0.05, 0.7, 0.1, 1.0, 1, 1]
    readonly property var curveEmphasizedAccel: [0.3, 0.0, 0.8, 0.15, 1, 1]
    readonly property var curveStandard: [0.2, 0.0, 0.0, 1.0, 1, 1]
    // ── Verre liquide : ressorts (raideur, amortissement) à la place des courbes ; coupés en mouvement réduit.
    readonly property bool springs: !Flags.reduceMotion
    readonly property real springK: 3.4
    // Verre liquide : plus amorti (0,42 au lieu de 0,30, 22/12/2026) pour un léger rebond façon Apple, accordé à Hyprland.
    readonly property real springDamp: Flags.uiStyle === "classic" ? 0.42 : 0.30

    /** Looping scan/pairing breath pulse. */
    readonly property int pulse: Math.round(420 * mult)
}
