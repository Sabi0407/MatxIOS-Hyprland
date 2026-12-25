import QtQuick
import Quickshell
import "../Singletons"

/**
 * Bouton d'action des cartes, aperçus et fenêtres de l'île (Copier, Lancer, Films,
 * Synchroniser…), un seul dessin pour les trois modèles de style :
 *   Material       boutons M3 : plein (`filled` / `primary`), tonal (conteneur secondaire), contour
 *                  (`outlined`), texte (`text`), ou voile neutre par défaut ; couches d'état
 *                  (survol 8 %, appui 12 %), ondulation à l'appui, anneau de focus clavier ;
 *   Glass          contour fin, accent au survol ;
 *   Verre liquide  trois verres : standard (voile clair), teinté (`filled` : accent translucide) et
 *                  clair (`outlined` / `text` : presque transparent, liseré marqué) ; le bouton gonfle
 *                  de 3 % au survol (ressort) et un éclat suit le curseur.
 * `variant` : "" (défaut) | "filled" | "tonal" | "outlined" | "text". `primary` = `filled`.
 * `danger` : texte rouge au survol / bouton rouge. `armed` : danger confirmé (fond rouge). `dim` : indisponible.
 * Sans `label`, le bouton est rond (icône seule). `squared` : coins carrés arrondis. `stacked` : tuile,
 * icône au-dessus du libellé. `appIcon` : icône d'application du thème à la place du glyphe.
 */
