import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Widgets
import "dynamique-island/Singletons"
import "dynamique-island/components"

/**
 * Capture épinglée à l'écran (island-shot.sh pin <fichier>) : une petite carte flottante au-dessus de tout, à garder sous les
 * yeux le temps de recopier une info ou de comparer. Une instance par épingle (SHOTPIN_PATH = image, SHOTPIN_MON = écran,
 * SHOTPIN_OFF = décalage pour ne pas empiler deux épingles au même endroit).
 *   glisser          déplacer
 *   molette          agrandir / réduire
 *   Maj + molette    transparence
 *   clic droit ou ×  fermer ; double clic : ouvrir l'image
 */
PanelWindow {
    id: win

    readonly property string imgPath: Quickshell.env("SHOTPIN_PATH") || ""
    readonly property string monName: Quickshell.env("SHOTPIN_MON") || ""
    readonly property int off: parseInt(Quickshell.env("SHOTPIN_OFF") || "0", 10) || 0
    readonly property int pad: 18

    screen: {
        for (const s of Quickshell.screens)
            if (s.name === win.monName)
                return s;
        return Quickshell.screens[0];
    }

    /** Facteur de zoom ; 1 = largeur de départ (420 px au plus). */
    property real zoom: 1
    readonly property real baseW: img.implicitWidth > 0 ? Math.min(420, img.implicitWidth) : 320
    readonly property real ratio: img.implicitWidth > 0 ? img.implicitHeight / img.implicitWidth : 0.6
    readonly property real cardW: Math.max(120, Math.min(1400, baseW * zoom))
    readonly property real cardH: cardW * ratio

    property real marginLeft: 60 + off
    property real marginTop: 90 + off
    property real fade: 0.96

    anchors { left: true; top: true }
    margins { left: Math.round(win.marginLeft); top: Math.round(win.marginTop) }
    implicitWidth: Math.round(cardW) + 2 * pad + 12
    implicitHeight: Math.round(cardH) + 2 * pad + 12
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    WlrLayershell.namespace: "shot-pin"

    Item {
        id: stage
        anchors.fill: parent
        opacity: win.fade

        Rectangle {
            id: card
            x: win.pad
            y: win.pad
            width: Math.round(win.cardW) + 12
            height: Math.round(win.cardH) + 12
            radius: 18
            color: Qt.alpha(Theme.cardBot, 0.94)
            border.width: 1
            border.color: Qt.alpha(Theme.vermLit, hover.hovered ? 0.55 : 0.28)
            Behavior on border.color { ColorAnimation { duration: 140 } }
            layer.enabled: true
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#000000"
                shadowOpacity: 0.55
                shadowBlur: 0.9
                shadowVerticalOffset: 5
            }

            ClippingRectangle {
                anchors.fill: parent
                anchors.margins: 6
                radius: 13
                color: "transparent"
                Image {
                    id: img
                    anchors.fill: parent
                    source: win.imgPath.length ? "file://" + win.imgPath : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    cache: false
                }
            }

            // Reflet du haut, comme les cartes de l'île en verre liquide.
            Rectangle {
                anchors.fill: parent
                anchors.margins: 1
                radius: 17
                color: "transparent"
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.10)
            }

            HoverHandler { id: hover }

            MouseArea {
                id: drag
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property point start
                property real ox
                property real oy
                cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                onPressed: (m) => {
                    if (m.button === Qt.RightButton) { Qt.quit(); return; }
                    start = mapToGlobal(m.x, m.y);
                    ox = win.marginLeft;
                    oy = win.marginTop;
                }
                onPositionChanged: (m) => {
                    if (!(m.buttons & Qt.LeftButton)) return;
                    const g = mapToGlobal(m.x, m.y);
                    win.marginLeft = Math.max(0, ox + g.x - start.x);
                    win.marginTop = Math.max(0, oy + g.y - start.y);
                }
                onDoubleClicked: { Quickshell.execDetached(["xdg-open", win.imgPath]); }
                onWheel: (w) => {
                    if (w.modifiers & Qt.ShiftModifier)
                        win.fade = Math.max(0.25, Math.min(1, win.fade + (w.angleDelta.y > 0 ? 0.06 : -0.06)));
                    else
                        win.zoom = Math.max(0.3, Math.min(3.2, win.zoom * (w.angleDelta.y > 0 ? 1.08 : 1 / 1.08)));
                }
            }

            // Bouton fermer, visible au survol.
            Rectangle {
                id: closeBtn
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 10
                width: 26
                height: 26
                radius: 13
                color: closeArea.containsMouse ? Qt.alpha(Theme.stateBad, 0.85) : Qt.alpha(Theme.cardBot, 0.82)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.16)
                opacity: hover.hovered ? 1 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Behavior on color { ColorAnimation { duration: 120 } }
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 12
                    height: 12
                    name: "close"
                    color: Theme.cream
                    stroke: 2
                }
                MouseArea {
                    id: closeArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.quit()
                }
            }
        }
    }
}
