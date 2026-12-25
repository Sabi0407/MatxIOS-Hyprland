import QtQuick
import QtQuick.Effects
import "Singletons"

// Horloge HH:MM (et :SS en option) dont chaque chiffre défile quand il change (l'ancien monte et s'efface, le nouveau
// arrive d'en bas). Teinte en dégradé accent → accent2 (palette du fond d'écran, via matugen/pywal) répartie chiffre
// par chiffre ; halo flou dessous en verre liquide.
Item {
    id: clk
    property date now: new Date()
    property int pxSize: 160
    property string family: "Adwaita Sans"
    property color c1: "#b2c9df"
    property color c2: "#b2c9df"
    property bool glow: false
    property bool seconds: false
    readonly property string hh: Qt.formatDateTime(now, "HH")
    readonly property string mm: Qt.formatDateTime(now, "mm")
    readonly property string ss: Qt.formatDateTime(now, "ss")
    readonly property int secPx: Math.round(pxSize * 0.36)

    implicitWidth: content.width
    implicitHeight: content.height
    width: implicitWidth
    height: implicitHeight

    function mix(t) { return Qt.tint(c1, Qt.alpha(c2, t)); }

    FontMetrics { id: fm; font.family: clk.family; font.pixelSize: clk.pxSize; font.bold: true }
    FontMetrics { id: fmS; font.family: clk.family; font.pixelSize: clk.secPx; font.bold: true }

    component Digit: Item {
        id: d
        property string digit: "0"
        property string shown: digit
        property color tone: "white"
        property int px: clk.pxSize
        property int enterDelay: 0
        readonly property font f: Qt.font({ family: clk.family, pixelSize: px, bold: true })
        TextMetrics { id: dtm; text: "0"; font: d.f }
        FontMetrics { id: dfm; font: d.f }
        width: dtm.advanceWidth + Math.round(px * 0.1)
        height: Math.ceil(dfm.height * 1.02)
        clip: true
        Component.onCompleted: { cur.opacity = 0; enterTimer.start(); }
        Timer { id: enterTimer; interval: LockMotion.ms(d.enterDelay); onTriggered: roll.restart() }
        onDigitChanged: {
            if (digit === shown) return;
            old.text = shown;
            shown = digit;
            roll.restart();
        }
        Text { id: cur; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: d.shown; font: d.f; color: d.tone }
        Text { id: old; width: parent.width; horizontalAlignment: Text.AlignHCenter; opacity: 0; font: d.f; color: d.tone }
        ParallelAnimation {
            id: roll
            NumberAnimation { target: cur; property: "y"; from: d.height * 0.55; to: 0; duration: LockMotion.ms(620); easing.type: Easing.OutCubic }
            NumberAnimation { target: cur; property: "opacity"; from: 0; to: 1; duration: LockMotion.ms(480) }
            NumberAnimation { target: old; property: "y"; from: 0; to: -d.height * 0.55; duration: LockMotion.ms(460); easing.type: Easing.InCubic }
            NumberAnimation { target: old; property: "opacity"; from: 1; to: 0; duration: LockMotion.ms(340) }
        }
    }

    // Halo (verre liquide) : copie cachée des chiffres, rendue dans une couche puis floutée SOUS les chiffres nets
    // (les chiffres nets, eux, ne passent jamais par une couche : elle les déformait).
    Item {
        id: glowSrc
        width: content.width; height: content.height
        visible: false
        layer.enabled: clk.glow
        Row {
            spacing: row.spacing
            Repeater {
                model: [clk.hh.charAt(0), clk.hh.charAt(1), ":", clk.mm.charAt(0), clk.mm.charAt(1)]
                Item {
                    width: modelData === ":" ? Math.round(clk.pxSize * 0.24) : dtmG.advanceWidth + Math.round(clk.pxSize * 0.1)
                    height: Math.ceil(fm.height * 1.02)
                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: modelData; color: "white"
                           font: fm.font
                           y: modelData === ":" ? -Math.round(clk.pxSize * 0.04) : 0 }
                }
            }
        }
        TextMetrics { id: dtmG; text: "0"; font: fm.font }
    }
    MultiEffect {
        z: -1
        x: content.x; y: content.y; width: content.width; height: content.height
        visible: clk.glow
        source: glowSrc
        colorization: 1.0
        colorizationColor: clk.c1
        blurEnabled: true
        blur: 1.0
        blurMax: 48
        opacity: 0.42
    }

    Item {
        id: content
        width: row.width
        height: row.height
        Row {
            id: row
            spacing: Math.round(clk.pxSize * 0.01)
            Digit { digit: clk.hh.charAt(0); tone: clk.mix(0.0); enterDelay: 380 }
            Digit { digit: clk.hh.charAt(1); tone: clk.mix(0.33); enterDelay: 470 }
            Item {
                width: Math.round(clk.pxSize * 0.24); height: Math.ceil(fm.height * 1.02)
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: -Math.round(clk.pxSize * 0.04)
                    text: ":"; font: fm.font; color: clk.mix(0.5)      // fixe : plus de clignotement des deux points
                }
            }
            Digit { digit: clk.mm.charAt(0); tone: clk.mix(0.66); enterDelay: 590 }
            Digit { digit: clk.mm.charAt(1); tone: clk.mix(1.0); enterDelay: 680 }
            // Secondes : plus petites, posées sur la même ligne de base
            Item {
                visible: clk.seconds
                width: visible ? secRow.width + Math.round(clk.pxSize * 0.06) : 0
                height: Math.ceil(fm.height * 1.02)
                Row {
                    id: secRow
                    x: Math.round(clk.pxSize * 0.06)
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(fm.descent - fmS.descent)
                    opacity: 0.78
                    Digit { digit: clk.ss.charAt(0); px: clk.secPx; tone: clk.mix(1.0); enterDelay: 760 }
                    Digit { digit: clk.ss.charAt(1); px: clk.secPx; tone: clk.mix(1.0); enterDelay: 820 }
                }
            }
        }
    }
}
