pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../lib/calcpad.js" as Pad

/**
 * Fenêtre « Calculatrice » (lanceur, IPC calculatorWindow) : une vraie calculatrice à touches, en plus du calcul rapide
 * du lanceur. Deux visages, suivant l'interrupteur de style :
 *   Material       : carte d'affichage (ligne « 12 × 7 = » au-dessus du résultat), touches arrondies en tons Material
 *                    (chiffres neutres, AC ± % en ton tertiaire, opérations en ton secondaire, = en couleur d'accent), formes qui se
 *                    resserrent à l'appui ;
 *   Verre liquide  : celle de macOS / iOS : gros résultat fin à droite, touches gris sombre, fonctions gris clair, opérations
 *                    orange (blanche avec le chiffre orange tant qu'elle attend le second nombre), pastille rouge de fermeture.
 * Le moteur est lib/calcpad.js (testé à part) ; ici, seulement l'affichage et le clavier.
 *   chiffres, . ou , · + − * / (aussi x et :) · Entrée ou = · % · Retour arrière efface un chiffre · Suppr ou C remet à zéro ·
 *   Ctrl+C copie le résultat (clic sur l'affichage aussi) · Ctrl+V colle un nombre · Échap ferme
 */
Rectangle {
    id: win

    // Échelle auto selon la taille de la fenêtre (redimensionnable)
    property real s: Math.max(0.8, Math.min(1.7, Math.min(width / 340, height / 560)))
    signal closeRequested()

    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }

    readonly property bool mat: Ui.material
    readonly property real pad: (mat ? 18 : 16) * s
    readonly property real gap: (mat ? 10 : 8) * s
    readonly property real headH: (mat ? 56 : 34) * s
    readonly property real dispH: (mat ? 128 : 112) * s
    readonly property real cw: (padArea.width - 3 * gap) / 4
    readonly property real ch: (padArea.height - 4 * gap) / 5

    /** État du moteur (voir lib/calcpad.js). */
    property var st: Pad.init()
    /** Touche enfoncée au clavier : sa touche à l'écran s'enfonce un instant aussi. */
    property string flashKey: ""
    property bool copied: false
    readonly property bool canBack: !st.fresh && !st.err && st.cur !== "0"

    // Disposition : lignes de touches ; « 0 » occupe deux colonnes.
    readonly property var keys: {
        var rows = [["C", "neg", "pct", "/"], ["7", "8", "9", "*"], ["4", "5", "6", "-"], ["1", "2", "3", "+"], ["0", ".", "="]];
        var kind = { "C": "func", "neg": "func", "pct": "func", "/": "op", "*": "op", "-": "op", "+": "op", "=": "eq" };
        var out = [];
        for (var r = 0; r < rows.length; r++) {
            var col = 0;
            for (var c = 0; c < rows[r].length; c++) {
                var k = rows[r][c];
                var span = k === "0" ? 2 : 1;
                out.push({ k: k, kind: kind[k] || "digit", row: r, col: col, span: span });
                col += span;
            }
        }
        return out;
    }

    function labelOf(k) {
        if (k === "C") return Pad.clearLabel(win.st);
        if (k === "neg") return "±";
        if (k === "pct") return "%";
        if (k === "/") return "÷";
        if (k === "*") return "×";
        if (k === "-") return "−";
        if (k === ".") return ",";
        return k;
    }

    function press(k) {
        win.st = Pad.press(win.st, k);
        win.flashKey = k;
        flashTimer.restart();
    }
    Timer { id: flashTimer; interval: 110; onTriggered: win.flashKey = "" }

    function copyValue() {
        var t = Pad.valueText(win.st);
        if (t === "") return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "_", t]);
        win.copied = true;
        copiedTimer.restart();
    }
    Timer { id: copiedTimer; interval: 1200; onTriggered: win.copied = false }

    Process {
        id: pasteProc
        command: ["wl-paste", "-n"]
        stdout: StdioCollector { onStreamFinished: win.st = Pad.paste(win.st, this.text) }
    }

    focus: true
    Keys.onPressed: (e) => {
        var ctrl = e.modifiers & Qt.ControlModifier;
        if (e.key === Qt.Key_Escape) win.closeRequested();
        else if (ctrl && e.key === Qt.Key_C) win.copyValue();
        else if (ctrl && e.key === Qt.Key_V) pasteProc.running = true;
        else if (ctrl) return;
        else if (e.key === Qt.Key_Backspace) win.press("back");
        else if (e.key === Qt.Key_Delete) win.st = Pad.init();
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.press("=");
        else {
            var k = Pad.keyFromText(e.text);
            if (k === "") return;
            win.press(k);
        }
        e.accepted = true;
    }

    // ── Une touche
    component Key: Item {
        id: k
        required property var modelData
        readonly property string kid: modelData.k
        readonly property string kind: modelData.kind
        readonly property int span: modelData.span
        readonly property bool active: kind === "op" && Pad.pendingOp(win.st) === kid
        readonly property bool down: ka.pressed || win.flashKey === kid
        readonly property bool hot: ka.containsMouse

        x: modelData.col * (win.cw + win.gap)
        y: modelData.row * (win.ch + win.gap)
        width: win.cw * span + win.gap * (span - 1)
        height: win.ch
        scale: k.down ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

        Rectangle {
            id: face
            anchors.fill: parent
            // Material : pilule au repos, forme qui se resserre à l'appui. Verre liquide : rectangle arrondi de macOS.
            radius: win.mat ? height * (k.down ? 0.2 : (k.kind === "digit" ? 0.38 : 0.5)) : height * 0.3
            Behavior on radius { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            border.width: win.mat || k.kind === "op" || k.kind === "eq" ? 0 : 1
            border.color: Qt.rgba(1, 1, 1, 0.10)
            color: win.mat ? win.matFace(k.kind, k.active, k.hot, k.down) : win.glassFace(k.kind, k.active, k.hot, k.down)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
        Text {
            anchors.centerIn: parent
            text: win.labelOf(k.kid)
            color: win.mat ? win.matText(k.kind, k.active) : win.glassText(k.kind, k.active)
            font.family: Theme.fontUi
            font.pixelSize: (k.kid === "C" ? 20 : (win.mat ? 23 : 25)) * win.s
            font.weight: win.mat ? Font.Medium : Font.Normal
        }
        MouseArea {
            id: ka
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: win.press(k.kid)
        }
    }

    readonly property color glassOrange: "#ff9f0a"
    readonly property color onSecondary: Ui.secondary.hslLightness > 0.55 ? "#1d1814" : "#ffffff"

    function glassFace(kind, active, hot, down) {
        if (kind === "op" || kind === "eq") {
            if (active) return "#ffffff";
            return down ? Qt.lighter(glassOrange, 1.18) : (hot ? Qt.lighter(glassOrange, 1.07) : glassOrange);
        }
        var base = kind === "func" ? 0.28 : 0.17;
        return Qt.rgba(1, 1, 1, base + (down ? 0.14 : (hot ? 0.06 : 0)));
    }
    function glassText(kind, active) { return active ? glassOrange : "#ffffff"; }

    function matFace(kind, active, hot, down) {
        var c;
        if (kind === "eq") c = Ui.tileOn;
        else if (kind === "op") c = active ? Ui.secondary : Ui.secondaryContainer;
        else if (kind === "func") c = Ui.tertiaryContainer;
        else c = Qt.tint(Ui.surface, Ui.tonal);
        return down ? Qt.lighter(c, 1.22) : (hot ? Qt.lighter(c, 1.1) : c);
    }
    function matText(kind, active) {
        if (kind === "eq") return Ui.tileOnText;
        if (kind === "op" && active) return onSecondary;
        return Theme.bright;
    }

    // ── En-tête : titre (Material) ou pastille rouge de fermeture (verre liquide, comme macOS)
    Item {
        id: head
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: win.headH

        AppTitle {
            visible: win.mat
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            s: win.s
            icon: "calculator"
            title: "Calculatrice"
        }
        Rectangle {
            id: closeDot
            visible: !win.mat
            x: win.pad - 2 * win.s
            anchors.verticalCenter: parent.verticalCenter
            width: 13 * win.s
            height: width
            radius: width / 2
            color: "#ff5f57"
            border.width: 1
            border.color: Qt.rgba(0, 0, 0, 0.18)
            GlyphIcon {
                anchors.centerIn: parent
                width: 7 * win.s
                height: 7 * win.s
                visible: closeArea.containsMouse
                name: "close"
                stroke: 2.4
                color: "#4d0000"
            }
            MouseArea {
                id: closeArea
                anchors.fill: parent
                anchors.margins: -5 * win.s
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: win.closeRequested()
            }
        }
    }

    // ── Affichage
    Rectangle {
        id: disp
        x: win.pad
        y: win.headH
        width: parent.width - 2 * win.pad
        height: win.dispH
        radius: 28 * win.s
        color: win.mat ? Ui.card : "transparent"

        WinBtn {
            s: win.s
            x: win.mat ? 12 * win.s : -4 * win.s
            y: win.mat ? 12 * win.s : 0
            visible: win.mat || win.canBack
            icon: "backspace"
            tip: "Effacer un chiffre"
            keys: "Retour arrière"
            dim: !win.canBack
            tipAt: "below"
            onClicked: win.press("back")
        }
        // Ligne du dessus : « 12 × 7 = » (Material) ; « Copié » un instant après une copie.
        Text {
            anchors.right: parent.right
            anchors.rightMargin: (win.mat ? 20 : 4) * win.s
            anchors.top: parent.top
            anchors.topMargin: (win.mat ? 16 : 6) * win.s
            width: parent.width - 90 * win.s
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideLeft
            text: win.copied ? "Copié" : (win.mat ? Pad.exprText(win.st) : "")
            color: win.copied ? Ui.secondary : Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 14 * win.s
        }
        Text {
            id: result
            anchors.right: parent.right
            anchors.rightMargin: (win.mat ? 20 : 4) * win.s
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (win.mat ? 14 : 4) * win.s
            width: parent.width - (win.mat ? 40 : 8) * win.s
            // Hauteur fixe + alignement bas : un long nombre réduit (HorizontalFit) reste sur la même ligne de base.
            height: (win.mat ? 62 : 82) * win.s
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignBottom
            text: Pad.shown(win.st)
            color: win.st.err ? Theme.stateBad : Theme.bright
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 22 * win.s
            font.family: Theme.fontUi
            font.pixelSize: (win.mat ? 52 : 70) * win.s
            font.weight: win.mat ? Font.Normal : Font.Light
        }
        MouseArea {
            anchors.fill: result
            cursorShape: Qt.PointingHandCursor
            onClicked: win.copyValue()
        }
    }

    // ── Clavier
    Item {
        id: padArea
        x: win.pad
        y: win.headH + win.dispH + win.gap
        width: parent.width - 2 * win.pad
        height: parent.height - y - win.pad
        Repeater {
            model: win.keys
            delegate: Key {}
        }
    }
}
