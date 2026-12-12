pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import "../Singletons"

/**
 * Carte d'aperçu d'une capture (ApercuSurface dans l'île, carte flottante de Pill.qml en repli). Un seul dessin pour les trois
 * styles de l'île, bâti sur CardButton et les jetons Ui :
 *   - vignette à grand rayon, liseré de verre (GlassRim) en verre liquide, tonale en Material ;
 *   - pastille d'infos (dimensions · poids) posée sur la vignette ;
 *   - fine ligne de temps qui se vide jusqu'à la fermeture (gelée au survol, comme la carte) ;
 *   - « Annoter » en bouton principal plein, puis cinq boutons tonals ronds : Copier, Texte (OCR), Flouter, Épingler,
 *     Supprimer (rouge) ; au survol, la ligne du bas dit ce que fait le bouton.
 * Actions : Singletons/Shot.qml → island-shot.sh.
 */
Item {
    id: card

    property real s: 1

    width: parent ? parent.width : 0
    implicitHeight: col.implicitHeight

    property string hint: ""
    readonly property string fileName: Shot.path.length ? Shot.path.substring(Shot.path.lastIndexOf("/") + 1) : ""
    property string meta: ""

    function fmtSize(b) {
        var n = parseInt(b, 10);
        if (isNaN(n)) return "";
        if (n >= 1048576) return (n / 1048576).toFixed(1).replace(".", ",") + " Mo";
        return Math.max(1, Math.round(n / 1024)) + " Ko";
    }

    // Dimensions et poids du fichier, relus à chaque nouvelle capture (ou nouvelle version annotée).
    Process {
        id: info
        stdout: StdioCollector {
            onStreamFinished: {
                var p = String(this.text).trim().split("|");
                var parts = [];
                if (p[0]) parts.push(p[0]);
                var sz = card.fmtSize(p[1]);
                if (sz) parts.push(sz);
                card.meta = parts.join(" · ");
            }
        }
    }
    function refreshInfo() {
        if (!Shot.path.length) { card.meta = ""; return; }
        info.command = ["sh", "-c", "w=$(magick identify -format '%w × %h' \"$1[0]\" 2>/dev/null); s=$(stat -c %s \"$1\" 2>/dev/null); printf '%s|%s' \"$w\" \"$s\"", "_", Shot.path];
        info.running = true;
    }
    Component.onCompleted: refreshInfo()
    Connections {
        target: Shot
        function onRevChanged() { card.refreshInfo(); }
        function onTickChanged() { if (!Shot.hovered) barAnim.restart(); }
    }

    Column {
        id: col
        width: parent.width
        spacing: 10 * card.s

        ClippingRectangle {
            id: thumb
            width: parent.width
            height: Math.round(width * 0.52)
            radius: Ui.shape(20) * card.s
            color: Ui.tileOff

            Image {
                id: shot
                anchors.fill: parent
                anchors.margins: 5 * card.s
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                cache: false
                smooth: true
                sourceSize.width: 800
                source: Shot.path.length ? "file://" + Shot.path + "?r=" + Shot.rev : ""
            }

            // Reflet haut + liseré spéculaire du verre liquide.
            GlassHighlight { visible: Ui.liquid }
            GlassRim { radius: thumb.radius }

            // Pastille d'infos.
            Rectangle {
                visible: card.meta.length > 0
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: 9 * card.s
                height: 20 * card.s
                width: metaText.implicitWidth + 16 * card.s
                radius: height / 2
                color: Qt.alpha(Theme.cardBot, Ui.liquid ? 0.55 : 0.78)
                border.width: Ui.flat ? 0 : 1
                border.color: Ui.tileEdge
                Text {
                    id: metaText
                    anchors.centerIn: parent
                    text: card.meta
                    color: Ui.label1
                    font.family: Theme.font
                    font.pixelSize: 9.5 * card.s
                    font.features: { "tnum": 1 }
                }
            }

            // Ligne de temps : se vide jusqu'à la fermeture ; pleine et estompée tant que la carte est survolée.
            Rectangle {
                id: bar
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                height: 3 * card.s
                width: thumb.width
                radius: height / 2
                color: Theme.vermLit
                opacity: Shot.hovered ? 0.3 : 0.9
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                NumberAnimation on width {
                    id: barAnim
                    from: thumb.width
                    to: 0
                    duration: Math.max(2, Flags.shotPreviewSec) * 1000
                    easing.type: Easing.Linear
                    running: Shot.previewOpen && !Shot.hovered
                }
            }
            Connections {
                target: Shot
                function onHoveredChanged() { if (Shot.hovered) { barAnim.stop(); bar.width = thumb.width; } }
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                hoverEnabled: true
                onEntered: card.hint = "Ouvrir l'image"
                onExited: if (card.hint === "Ouvrir l'image") card.hint = ""
                onClicked: Shot.open()
            }
        }

        // Six boutons ronds identiques, répartis d'un bord à l'autre de la vignette. « Annoter » ne se distingue que par son
        // fond plein à l'accent ; au survol, la ligne du bas dit ce que fait chaque bouton.
        Row {
            id: actions
            width: parent.width
            readonly property real bh: 42 * card.s
            spacing: Math.max(6 * card.s, (width - 6 * bh) / 5)

            Repeater {
                model: [
                    { icon: "pencil", tip: "Annoter : flèches, cadres, texte, flou, numéros", act: 0, main: true },
                    { icon: "clipboard", tip: "Copier l'image", act: 1 },
                    { icon: "type", tip: "Copier le texte lu sur l'image (OCR)", act: 2 },
                    { icon: "eye-off", tip: "Flouter e-mails, adresses IP et jetons détectés", act: 3 },
                    { icon: "pin", tip: "Épingler à l'écran (glisser, molette = taille)", act: 4 },
                    { icon: "trash", tip: "Mettre à la corbeille", act: 5, bad: true }
                ]
                delegate: CardButton {
                    id: b
                    required property var modelData
                    s: card.s
                    primary: !!modelData.main
                    variant: modelData.main ? "" : "tonal"
                    icon: modelData.icon
                    // Icônes à la couleur d'accent de la palette (pywal / matugen) ; la corbeille reste rouge.
                    iconTint: modelData.main ? "transparent" : (modelData.bad ? Theme.stateBad : Theme.vermLit)
                    danger: !!modelData.bad
                    height: actions.bh
                    onClicked: [Shot.annotate, Shot.copy, Shot.text, Shot.blur, Shot.pin, Shot.remove][modelData.act]()
                    onHotChanged: card.hint = hot ? modelData.tip : (card.hint === modelData.tip ? "" : card.hint)
                }
            }
        }

        Text {
            width: parent.width
            text: card.hint.length ? card.hint : card.fileName
            color: card.hint.length ? Ui.label2 : Ui.faintText
            font.family: Theme.font
            font.pixelSize: 10 * card.s
            elide: Text.ElideMiddle
            horizontalAlignment: Text.AlignHCenter
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
    }
}
