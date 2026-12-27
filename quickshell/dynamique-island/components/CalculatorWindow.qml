pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"
import "../lib/calcpad.js" as Pad
import "../lib/convert.js" as Convert

/**
 * Fenêtre « Calculatrice » (lanceur, IPC calculatorWindow), refaite le 22/12/2026 :
 *   · saisie d'une expression entière avec priorité des opérations et parenthèses, résultat en direct en gris (lib/calcpad.js) ;
 *   · historique des calculs (Ctrl+H), gardé entre deux ouvertures : un clic reprend le résultat ;
 *   · mode scientifique dépliable (Ctrl+2) : ( ) x² xʸ √ π ln log sin cos tan e, angles en degrés ;
 *   · conversions (Ctrl+3) d'unités et de devises (lib/convert.js, taux BCE du lanceur dans ~/.cache/dynamique-island/fx.json) ;
 *   · un clic sur le résultat ou la conversion le copie (pastille « Copié »).
 * Deux visages : Material = calculatrice d'Android 16 (touches rondes qui se resserrent à l'appui, tons Material) ;
 * verre liquide = calculatrice d'iOS 26 (touches rondes, opérations orange) ; plus de pastille de fermeture (Échap ou Super+X).
 * Clavier : chiffres , . + − * / ^ ( ) % · x et : · Entrée ou = · Retour arrière · Suppr ou C · Ctrl+C / Ctrl+V · Échap.
 */