Rectangle {
    id: btn

    property real s: 1
    property string label: ""
    property string icon: ""
    property string appIcon: ""
    property string variant: ""
    property bool primary: false
    property bool danger: false
    property bool armed: false
    property bool dim: false
    property bool squared: false
    /** Couleur imposée à l'icône (ex. l'accent de la palette) ; transparente = couleur automatique. */
    property color iconTint: "transparent"
    property bool stacked: false
    property real fontPx: Ui.fs.labelS
    property string fontFamily: Theme.font
    /** Largeur maximale (la pastille se tronque plutôt que de déborder de la carte). */
    property real maxWidth: 10000
    signal clicked()

    readonly property string kind: primary ? "filled" : variant
    readonly property bool filled: kind === "filled"
    readonly property bool hot: area.containsMouse && !dim
    readonly property bool iconOnly: label.length === 0
    readonly property color tint: danger ? Theme.stateBad : Theme.vermLit
    /** Couleur du contenu : texte sur fond plein en Material, clair ailleurs. */
    readonly property color ink: armed ? Theme.cream
        : filled && Ui.material ? (danger ? "#ffffff" : Ui.activeText)
        : kind === "tonal" && Ui.material ? Theme.cream
        : (hot || filled) ? (danger && hot ? Theme.stateBad : Theme.cream)
        : Ui.material ? Theme.subtle : Ui.label2

    activeFocusOnTab: !dim
    Keys.onReturnPressed: btn.clicked()
    Keys.onSpacePressed: btn.clicked()

    height: (stacked ? 56 : 30) * s
    width: iconOnly ? height : stacked ? Math.max(row.implicitWidth + 16 * s, 60 * s) : Math.min(row.implicitWidth + 22 * s, maxWidth)
    radius: stacked ? Ui.shape(14) * s : squared ? Ui.shape(10) * s : height / 2
    opacity: dim ? 0.4 : 1
    // Verre liquide : le bouton gonfle au survol, avec un ressort.
    readonly property real swellTarget: Ui.liquid && hot ? 1.03 : 1
    property real swell: swellTarget
    Behavior on swell { enabled: Ui.liquid && Motion.springs; SpringAnimation { spring: Motion.springK; damping: Motion.springDamp; epsilon: 0.001 } }
    scale: Ui.liquid ? swell : 1
    transform: PressScale { item: btn; pressed: area.pressed && !btn.dim }

    color: armed ? Qt.alpha(Theme.stateBad, hot ? 0.30 : 0.18)
        : Ui.material ? (
            filled ? (danger ? Theme.stateBad : (hot ? Qt.lighter(Ui.activeFill, 1.1) : Ui.activeFill))
            : kind === "tonal" ? Qt.tint(Ui.secondaryContainer, Qt.alpha(Theme.cream, area.pressed && !dim ? Ui.stPress : hot ? Ui.stHover : 0))
            : kind === "outlined" || kind === "text" ? Qt.alpha(Theme.cream, area.pressed && !dim ? Ui.stPress : hot ? Ui.stHover : 0)
            : Qt.alpha(Theme.cream, (0.10 + (area.pressed && !dim ? Ui.stPress : hot ? Ui.stHover : 0)) * Ui.depthK))
        : Ui.liquid ? (
            filled ? (hot ? Qt.alpha(tint, 0.55) : Ui.tileOn)
            : kind === "outlined" || kind === "text" ? (hot ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(1, 1, 1, 0.02))
            : kind === "tonal" ? Qt.tint(hot ? Ui.tileOffHover : Ui.tileOff, Qt.alpha(tint, 0.10))
            : (hot ? Ui.tileOffHover : Ui.tileOff))
        : filled ? Qt.alpha(tint, hot ? 0.30 : 0.18)
        : hot ? Qt.alpha(Theme.vermLit, 0.16) : "transparent"
    border.width: Ui.material ? (kind === "outlined" && !armed ? 1 : (armed ? 1 : 0)) : (kind === "text" && !Ui.liquid ? 0 : 1)
    border.color: armed ? Theme.stateBad
        : Ui.material ? Ui.outlineColor
        : filled ? (Ui.liquid ? Ui.tileOnEdge : Qt.alpha(tint, 0.55))
        : Ui.liquid ? (kind === "outlined" ? Qt.rgba(1, 1, 1, 0.34) : Ui.tileEdge)
        : hot ? Qt.alpha(tint, 0.45) : Theme.frameBorder
    Behavior on color { ColorAnimation { duration: Motion.fast } }

    // Éclat qui suit le curseur (verre liquide) : un disque de la hauteur du bouton, gardé à l'intérieur de la forme.
    Rectangle {
        visible: Ui.liquid && btn.hot
        width: btn.height * 0.9
        height: width
        radius: width / 2
        x: Math.max(btn.height * 0.05, Math.min(btn.width - width - btn.height * 0.05, area.mouseX - width / 2))
        y: (btn.height - height) / 2
        opacity: 0.22
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.alpha(Ui.sheen, 0.9) }
            GradientStop { position: 1.0; color: Qt.alpha(Ui.sheen, 0) }
        }
    }
    // Ondulation M3 à l'appui (couche d'état = la couleur du fond ci-dessus).
    MaterialRipple { id: ripple; visible: Ui.material && !btn.dim; radius: btn.radius; hovered: false }
    // Anneau de focus clavier (3 px).
    Rectangle {
        anchors.fill: parent
        anchors.margins: -3 * btn.s
        radius: btn.radius + 3 * btn.s
        color: "transparent"
        border.width: btn.visualFocus ? 2 * btn.s : 0
        border.color: Ui.focusRing
    }

    Grid {
        id: row
        anchors.centerIn: parent
        columns: btn.stacked ? 1 : 3
        // Icône seule : pas d'espacement (il décalait l'icône de la moitié de l'espacement vers la gauche dans les boutons ronds).
        spacing: btn.iconOnly ? 0 : (btn.stacked ? 5 : 6) * btn.s
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        Image {
            visible: btn.appIcon.length > 0
            width: 15 * btn.s
            height: 15 * btn.s
            sourceSize.width: Math.round(30 * btn.s)
            sourceSize.height: Math.round(30 * btn.s)
            fillMode: Image.PreserveAspectFit
            smooth: true
            source: btn.appIcon.length > 0 ? Quickshell.iconPath(btn.appIcon, true) : ""
        }
        GlyphIcon {
            visible: btn.appIcon.length === 0 && btn.icon.length > 0
            width: (btn.stacked ? 18 : btn.iconOnly ? 14 : 12) * btn.s
            height: width
            name: btn.icon
            color: btn.iconTint.a > 0 && !btn.filled && !btn.armed ? btn.iconTint
                : btn.filled || btn.armed || btn.hot || btn.kind === "tonal" ? btn.ink : Theme.iconDim
            stroke: 1.8
        }
        Text {
            visible: btn.label.length > 0
            width: Math.min(implicitWidth, btn.maxWidth - 44 * btn.s)
            elide: Text.ElideRight
            text: btn.label
            color: btn.ink
            font.family: btn.fontFamily
            font.pixelSize: btn.fontPx * btn.s
            font.weight: Font.DemiBold
            font.letterSpacing: Ui.material ? 0.1 : 0
        }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        enabled: !btn.dim
        cursorShape: Qt.PointingHandCursor
        onPressed: (m) => { if (Ui.material) ripple.play(m.x, m.y); btn.forceActiveFocus(Qt.MouseFocusReason); }
        onClicked: btn.clicked()
    }
}
