import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Fond commun des petites bulles-capsules accrochées au pill (
 * partage d'écran, réseau, Jellyfin, décompte Jellysync) : même dégradé,
 * même bord noir et même apparition que wifiBubble / recBubble. `restH` =
 * hauteur du pill au repos, pour rester centrée sur lui quand il s'ouvre.
 */
Rectangle {
    id: cap

    property real s: 1
    property real restH: 0
    property bool shown: false
    /** Opacité minimale du fond (0 = celle du pill) : une bulle dépliée la monte pour rester lisible sur un fond translucide. */
    property real minFill: 0
    /** Rang attribué par le placement de Pill.qml (pill.flowPos) : 0 = à
     *  hauteur de l'horloge, 1 = rang de débordement juste en dessous. */
    property int row: 0
    /** Survol de la bulle, lu par Pill.qml : le placement ne bouge pas une
     *  bulle pendant qu'on la survole. */
    readonly property bool capHovered: capHover.hovered
    HoverHandler { id: capHover }

    /** Affichage « Bande » (simple ou complète) : les bulles s'alignent sur la pilule, collées au bord haut,
     *  coins du haut plats et même hauteur. Hors Bande, rien ne change (26 px, arrondi complet). */
    readonly property bool strip: Flags.mainDisplay === "stripmin"
    /** Hauteur de repos de la bulle (les bulles qui s'ouvrent l'ajoutent à leur contenu). */
    /** Bulle à la taille des bulles rondes quand l'affichage Bubble est actif. */
    property bool bigger: false
    readonly property real baseH: strip && restH > 0 ? restH : (bigger && Flags.mainDisplay === "minimal" ? 30 : (Ui.liquid ? 28 : 26)) * s
    anchors.top: parent ? parent.top : undefined
    /** Reste affichée (taille et place normales) quand l'île se replie (masquage automatique) : le survol déplie la bulle sans faire sortir l'île, comme le débit VPN. */
    property bool keepOnHide: false
    readonly property real hideSc: keepOnHide && parent && parent.hideScale !== undefined ? Math.max(0.1, parent.hideScale) : 1
    readonly property real hideSh: keepOnHide && parent && parent.hideShift !== undefined ? parent.hideShift : 0
    transform: [
        Scale {
            origin.x: cap.parent ? cap.parent.width / 2 - cap.x : 0
            origin.y: -cap.y
            xScale: 1 / cap.hideSc
            yScale: xScale
        },
        Translate { y: -cap.hideSh / cap.hideSc }
    ]
    /** Décalage vertical libre (éventail de la pile d'activités), animé :
     *  les bulles glissent depuis la pile quand elle s'ouvre. */
    property real dy: 0
    Behavior on dy { NumberAnimation { duration: Motion.standard; easing.type: Motion.easeStandard } }
    anchors.topMargin: (strip ? 0 : restH / 2 - baseH / 2) + row * 34 * s + dy
    height: baseH
    radius: baseH / 2
    topLeftRadius: strip && !bare && row === 0 ? 0 : radius
    topRightRadius: strip && !bare && row === 0 ? 0 : radius
    /** Masquée avec l'île (masquage automatique) : les bulles de transfert (Jellysync, torrents…) s'effacent quand l'île se replie. */
    property bool masked: false
    visible: opacity > 0.01
    opacity: shown && !masked ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Motion.standard } }
    /** Sans fond ni bord : la bulle se lit comme du texte posé dans la barre (Bande). */
    property bool bare: false
    /** Liseré de verre liquide (GlassRim) : faux = bulle sans contour (débit internet, 12/12/2026). */
    property bool rim: true
    border.width: Ui.flat ? 0 : (bare ? 0 : 1.5)
    border.color: Ui.liquid ? "transparent" : Ui.edge
    /** Style Material : la FORME de la bulle ondule (bord qui rentre et sort), y compris au survol.
     *  `waveAnimated` fait avancer l'onde (activité en cours) ; sinon elle reste figée (aucun redessin continu). */
    readonly property bool wavy: Ui.wavy && !bare
    property bool waveAnimated: false
    property real waveAmp: wavy && shown ? 1.3 * s : 0
    Behavior on waveAmp { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    readonly property bool waving: waveAmp > 0.02
    WavyShape {
        anchors.fill: parent
        visible: cap.waving
        s: cap.s
        radius: cap.radius
        fill: Ui.fillTop
        amp: cap.waveAmp
        animated: cap.waveAnimated
    }
    /** Alerte (ex. VPN voulu mais coupé) : en Material, contour ondulé de la couleur d'alerte à la place du liseré rond. */
    property bool alertWave: false
    property color alertTint: Theme.stateBad
    WavyOutline {
        z: 1
        anchors.fill: parent
        visible: Ui.material && cap.alertWave && !cap.bare && cap.width > 8
        s: cap.s
        radius: cap.radius
        tint: cap.alertTint
        strokeWidth: 1.6
        amp: 0.9
        animated: true
    }
    GlassRim { visible: cap.rim && Ui.liquid && !cap.bare && width > 8 && height > 8 }
    /** Material : couche d'état + ondulation qui part du curseur au survol (équivalent du balayage lumineux du verre liquide). */
    MaterialRipple {
        id: matRipple
        visible: Ui.material && !cap.bare && cap.width > 8
        radius: cap.radius
        topLeftRadius: cap.topLeftRadius
        topRightRadius: cap.topRightRadius
        hovered: cap.capHovered
        stateAlpha: Theme.deep ? 0 : 0.10
    }
    Gradient {
        id: capGlass
        GradientStop { position: 0.0; color: (Ui.material ? Ui.fillTop : (Ui.liquid ? Ui.veil(Theme.cardTop, Ui.wallTop, 0.10, Math.max(Ui.fillAlpha, cap.minFill), 0.05) : Qt.alpha(Theme.cardTop, Math.max(Ui.fillAlpha, cap.minFill)))) }
        GradientStop { position: 1.0; color: Ui.material ? Ui.fillTop : (Ui.liquid ? Ui.veil(Theme.cardBot, Ui.wallTop, 0.06, Math.max(Ui.fillAlpha, cap.minFill), 0) : Qt.alpha(Theme.cardBot, Math.max(Ui.fillAlpha, cap.minFill))) }
    }
    // Forme ondulée : c'est WavyShape qui peint le fond (le rectangle redevient visible dès que l'onde est à plat).
    color: "transparent"
    gradient: (bare || waving) ? null : capGlass

    /** Ombre douce sous la bulle (verre liquide) : la profondeur la détache du fond flouté. Les bulles qui rognent leur contenu (clip) la gardent dans un conteneur interne. */
    // Ombre dessinée à part, derrière la bulle : un calque (layer) sur toute la bulle rasterisait son texte et le rendait flou / pixelisé.
    RectangularShadow {
        z: -1
        visible: Ui.liquid && !cap.bare && cap.visible
        anchors.fill: parent
        radius: cap.radius
        offset: Qt.vector2d(0, 3)
        blur: 12
        color: Qt.rgba(0, 0, 0, 0.30)
    }

    /** Balayage lumineux au survol (verre liquide) : une bande claire traverse la partie droite de la bulle, sans toucher aux bouts arrondis. */
    property real sheenP: 0
    onCapHoveredChanged: {
        if (!capHovered || bare) return;
        if (Ui.liquid) sheenAnim.restart();
        else if (Ui.material) matRipple.play(capHover.point.position.x, capHover.point.position.y);
    }
    NumberAnimation { id: sheenAnim; target: cap; property: "sheenP"; from: 0; to: 1; duration: Motion.ms(700); easing.type: Easing.InOutQuad }
    Rectangle {
        id: sheenBand
        readonly property real span: Math.max(0, cap.width - 2 * cap.radius - width)
        visible: Ui.liquid && !cap.bare && cap.sheenP > 0 && cap.sheenP < 1 && span > 0
        x: cap.radius + cap.sheenP * span
        y: 2 * cap.s
        width: 26 * cap.s
        height: cap.height - 4 * cap.s
        rotation: 0
        opacity: Math.sin(cap.sheenP * Math.PI) * 0.9
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.alpha(Ui.sheen, 0) }
            GradientStop { position: 0.5; color: Qt.alpha(Ui.sheen, 0.45) }
            GradientStop { position: 1.0; color: Qt.alpha(Ui.sheen, 0) }
        }
    }
}
