pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import "../Singletons"

/**
 * Espaces de travail (Flags.wsStyle : chiffres, romains, barres ou points) : un repère par espace, rempli par le bas
 * selon le nombre de fenêtres (¼ par fenêtre), chaque espace dans sa propre
 * nuance de l'accent matugen. Le point actif se remplit, grossit et porte un
 * reflet. Changer d'espace laisse une traînée de pas japonais qui
 * marchent de l'ancien espace vers le nouveau.
 * (Ancien style « lanternes » : ~/.cache/Workspaces.lanternes.qml.bak.)
 * Clicking a dot focuses that workspace (Hyprland workspace dispatcher). Active
 * marker tracks the monitor's live active workspace name.
 *
 * The dot range unions this monitor's workspace rules ([[Workspacerules]]) with
 * the workspaces Hyprland currently has on it, so a rule-driven setup (e.g.
 * monitors.lua splitting 1-5 / 6-10 across two screens) always shows every
 * assigned dot while a workspace outside the rules (r+1 past the last ruled
 * one) still appears instead of vanishing from the strip.
 *
 * The workspace list and active workspace are read straight from hyprctl
 * (monitors -j / workspaces -j) rather than the Quickshell Hyprland models:
 * on a fresh launch `Hyprland.monitors.values` stays empty, workspace entries
 * carry a null monitor, and `focusedWorkspace` is null — so the dots would
 * only appear after the first switch re-populates the models. A raw hyprctl
 * fetch is deterministic from the first frame and matches the pattern
 * [[Workspacerules]] already uses for the rule map.
 */