Rectangle {
    id: win

    property real s: Math.max(0.8, Math.min(1.7, Math.min(width / 360, height / 660)))
    signal closeRequested()

    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }

    readonly property bool mat: Ui.material
    readonly property real pad: (mat ? 18 : 16) * s
    readonly property real gap: (mat ? 10 : 9) * s
    readonly property real headH: (mat ? 58 : 46) * s
    readonly property real dispH: (mat ? 150 : 138) * s
    property real convH: win.convOn ? 96 * s : 0
    Behavior on convH { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }

    /** État du moteur (voir lib/calcpad.js). */
    property var st: Pad.init()
    property string flashKey: ""
    property bool copied: false
    readonly property bool canBack: !st.err && (st.toks.length > 0)

    // Préférences gardées entre deux ouvertures
    property bool sciOn: Ui.foldOf("calc/sci", false)
    property bool convOn: Ui.foldOf("calc/conv", false)
    property bool histOn: false
    onSciOnChanged: Ui.setFold("calc/sci", win.sciOn)
    onConvOnChanged: Ui.setFold("calc/conv", win.convOn)

    // ── Touches ────────────────────────────────────────────────────────────────────────────────────────────────────
    readonly property var sciRows: [["(", ")", "sq", "^"], ["sqrt", "pi", "ln", "log"], ["sin", "cos", "tan", "e"]]
    readonly property var basicRows: [["C", "neg", "pct", "/"], ["7", "8", "9", "*"], ["4", "5", "6", "-"], ["1", "2", "3", "+"], ["0", ".", "="]]
    /** Hauteur relative d'une rangée scientifique (plus basse que les chiffres). */
    readonly property real sciW: 0.7
    readonly property real unitH: (padArea.height - win.gap * ((win.sciOn ? 3 : 0) + 4)) / (5 + (win.sciOn ? 3 * win.sciW : 0))
    readonly property real cw: (padArea.width - 3 * gap) / 4
    readonly property var keys: {
        var kind = { "C": "func", "neg": "func", "pct": "func", "/": "op", "*": "op", "-": "op", "+": "op", "=": "eq" };
        var out = [], y = 0, rows = (win.sciOn ? win.sciRows : []).concat(win.basicRows);
        for (var r = 0; r < rows.length; r++) {
            var sci = win.sciOn && r < 3, h = win.unitH * (sci ? win.sciW : 1), col = 0;
            for (var c = 0; c < rows[r].length; c++) {
                var k = rows[r][c], span = k === "0" ? 2 : 1;
                out.push({ k: k, kind: sci ? "sci" : (kind[k] || "digit"), y: y, h: h, col: col, span: span });
                col += span;
            }
            y += h + win.gap;
        }
        return out;
    }
    function labelOf(k) {
        var map = { "C": "AC", "neg": "±", "pct": "%", "/": "÷", "*": "×", "-": "−", ".": ",", "sq": "x²", "^": "xʸ",
                    "sqrt": "√", "pi": "π" };
        return map[k] !== undefined ? map[k] : k;
    }
    /** Opération en attente (dernier jeton) : sa touche reste mise en évidence, comme sur iOS. */
    readonly property string pendingOp: {
        var t = win.st.toks, k = t.length ? t[t.length - 1] : null;
        return k && k.t === "op" ? k.v : "";
    }

    function press(k) {
        win.st = Pad.press(win.st, k);
        if (win.st.entry) win.addHistory(win.st.entry);
        win.flashKey = k;
        flashTimer.restart();
    }
    Timer { id: flashTimer; interval: 110; onTriggered: win.flashKey = "" }

    // ── Copier (clic sur le résultat ou la conversion) ─────────────────────────────────────────────────────────────
    function copyText(t) {
        if (!t) return;
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "_", t]);
        win.copied = true;
        copiedTimer.restart();
    }
    function copyValue() { win.copyText(Pad.valueText(win.st)); }
    Timer { id: copiedTimer; interval: 1300; onTriggered: win.copied = false }

    Process {
        id: pasteProc
        command: ["wl-paste", "-n"]
        stdout: StdioCollector { onStreamFinished: win.st = Pad.paste(win.st, this.text) }
    }

    // ── Historique (gardé entre deux ouvertures, 50 calculs au plus) ───────────────────────────────────────────────
    property var history: []
    function addHistory(e) {
        var h = win.history.slice();
        if (h.length && h[0].e === e.e && h[0].r === e.r) return;
        h.unshift({ e: e.e, r: e.r });
        if (h.length > 50) h = h.slice(0, 50);
        win.history = h;
        histFile.setText(JSON.stringify(h));
    }
    function clearHistory() { win.history = []; histFile.setText("[]"); }
    function reuse(r) { win.st = Pad.insertNumber(win.st, r); win.histOn = false; }
    FileView {
        id: histFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/calc-history.json"
        printErrors: false
        onLoaded: { try { var h = JSON.parse(text()); if (Array.isArray(h)) win.history = h; } catch (e) {} }
    }

    // ── Conversions ────────────────────────────────────────────────────────────────────────────────────────────────
    readonly property var convCats: [
        { value: "length", label: "Longueur", units: [["m", "m"], ["km", "km"], ["cm", "cm"], ["mm", "mm"], ["mi", "mile"], ["ft", "pied"], ["in", "pouce"], ["yd", "yard"]] },
        { value: "mass", label: "Masse", units: [["kg", "kg"], ["g", "g"], ["mg", "mg"], ["t", "tonne"], ["lb", "livre (lb)"], ["oz", "once"]] },
        { value: "temp", label: "Température", units: [["c", "°C"], ["f", "°F"], ["k", "K"]] },
        { value: "volume", label: "Volume", units: [["l", "L"], ["ml", "mL"], ["cl", "cL"], ["gal", "gallon"], ["m3", "m³"]] },
        { value: "speed", label: "Vitesse", units: [["km/h", "km/h"], ["m/s", "m/s"], ["mph", "mph"], ["kn", "nœud"]] },
        { value: "data", label: "Données", units: [["o", "o"], ["ko", "Ko"], ["mo", "Mo"], ["go", "Go"], ["to", "To"], ["kio", "Kio"], ["mio", "Mio"], ["gio", "Gio"]] },
        { value: "time", label: "Durée", units: [["s", "s"], ["min", "min"], ["h", "h"], ["j", "jour"], ["sem", "semaine"], ["an", "an"]] },
        { value: "area", label: "Surface", units: [["m2", "m²"], ["km2", "km²"], ["cm2", "cm²"], ["ha", "hectare"], ["acre", "acre"]] },
        { value: "cur", label: "Devises", units: [["eur", "EUR €"], ["usd", "USD $"], ["gbp", "GBP £"], ["chf", "CHF"], ["jpy", "JPY ¥"], ["cad", "CAD"], ["aud", "AUD"], ["cny", "CNY"]] }
    ]
    property string convCat: Ui.foldOf("calc/cat", "length")
    property string convFrom: Ui.foldOf("calc/from", "km")
    property string convTo: Ui.foldOf("calc/to", "mi")
    readonly property var catObj: win.convCats.filter(function (c) { return c.value === win.convCat; })[0] || win.convCats[0]
    readonly property var unitOpts: win.catObj.units.map(function (u) { return { label: u[1], value: u[0] }; })
    function unitLabel(v) { var u = win.catObj.units.filter(function (x) { return x[0] === v; })[0]; return u ? u[1] : v; }
    function setCat(c) {
        var o = win.convCats.filter(function (x) { return x.value === c; })[0];
        if (!o) return;
        win.convCat = c; Ui.setFold("calc/cat", c);
        win.setUnits(o.units[0][0], o.units[Math.min(1, o.units.length - 1)][0]);
        if (c === "cur") win.ensureFx();
    }
    function setUnits(f, t) { win.convFrom = f; win.convTo = t; Ui.setFold("calc/from", f); Ui.setFold("calc/to", t); }
    readonly property real convIn: { var v = Pad.value(win.st); return isFinite(v) ? v : 1; }
    readonly property var convOut: {
        var q = String(win.convIn).replace("e+", "e") + " " + win.convFrom + " en " + win.convTo;
        if (/e/.test(String(win.convIn))) return { ok: false };
        return Convert.evaluate(q, win.fx);
    }
    readonly property string convText: win.convOut && win.convOut.ok ? Pad.pretty(Pad.raw(win.convOut.value)) : "—"

    // Taux de change : ceux du lanceur (BCE), rechargés s'ils ne sont pas du jour.
    property var fx: null
    FileView {
        id: fxFile
        path: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/dynamique-island/fx.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { var j = JSON.parse(text()); if (j && j.rates) win.fx = { rates: j.rates, date: j.date || "" }; } catch (e) {} }
    }
    function ensureFx() {
        var today = Qt.formatDate(new Date(), "yyyy-MM-dd");
        if (fxProc.running || (win.fx && win.fx.date === today)) return;
        fxProc.running = true;
    }
    Process {
        id: fxProc
        command: ["sh", "-c", "f=\"$1\"; mkdir -p \"$(dirname \"$f\")\"; curl -fsS --max-time 8 'https://api.frankfurter.dev/v1/latest?base=EUR' -o \"$f.tmp\" && mv \"$f.tmp\" \"$f\"", "_", fxFile.path]
    }
    Component.onCompleted: if (win.convOn && win.convCat === "cur") win.ensureFx()

    // ── Clavier ────────────────────────────────────────────────────────────────────────────────────────────────────
    focus: true
    Keys.onPressed: (e) => {
        var ctrl = e.modifiers & Qt.ControlModifier;
        if (e.key === Qt.Key_Escape) { if (win.histOn) win.histOn = false; else win.closeRequested(); }
        else if (ctrl && e.key === Qt.Key_C) win.copyValue();
        else if (ctrl && e.key === Qt.Key_V) pasteProc.running = true;
        else if (ctrl && e.key === Qt.Key_H) win.histOn = !win.histOn;
        else if (ctrl && e.key === Qt.Key_1) win.sciOn = false;
        else if (ctrl && e.key === Qt.Key_2) win.sciOn = !win.sciOn;
        else if (ctrl && e.key === Qt.Key_3) { win.convOn = !win.convOn; if (win.convOn && win.convCat === "cur") win.ensureFx(); }
        else if (ctrl) return;
        else if (e.key === Qt.Key_Backspace) win.press("back");
        else if (e.key === Qt.Key_Delete) win.press("C");
        else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.press("=");
        else {
            var k = Pad.keyFromText(e.text);
            if (k === "") return;
            win.press(k);
        }
        e.accepted = true;
    }

    // ── Une touche ─────────────────────────────────────────────────────────────────────────────────────────────────
    component Key: Item {
        id: k
        required property var modelData
        readonly property string kid: modelData.k
        readonly property string kind: modelData.kind
        readonly property int span: modelData.span
        readonly property bool active: kind === "op" && win.pendingOp === kid
        readonly property bool down: ka.pressed || win.flashKey === kid
        readonly property bool hot: ka.containsMouse

        x: modelData.col * (win.cw + win.gap)
        y: modelData.y
        width: win.cw * span + win.gap * (span - 1)
        height: modelData.h
        scale: k.down ? 0.95 : 1
        Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }

        Rectangle {
            anchors.fill: parent
            // Rondes (ou pilule pour « 0 ») au repos ; en Material, la forme se resserre à l'appui (Android 16).
            radius: win.mat && k.down ? height * 0.26 : height / 2
            Behavior on radius { NumberAnimation { duration: Motion.fast; easing.type: Easing.OutCubic } }
            color: win.mat ? win.matFace(k.kind, k.active, k.hot, k.down) : win.glassFace(k.kind, k.active, k.hot, k.down)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
        }
        // Centrage sur le dessin réel du signe (et non sur la boîte du texte, qui garde la place des jambages) :
        // un chiffre tombe pile au milieu de la touche (22/12/2026).
        Text {
            id: lbl
            text: win.labelOf(k.kid)
            color: win.mat ? win.matText(k.kind, k.active) : win.glassText(k.kind, k.active)
            font.family: Theme.fontUi
            font.pixelSize: (k.kind === "sci" ? 16 : k.kid === "C" ? 20 : (win.mat ? 26 : 28)) * win.s
            font.weight: k.kind === "sci" ? Font.Normal : Font.Medium
            x: Math.round((k.width - tm.tightBoundingRect.width) / 2 - tm.tightBoundingRect.x)
            y: Math.round(k.height / 2 - (tm.tightBoundingRect.y + tm.tightBoundingRect.height / 2) - fm.ascent)
        }
        TextMetrics { id: tm; font: lbl.font; text: lbl.text }
        FontMetrics { id: fm; font: lbl.font }
        MouseArea {
            id: ka
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: win.press(k.kid)
        }
    }

    readonly property color glassOrange: "#ff9f0a"
    // Couleurs de la calculatrice d'iOS (22/12/2026, plus lisibles que le blanc translucide) : chiffres gris foncé presque
    // opaques, fonctions gris clair à texte noir, opérations orange ; le fond d'écran ne passe plus à travers les touches.
    function glassFace(kind, active, hot, down) {
        if (kind === "op" || kind === "eq") {
            if (active) return "#ffffff";
            return down ? Qt.lighter(glassOrange, 1.18) : (hot ? Qt.lighter(glassOrange, 1.07) : glassOrange);
        }
        var c = kind === "func" ? Qt.rgba(0.65, 0.65, 0.67, 0.92) : kind === "sci" ? Qt.rgba(0.16, 0.16, 0.18, 0.80) : Qt.rgba(0.22, 0.22, 0.24, 0.88);
        return down ? Qt.lighter(c, 1.35) : (hot ? Qt.lighter(c, 1.12) : c);
    }
    function glassText(kind, active) { return active ? glassOrange : kind === "func" ? "#000000" : "#ffffff"; }

    readonly property color onSecondary: Ui.secondary.hslLightness > 0.55 ? "#1d1814" : "#ffffff"
    function matFace(kind, active, hot, down) {
        var c;
        if (kind === "eq") c = Ui.tileOn;
        else if (kind === "op") c = active ? Ui.secondary : Ui.secondaryContainer;
        else if (kind === "func") c = Ui.tertiaryContainer;
        else if (kind === "sci") c = Qt.color(Dyn.surfaceContainerLow);
        else c = Qt.color(Dyn.surfaceContainerHigh);
        return Qt.tint(c, Ui.stateLayer(Theme.cream, hot, down));
    }
    function matText(kind, active) {
        if (kind === "eq") return Ui.tileOnText;
        if (kind === "op" && active) return onSecondary;
        if (kind === "sci") return Theme.subtle;
        return Theme.bright;
    }

    // ── En-tête ────────────────────────────────────────────────────────────────────────────────────────────────────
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
        WinToolbar {
            s: win.s
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            WinBtn { s: win.s; bar: true; icon: "clock"; tip: "Historique"; keys: "Ctrl + H"; tipAt: "below"; primary: win.histOn; onClicked: win.histOn = !win.histOn }
            WinBtn { s: win.s; bar: true; icon: "function"; tip: "Scientifique"; keys: "Ctrl + 2"; tipAt: "below"; primary: win.sciOn; onClicked: win.sciOn = !win.sciOn }
            WinBtn {
                s: win.s; bar: true; icon: "swap"; tip: "Conversions"; keys: "Ctrl + 3"; tipAt: "below"; primary: win.convOn
                onClicked: { win.convOn = !win.convOn; if (win.convOn && win.convCat === "cur") win.ensureFx(); }
            }
        }
    }

    // ── Affichage : calcul fait au-dessus, expression (ou résultat) en grand, résultat en direct en gris ──────────────
    Rectangle {
        id: disp
        x: win.pad
        y: win.headH
        width: parent.width - 2 * win.pad
        height: win.dispH
        radius: (win.mat ? 28 : 0) * win.s
        color: win.mat ? Ui.card : "transparent"
        readonly property real inX: (win.mat ? 18 : 4) * win.s

        WinBtn {
            s: win.s
            x: win.mat ? 10 * win.s : -4 * win.s
            y: win.mat ? 10 * win.s : 0
            visible: win.mat || win.canBack
            icon: "backspace"
            tip: "Effacer"
            keys: "Retour arrière"
            dim: !win.canBack
            tipAt: "below"
            onClicked: win.press("back")
        }
        // Pastille « Copié » (après un clic sur le résultat ou la conversion)
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: (win.mat ? 14 : 4) * win.s
            visible: opacity > 0
            opacity: win.copied ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            width: copiedRow.width + 20 * win.s
            height: 24 * win.s
            radius: height / 2
            color: win.mat ? Ui.secondaryContainer : Qt.rgba(1, 1, 1, 0.16)
            Row {
                id: copiedRow
                anchors.centerIn: parent
                spacing: 6 * win.s
                GlyphIcon { anchors.verticalCenter: parent.verticalCenter; width: 12 * win.s; height: 12 * win.s; name: "check"; color: Theme.bright; stroke: 2.2 }
                Text { anchors.verticalCenter: parent.verticalCenter; text: "Copié"; color: Theme.bright; font.family: Theme.fontUi; font.pixelSize: 12 * win.s; font.weight: Font.Medium }
            }
        }
        // Ligne du dessus : le calcul qui vient d'être fait (« 12 × 7 = »)
        Text {
            id: prevLine
            anchors.right: parent.right
            anchors.rightMargin: disp.inX
            anchors.bottom: mainLine.top
            anchors.bottomMargin: 2 * win.s
            width: parent.width - 80 * win.s
            horizontalAlignment: Text.AlignRight
            elide: Text.ElideLeft
            text: win.st.prev
            color: Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 15 * win.s
        }
        // Ligne principale : expression en cours, ou résultat après « = » (clic = copier)
        Text {
            id: mainLine
            anchors.right: parent.right
            anchors.rightMargin: disp.inX
            anchors.bottom: previewLine.top
            width: parent.width - 2 * disp.inX
            height: (win.mat ? 54 : 64) * win.s
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignBottom
            elide: Text.ElideLeft
            text: Pad.shown(win.st)
            color: win.st.err ? Theme.stateBad : Theme.bright
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 20 * win.s
            font.family: Theme.fontUi
            font.pixelSize: (win.st.done ? (win.mat ? 50 : 62) : (win.mat ? 42 : 50)) * win.s
            font.weight: win.mat ? Font.Normal : Font.Light
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: win.copyValue() }
        }
        // Résultat en direct, en gris
        Text {
            id: previewLine
            anchors.right: parent.right
            anchors.rightMargin: disp.inX
            anchors.bottom: parent.bottom
            anchors.bottomMargin: (win.mat ? 12 : 4) * win.s
            width: parent.width - 2 * disp.inX
            height: 26 * win.s
            horizontalAlignment: Text.AlignRight
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideLeft
            text: Pad.preview(win.st)
            color: Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 20 * win.s
            MouseArea { anchors.fill: parent; enabled: previewLine.text.length > 0; cursorShape: Qt.PointingHandCursor; onClicked: win.copyValue() }
        }
    }

    // ── Conversions (Ctrl+3) ───────────────────────────────────────────────────────────────────────────────────────
    Rectangle {
        id: conv
        x: win.pad
        y: disp.y + disp.height + (win.convOn ? win.gap : 0)
        width: parent.width - 2 * win.pad
        height: win.convH
        visible: height > 2
        clip: true
        radius: (win.mat ? 20 : 16) * win.s
        color: win.mat ? Ui.card : Qt.rgba(1, 1, 1, 0.08)
        readonly property real ip: 12 * win.s

        Row {
            x: conv.ip
            y: 10 * win.s
            spacing: 8 * win.s
            ReglagesSelect { flat: false;
                s: win.s
                options: win.convCats.map(function (c) { return { label: c.label, value: c.value }; })
                value: win.convCat
                onPicked: (v) => win.setCat(v)
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: win.convCat === "cur"
                text: win.fx ? "taux BCE du " + win.fx.date.split("-").reverse().join("/") : (fxProc.running ? "taux…" : "taux indisponibles")
                color: Theme.subtle
                font.family: Theme.fontUi
                font.pixelSize: 10.5 * win.s
            }
        }
        Row {
            x: conv.ip
            y: conv.height - height - 10 * win.s
            spacing: 6 * win.s
            ReglagesSelect { flat: false; s: win.s; options: win.unitOpts; value: win.convFrom; onPicked: (v) => win.setUnits(v, win.convTo) }
            WinBtn { s: win.s; anchors.verticalCenter: parent.verticalCenter; width: 26 * win.s; height: 26 * win.s; icon: "swap"; tip: "Inverser"; tipAt: "above"; onClicked: win.setUnits(win.convTo, win.convFrom) }
            ReglagesSelect { flat: false; s: win.s; options: win.unitOpts; value: win.convTo; onPicked: (v) => win.setUnits(win.convFrom, v) }
        }
        // Résultat de la conversion : clic = copier ; flèche = l'utiliser dans le calcul
        Column {
            anchors.right: parent.right
            anchors.rightMargin: conv.ip
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2 * win.s
            Text {
                anchors.right: parent.right
                text: win.convText
                color: Theme.bright
                font.family: Theme.fontUi
                font.pixelSize: 20 * win.s
                font.weight: Font.Medium
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (win.convOut && win.convOut.ok) win.copyText(Pad.raw(win.convOut.value)) }
            }
            Row {
                anchors.right: parent.right
                spacing: 4 * win.s
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Pad.pretty(Pad.raw(win.convIn)) + " " + win.unitLabel(win.convFrom) + " → " + win.unitLabel(win.convTo)
                    color: Theme.subtle
                    font.family: Theme.fontUi
                    font.pixelSize: 10.5 * win.s
                }
                WinBtn {
                    s: win.s; width: 22 * win.s; height: 22 * win.s; icon: "arrow-down"; tip: "Utiliser dans le calcul"; tipAt: "above"
                    dim: !(win.convOut && win.convOut.ok)
                    onClicked: if (win.convOut && win.convOut.ok) win.st = Pad.insertNumber(Pad.init(), Pad.raw(win.convOut.value))
                }
            }
        }
    }

    // ── Clavier à l'écran ──────────────────────────────────────────────────────────────────────────────────────────
    Item {
        id: padArea
        x: win.pad
        y: conv.y + conv.height + win.gap
        width: parent.width - 2 * win.pad
        height: parent.height - y - win.pad
        Repeater {
            model: win.keys
            delegate: Key {}
        }

        // Historique : par-dessus le clavier (Ctrl+H, Échap le ferme)
        Rectangle {
            anchors.fill: parent
            visible: opacity > 0
            opacity: win.histOn ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            radius: (win.mat ? 24 : 18) * win.s
            color: win.mat ? Qt.color(Dyn.surfaceContainerLow) : Qt.rgba(0.08, 0.08, 0.10, 0.92)
            MouseArea { anchors.fill: parent; enabled: win.histOn }   // ne laisse pas passer les clics vers les touches

            Text {
                x: 16 * win.s
                y: 14 * win.s
                text: "Historique"
                color: Theme.bright
                font.family: Theme.fontUi
                font.pixelSize: 15 * win.s
                font.weight: Font.Medium
            }
            WinBtn {
                s: win.s
                anchors.right: parent.right
                anchors.rightMargin: 10 * win.s
                y: 8 * win.s
                icon: "trash"
                tip: "Effacer l'historique"
                tipAt: "below"
                danger: true
                dim: win.history.length === 0
                onClicked: win.clearHistory()
            }
            ListView {
                id: hlist
                anchors.fill: parent
                anchors.topMargin: 48 * win.s
                anchors.bottomMargin: 8 * win.s
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: win.history
                delegate: Rectangle {
                    id: hrow
                    required property var modelData
                    width: hlist.width
                    height: 56 * win.s
                    color: hArea.containsMouse ? Ui.stateLayer(Theme.cream, true, false) : "transparent"
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 16 * win.s
                        y: 8 * win.s
                        width: parent.width - 32 * win.s
                        horizontalAlignment: Text.AlignRight
                        elide: Text.ElideLeft
                        text: hrow.modelData.e + " ="
                        color: Theme.subtle
                        font.family: Theme.fontUi
                        font.pixelSize: 12 * win.s
                    }
                    Text {
                        anchors.right: parent.right
                        anchors.rightMargin: 16 * win.s
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 8 * win.s
                        text: Pad.pretty(hrow.modelData.r)
                        color: Theme.bright
                        font.family: Theme.fontUi
                        font.pixelSize: 18 * win.s
                        font.weight: Font.Medium
                    }
                    MouseArea { id: hArea; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: win.reuse(hrow.modelData.r) }
                }
            }
            Text {
                anchors.centerIn: parent
                visible: win.history.length === 0
                text: "Aucun calcul pour l'instant"
                color: Theme.subtle
                font.family: Theme.fontUi
                font.pixelSize: 13 * win.s
            }
        }
    }
}
