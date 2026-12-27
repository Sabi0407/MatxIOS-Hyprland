// Tuile d'icône commune au lanceur et au presse-papiers : même taille, même forme, même teinte par type de contenu.
import QtQuick
import "../Singletons"

/**
 * Une tuile carrée à coins arrondis qui contient, au choix : une icône d'appli du thème (`source`), un glyphe (`glyph`),
 * un monogramme teinté (`seed` : première lettre du nom, quand il n'y a ni icône ni glyphe), un aplat de couleur
 * (`swatch`, pastille de couleur copiée) ou une coche (`check`, copie réussie).
 *   Material        conteneur tonal (teinte à 20 %), glyphe de la teinte ;
 *   verre liquide   tuile façon iOS : dégradé de la teinte, liseré clair, reflet en haut, glyphe blanc.
 * `tint` transparent = tuile neutre. `lifted` : la tuile grossit d'un cran, en ressort (ligne sélectionnée).
 */
Item {
    id: tile

    property real s: 1
    /** Côté avant échelle `s`. */
    property real size: 28
    /** Rayon exact (avant échelle `s`) pour des coins concentriques avec la ligne qui porte la tuile ; -1 = forme d'origine. */
    property real corner: -1
    property color tint: "transparent"
    property bool lifted: false
    property string glyph: ""
    property bool forceMaterial: false
    property string source: ""
    property string seed: ""
    property color swatch: "transparent"
    property bool check: false
    property real glyphRatio: 0.52
    /** Sans tuile derrière une icône d'appli ou un glyphe : la case qui la porte sert déjà de fond. */
    property bool bare: false

    readonly property bool imageOk: img.status === Image.Ready
    readonly property bool swatchOn: swatch.a > 0
    readonly property bool useMono: !imageOk && glyph.length === 0 && !check && !swatchOn && letter.length > 0
    readonly property string letter: String(seed).replace(/[^A-Za-zÀ-ÿ0-9]/g, "").charAt(0).toUpperCase()
    readonly property color base: useMono ? Ui.seedTint(seed) : tint
    readonly property bool tinted: base.a > 0 && !imageOk && !swatchOn && !check
    readonly property color ink: check ? (Ui.material ? Theme.stateGood : "white")
        : tinted ? (Ui.material ? base : "white") : Theme.cream

    width: size * s
    height: size * s
    scale: lifted ? 1.08 : 1
    Behavior on scale { NumberAnimation { duration: Motion.ms(260); easing.type: Easing.OutBack; easing.overshoot: 1.8 } }

    Gradient {
        id: tintGrad
        GradientStop { position: 0.0; color: Qt.lighter(tile.base, 1.12) }
        GradientStop { position: 1.0; color: Qt.darker(tile.base, 1.45) }
    }

    Rectangle {
        anchors.fill: parent
        visible: !tile.bare || tile.useMono || tile.swatchOn || tile.check
        radius: tile.corner >= 0 ? tile.corner * tile.s : tile.height * (Ui.material ? 0.30 : 0.27)
        color: tile.swatchOn ? tile.swatch
            : tile.check ? (Ui.material ? Qt.alpha(Theme.stateGood, 0.28) : Theme.stateGood)
            : tile.tinted ? (Ui.material ? Qt.alpha(tile.base, tile.lifted ? 0.32 : 0.20) : "transparent")
            : (Ui.material ? Ui.tonal : Qt.rgba(1, 1, 1, 0.10))
        gradient: !Ui.material && tile.tinted ? tintGrad : null
        border.width: tile.swatchOn || !Ui.material ? 1 : 0
        border.color: tile.swatchOn ? Theme.frameBorder : Qt.rgba(1, 1, 1, tile.tinted ? 0.30 : 0.16)
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }
    // Verre : reflet fin en haut d'une tuile teintée.
    Rectangle {
        visible: !Ui.material && (tile.tinted || tile.check)
        anchors.top: parent.top
        anchors.topMargin: 1
        anchors.horizontalCenter: parent.horizontalCenter
        width: parent.width * 0.56
        height: 1
        radius: 0.5
        color: Qt.rgba(1, 1, 1, 0.45)
    }

    Image {
        id: img
        anchors.fill: parent
        anchors.margins: tile.bare ? 0 : tile.height * 0.16
        source: tile.source
        sourceSize.width: Math.round(tile.height * 1.5)
        sourceSize.height: Math.round(tile.height * 1.5)
        fillMode: Image.PreserveAspectFit
        asynchronous: true
        smooth: true
        visible: status === Image.Ready
    }
    GlyphIcon {
        anchors.centerIn: parent
        width: tile.height * tile.glyphRatio
        height: width
        visible: tile.check || (!tile.imageOk && !tile.swatchOn && tile.glyph.length > 0)
        name: tile.check ? "check" : tile.glyph
        color: tile.ink
        stroke: tile.check ? 2.2 : 1.8
        forceMaterial: tile.forceMaterial
    }
    Text {
        anchors.centerIn: parent
        visible: tile.useMono
        text: tile.letter
        color: tile.ink
        font.family: Theme.font
        font.pixelSize: tile.height * 0.46
        font.weight: Font.Bold
    }
}