Item {
    id: workspaces

    property string screenName: ""
    property real s: 1
    /** Diamètre d'un point. */
    property real lanternW: 10 * s
    /** Espacement proportionnel au repère : le même rapport au repos, au survol (Pilule, Hub) et dans l'OSD. */
    property real gap: lanternW * 0.55
    /** Style effectif : chiffres, romains, barres ou points (les anciens « kanji » et « icônes » retombent sur les chiffres). */
    readonly property string style: ["numbers", "roman", "bars", "dots"].indexOf(Flags.wsStyle) >= 0 ? Flags.wsStyle : "numbers"
    /** Largeur d'un repère : un point est étroit, une barre moyenne, un chiffre (jusqu'à « 10 ») plus large. */
    readonly property real slotW: style === "dots" ? lanternW : style === "bars" ? lanternW * 1.5 : style === "roman" ? lanternW * 2.7 : (style === "numbers" && Ui.material ? lanternW * 2.35 : lanternW * 2.0)
    /** Diamètre de l'anneau autour du chiffre ou de l'icône. */
    readonly property real ringD: lanternW * 1.8

    /**
     * When false, the watcher is fully inert: no hyprctl fetches, no Hyprland
     * event hooks, no boot polling. The hidden OSD controller in Pill.qml owns a
     * copy of this component that is never rendered, and gating it here stops
     * it from spawning sh + hyprctl on every workspace event. The OSD popup
     * instance stays watched, so visible workspace flashes keep fresh dots.
     * Input (enabled) is untouched: the strip face must stay live while
     * hovering, and the OSD dots are never interactive regardless.
     */
    property bool watch: true

    /**
     * The dot range and active marker are plain properties, recomputed
     * imperatively by rebuild() from the last hyprctl snapshot rather than
     * chained computed bindings. A switch onto an already-created workspace
     * only changes the active workspace — the list itself stays untouched —
     * so a computed binding could be left empty or stale, which is the "dots
     * missing until the next switch" glitch. rebuild always includes this
     * monitor's active workspace, so the strip never sits empty once the
     * monitor's data is known.
     */
    property var range: []
    property string activeName: ""

    property string activeWs: ""
    property var wsList: []

    function refreshData() {
        if (!workspaces.watch)
            return;
        proc.running = true;
    }

    function rebuild() {
        // Uniquement les workspaces qui ont au moins une fenetre ouverte
        // (demande explicite : pas de dots vides pour les workspaces sans
        // fenetre active). L'actif est toujours inclus meme vide, pour ne
        // jamais perdre le repere de position.
        var out = [];
        var seen = ({});

        var wss = workspaces.wsList;
        for (var i = 0; i < wss.length; i++) {
            var w = wss[i];
            if (w && w.id >= 1 && w.id < 900 && w.monitor === screenName && w.windows > 0 && !seen[w.id]) {
                seen[w.id] = true;
                out.push(w.id);
            }
        }
        var a = parseInt(workspaces.activeWs);
        // 900 et plus : bureaux vides de Super+D (toggle_show_desktop.sh), sans repère.
        if (a >= 1 && a < 900 && !seen[a]) {
            seen[a] = true;
            out.push(a);
        }
        // Option « espaces vides » : tous ceux du moniteur (règles Hyprland,
        // sinon 1 à 5), même sans fenêtre.
        if (Flags.wsShowEmpty) {
            var ruled = Workspacerules.byMonitor[screenName] || [1, 2, 3, 4, 5];
            for (var r = 0; r < ruled.length; r++)
                if (!seen[ruled[r]]) {
                    seen[ruled[r]] = true;
                    out.push(ruled[r]);
                }
        }
        out.sort(function (x, y) { return x - y; });
        activeName = workspaces.activeWs;
        if (!rangesEqual(range, out))
            range = out;
        if (hoverIndex >= range.length)
            hoverIndex = -1;
    }

    function rangesEqual(a, b) {
        if (a.length !== b.length)
            return false;
        for (var i = 0; i < a.length; i++)
            if (a[i] !== b[i])
                return false;
        return true;
    }

    property int hoverIndex: -1

    readonly property int activeIndex: range.indexOf(parseInt(activeName))

    /**
     * Centre x of a dot slot from target layout widths (active stick is wider).
     * Uses the animation end values, so a focus marker aimed here lands where
     * the dot settles and doesn't chase the width Behavior.
     */
    function slotCenterX(idx) {
        return idx * (slotW + gap) + slotW / 2;
    }
    /** Nombre de fenêtres d'un espace (anneau de remplissage). */
    function windowsOf(id) {
        for (var i = 0; i < wsList.length; i++)
            if (wsList[i].id === id) return wsList[i].windows;
        return 0;
    }

    readonly property point activeDotPoint: {
        void workspaces.activeName;
        void workspaces.width;
        return Qt.point(slotCenterX(Math.max(0, activeIndex)), height / 2);
    }

    property int bootTries: 0

    /**
     * The first hyprctl fetch runs on load, but a slow compositor reply could
     * still beat us to the first frame. Poll briefly until a snapshot lands
     * (or give up after the window), then rely on events from there on.
     */
    Timer {
        id: bootPoll
        interval: 250
        repeat: true
        running: workspaces.watch
        onTriggered: {
            workspaces.refreshData();
            workspaces.bootTries += 1;
            if (workspaces.wsList.length > 0 || workspaces.bootTries >= 8)
                bootPoll.running = false;
        }
    }

    Connections {
        target: Flags
        function onWsShowEmptyChanged() { workspaces.rebuild() }
    }

    Component.onCompleted: refreshData()
    onScreenNameChanged: refreshData()
    onWatchChanged: if (workspaces.watch) workspaces.refreshData()

    Connections {
        target: Hyprland
        enabled: workspaces.watch
        function onRawEvent(event) {
            var n = event.name;
            if (n === "workspace" || n === "workspacev2"
                || n === "createworkspace" || n === "destroyworkspace"
                || n === "moveworkspace" || n === "renameworkspace"
                || n === "focusedmon" || n === "focusedmonv2"
                || n === "monitoradded" || n === "monitorremoved")
                workspaces.refreshData();
        }
    }

    Connections {
        target: Workspacerules
        enabled: workspaces.watch
        function onByMonitorChanged() { workspaces.rebuild() }
    }

    Process {
        id: proc
        command: ["sh", "-c", "hyprctl monitors -j; printf '@@@'; hyprctl workspaces -j"]
        stdout: StdioCollector {
            onStreamFinished: {
                var text = this.text;
                var parts = text.split("@@@");
                var monJson = parts[0] || "[]";
                var wsJson = parts.length > 1 ? parts[1] : "[]";
                var act = "";
                try {
                    var mons = JSON.parse(monJson);
                    for (var m = 0; m < mons.length; m++) {
                        if (mons[m] && mons[m].name === workspaces.screenName && mons[m].activeWorkspace)
                            act = String(mons[m].activeWorkspace.name);
                    }
                } catch (e) { }
                var list = [];
                try {
                    var arr = JSON.parse(wsJson);
                    for (var w = 0; w < arr.length; w++)
                        list.push({ id: arr[w].id, monitor: arr[w].monitor || "", windows: arr[w].windows || 0 });
                } catch (e) { }
                workspaces.activeWs = act;
                workspaces.wsList = list;
                workspaces.rebuild();
            }
        }
    }

    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    // ── Couleur par espace : nuances de l'accent matugen (teinte décalée
    // légèrement d'un espace à l'autre), l'actif dans la teinte la plus vive.
    function wsColor(id, active) {
        var b = Theme.vermLit;
        if (!Flags.wsColorful)
            return active ? b : Qt.hsla(b.hslHue < 0 ? 0 : b.hslHue, b.hslSaturation * 0.6, Math.min(0.8, b.hslLightness * 0.9), 1);
        var h = b.hslHue < 0 ? 0.08 : b.hslHue;
        var shift = (((id - 1) % 6) - 2.5) * 0.035;
        var hue = ((h + shift) % 1 + 1) % 1;
        return Qt.hsla(hue, Math.min(1, b.hslSaturation * (active ? 1.0 : 0.75)),
                       Math.min(0.85, b.hslLightness * (active ? 1.05 : 0.88)), 1);
    }

    // ── Pas japonais : à chaque changement d'espace, une traînée de petites
    // empreintes « marche » de l'ancien espace vers le nouveau, puis s'efface.
    property string prevActive: ""
    property real lastActiveX: 0
    property real walkFrom: 0
    property real walkTo: 0
    property int walkSteps: 0
    property color walkColor: Theme.vermLit
    property real walk: 1

    function startWalk() {
        if (Flags.wsAnim !== "walk" && Flags.wsAnim !== "ninja") {
            workspaces.prevActive = workspaces.activeName;
            return;
        }
        var cur = workspaces.activeName;
        var prev = workspaces.prevActive;
        workspaces.prevActive = cur;
        var ci = workspaces.range.indexOf(parseInt(cur));
        if (ci < 0) return;
        var toX = slotCenterX(ci);
        var pi = workspaces.range.indexOf(parseInt(prev));
        var fromX = pi >= 0 ? slotCenterX(pi) : workspaces.lastActiveX;
        workspaces.lastActiveX = toX;
        if (prev === "" || prev === cur || Math.abs(toX - fromX) < 1) return;
        workspaces.walkFrom = fromX;
        workspaces.walkTo = toX;
        workspaces.walkSteps = Math.max(2, Math.min(8, Math.round(Math.abs(toX - fromX) / (5 * workspaces.s))));
        workspaces.walkColor = wsColor(parseInt(cur), true);
        walkAnim.restart();
    }
    onActiveNameChanged: Qt.callLater(startWalk)

    NumberAnimation {
        id: walkAnim
        target: workspaces
        property: "walk"
        from: 0
        to: 1
        duration: Flags.wsAnim === "ninja" ? 220 + workspaces.walkSteps * 25 : 420 + workspaces.walkSteps * 70
        easing.type: Easing.Linear
    }

    Repeater {
        model: 8
        delegate: Rectangle {
            id: step
            required property int index
            readonly property int n: workspaces.walkSteps
            readonly property real start: n > 0 ? index / n * 0.6 : 0
            readonly property real local: workspaces.walk - start
            visible: index < n && workspaces.walk < 1
            x: workspaces.walkFrom + (workspaces.walkTo - workspaces.walkFrom) * (index + 1) / (n + 1) - width / 2
            readonly property bool ninja: Flags.wsAnim === "ninja"
            y: ninja ? workspaces.height / 2 - height / 2
                     : workspaces.height / 2 + 8.5 * workspaces.s + (index % 2 ? 1.1 : -1.1) * workspaces.s - height / 2
            width: ninja ? 7 * workspaces.s : 3.2 * workspaces.s
            height: ninja ? 1.2 * workspaces.s : 1.9 * workspaces.s
            radius: height / 2
            rotation: ninja ? 0 : (index % 2 ? 1 : -1) * 12 * (workspaces.walkTo >= workspaces.walkFrom ? 1 : -1)
            color: workspaces.walkColor
            opacity: local <= 0 ? 0 : (local < 0.08 ? local / 0.08 * 0.9 : Math.max(0, 0.9 * (1 - (local - 0.08) / 0.32)))
        }
    }

    // Marqueur de l'espace actif : un seul élément qui se déplace d'un repère à
    // l'autre (Flags.wsAnim : glisse, rebond, ninja, fondu). Sa forme suit le
    // style : disque plein derrière le chiffre, point plein, ou barre.
    Rectangle {
        id: marker
        visible: workspaces.activeIndex >= 0
        readonly property bool bar: workspaces.style === "bars"
        readonly property bool dot: workspaces.style === "dots"
        readonly property bool roman: workspaces.style === "roman"
        // Chiffres : disque en Glass, pastille arrondie en Material (indicateur actif Material) ; romains
        // (plus larges, jusqu'à « VIII ») : pastille ; point et barre inchangés.
        readonly property bool pill: roman || (workspaces.style === "numbers" && Ui.material)
        width: bar ? workspaces.lanternW * 1.25 : dot ? workspaces.lanternW * 1.15 : roman ? workspaces.ringD * 1.5 : (pill ? workspaces.ringD * 1.3 : workspaces.ringD)
        height: bar ? workspaces.lanternW * 0.34 : (pill ? workspaces.ringD : width)
        radius: height / 2
        readonly property color tint: workspaces.wsColor(parseInt(workspaces.activeName) || 1, true)
        color: tint
        x: workspaces.slotCenterX(Math.max(0, workspaces.activeIndex)) - width / 2
        y: (workspaces.height - height) / 2
        Behavior on x {
            enabled: Flags.wsAnim === "slide" || Flags.wsAnim === "bounce" || Flags.wsAnim === "ninja"
            NumberAnimation {
                duration: Flags.wsAnim === "bounce" ? 620 : Flags.wsAnim === "ninja" ? 150 : 360
                easing.type: Flags.wsAnim === "bounce" ? Easing.OutElastic : Flags.wsAnim === "ninja" ? Easing.OutExpo : Easing.OutBack
                easing.overshoot: 1.2
                easing.amplitude: 1.0
                easing.period: 0.45
            }
        }
        // Fondu : le repère saute puis réapparaît en fondu à sa nouvelle place.
        NumberAnimation { id: markerFade; target: marker; property: "opacity"; from: 0; to: 1; duration: Motion.standard; easing.type: Easing.OutCubic }
        Connections {
            target: workspaces
            function onActiveIndexChanged() { if (Flags.wsAnim === "fade") markerFade.restart(); }
        }
        Behavior on color { ColorAnimation { duration: Motion.glide } }
    }

    RowLayout {
        id: row
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        spacing: workspaces.gap

        Repeater {
            model: workspaces.range

            delegate: Item {
                id: slot

                required property var modelData
                required property int index

                readonly property string wsName: String(modelData)
                readonly property bool isActive: workspaces.activeName === wsName
                readonly property int wins: workspaces.windowsOf(modelData)

                Layout.preferredWidth: workspaces.slotW
                Layout.preferredHeight: 22 * workspaces.s

                // Romains en lettres latines (I, II, III, IV…) dans la police de l'île : largeur régulière,
                // net à toute taille (les glyphes Unicode Ⅰ…Ⅹ changeaient de chasse d'un chiffre à l'autre).
                readonly property string label: workspaces.style === "roman" && modelData >= 1 && modelData <= 10
                    ? ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X"][modelData - 1] : String(modelData)

                // ── Chiffre ou chiffre romain : l'actif en gras sur le disque plein,
                // les autres discrets. Un anneau fin autour suit le nombre de
                // fenêtres (¼ par fenêtre) pour les espaces inactifs ; l'anneau
                // plein de l'espace actif est le marqueur qui glisse (plus bas).
                Item {
                    id: numItem
                    visible: workspaces.style === "numbers" || workspaces.style === "roman"
                    anchors.centerIn: parent
                    width: parent.width
                    height: parent.height
                    scale: slot.isActive ? 1.1 : (area.containsMouse ? 1.06 : 1)
                    Behavior on scale { NumberAnimation { duration: Motion.glide; easing.type: Easing.OutBack } }

                    // Material : repère tonal (même forme que l'actif), au lieu de l'anneau ; plus marqué au survol.
                    Rectangle {
                        id: tonalChip
                        visible: Ui.material && !slot.isActive && (slot.wins > 0 || area.containsMouse)
                        anchors.centerIn: parent
                        readonly property bool wide: workspaces.style === "roman"
                        width: wide ? workspaces.ringD * 1.5 : workspaces.ringD * 1.3
                        height: workspaces.ringD
                        radius: height / 2
                        color: Theme.cream
                        opacity: area.containsMouse ? 0.16 : (slot.wins > 0 ? 0.09 : 0)
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                    }
                    Canvas {
                        id: gaugeRing
                        anchors.centerIn: parent
                        width: workspaces.ringD
                        height: workspaces.ringD
                        antialiasing: true
                        visible: Flags.wsFill && !Ui.material && !slot.isActive && slot.wins > 0 && workspaces.style === "numbers"
                        property real frac: Math.min(1, slot.wins / 4)
                        property color tint: workspaces.wsColor(slot.modelData, false)
                        onFracChanged: requestPaint()
                        onTintChanged: requestPaint()
                        onVisibleChanged: requestPaint()
                        Component.onCompleted: requestPaint()
                        onPaint: {
                            var ctx = getContext("2d");
                            ctx.reset();
                            var lw = 1.3 * workspaces.s, r = width / 2 - lw;
                            ctx.lineWidth = lw;
                            ctx.lineCap = "round";
                            ctx.strokeStyle = Qt.alpha(tint, 0.35);
                            ctx.beginPath();
                            ctx.arc(width / 2, height / 2, r, 0, Math.PI * 2, false);
                            ctx.stroke();
                            ctx.strokeStyle = Qt.alpha(tint, 0.95);
                            ctx.beginPath();
                            ctx.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * frac, false);
                            ctx.stroke();
                        }
                    }

                    // Romains : le remplissage (¼ par fenêtre) devient un trait fin sous le chiffre.
                    Rectangle {
                        visible: Flags.wsFill && !Ui.material && !slot.isActive && slot.wins > 0 && workspaces.style === "roman"
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 1 * workspaces.s
                        width: workspaces.lanternW * 1.6 * Math.min(1, slot.wins / 4)
                        height: 1.5 * workspaces.s
                        radius: height / 2
                        color: Qt.alpha(workspaces.wsColor(slot.modelData, false), 0.95)
                    }
                    Text {
                        id: numText
                        anchors.centerIn: parent
                        text: slot.label
                        font.family: Theme.font
                        // Même taille optique pour tous : un peu plus petit pour « 10 » et les romains.
                        font.pixelSize: workspaces.lanternW * (workspaces.style === "roman" ? (slot.label.length > 3 ? 0.88 : 0.98) : (slot.label.length > 1 ? 1.02 : 1.15))
                        font.features: { "tnum": 1 }
                        verticalAlignment: Text.AlignVCenter
                        font.weight: slot.isActive ? Font.Bold : Font.Medium
                        // Chiffre de l'espace actif : lisible sur le disque plein (clair sur teinte sombre, sombre sur teinte claire).
                        color: slot.isActive ? (workspaces.wsColor(slot.modelData, true).hslLightness > 0.58 ? "#0c0c0f" : "#ffffff")
                            : Qt.alpha(Theme.cream, area.containsMouse ? 0.95 : (slot.wins > 0 ? 0.78 : 0.5))
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                    }
                }

                // ── Point : contour fin, rempli par le bas selon le nombre de
                // fenêtres (¼ par fenêtre) ; l'actif se remplit entièrement,
                // grossit un peu et porte un reflet.
                Canvas {
                    id: dropC
                    visible: workspaces.style === "dots" && !slot.isActive
                    anchors.centerIn: parent
                    width: workspaces.lanternW
                    height: workspaces.lanternW
                    antialiasing: true
                    scale: slot.isActive ? 1.12 : (area.containsMouse ? 1.05 : 1)
                    Behavior on scale { NumberAnimation { duration: Motion.glide; easing.type: Easing.OutBack } }

                    property real level: slot.isActive ? 1 : Math.min(1, slot.wins / 4) * 0.85
                    Behavior on level { NumberAnimation { duration: Motion.morph; easing.type: Easing.OutCubic } }
                    property color tint: workspaces.wsColor(slot.modelData, slot.isActive)
                    property bool act: slot.isActive
                    property bool hov: area.containsMouse
                    onLevelChanged: requestPaint()
                    onTintChanged: requestPaint()
                    onActChanged: requestPaint()
                    onHovChanged: requestPaint()
                    Component.onCompleted: requestPaint()

                    function dropPath(ctx, w, h, lw) {
                        ctx.beginPath();
                        ctx.arc(w / 2, h / 2, w / 2 - lw, 0, Math.PI * 2, false);
                        ctx.closePath();
                    }

                    onPaint: {
                        var ctx = getContext("2d");
                        ctx.reset();
                        var w = width, h = height, lw = 1.1 * workspaces.s;
                        // Eau (clip sur la forme de la goutte)
                        if (level > 0.01) {
                            ctx.save();
                            dropPath(ctx, w, h, lw);
                            ctx.clip();
                            var top = h - level * h;
                            var g = ctx.createLinearGradient(0, top, 0, h);
                            g.addColorStop(0, Qt.alpha(tint, act ? 0.95 : 0.55));
                            g.addColorStop(1, Qt.alpha(tint, act ? 1.0 : 0.75));
                            ctx.fillStyle = g;
                            ctx.fillRect(0, top, w, h - top);
                            ctx.restore();
                        }
                        // Contour
                        dropPath(ctx, w, h, lw);
                        ctx.lineWidth = lw;
                        ctx.strokeStyle = act ? Qt.alpha(tint, 1.0)
                            : Qt.alpha(Theme.cream, hov ? 0.8 : (slot.wins > 0 ? 0.55 : 0.36));
                        ctx.stroke();
                        // Reflet (goutte active)
                        if (act) {
                            ctx.fillStyle = Qt.rgba(1, 1, 1, 0.55);
                            ctx.beginPath();
                            ctx.ellipse(w * 0.24, h * 0.2, w * 0.24, h * 0.18);
                            ctx.fill();
                        }
                    }
                }

                // ── Barre (style « barres ») : capsule discrète, l'actif est le marqueur.
                Rectangle {
                    visible: workspaces.style === "bars" && !slot.isActive
                    anchors.centerIn: parent
                    width: workspaces.lanternW * 0.8
                    height: workspaces.lanternW * 0.32
                    radius: height / 2
                    color: Theme.cream
                    opacity: area.containsMouse ? 0.95 : (slot.wins > 0 ? 0.7 : 0.38)
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    anchors.leftMargin: -workspaces.gap / 2
                    anchors.rightMargin: -workspaces.gap / 2
                    anchors.topMargin: -8 * workspaces.s
                    anchors.bottomMargin: -8 * workspaces.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    // Hyprland.dispatch() est casse sur cette config Lua
                    // (reinterprete la requete comme du code Lua invalide) :
                    // on passe par le script qui utilise hl.dsp.focus(...).
                    onClicked: Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Scripts/hypr/hypr-ws-switch.sh", slot.wsName])
                    onContainsMouseChanged: {
                        if (containsMouse)
                            workspaces.hoverIndex = slot.index;
                        else if (workspaces.hoverIndex === slot.index)
                            workspaces.hoverIndex = -1;
                    }
                }
            }
        }
    }
}
