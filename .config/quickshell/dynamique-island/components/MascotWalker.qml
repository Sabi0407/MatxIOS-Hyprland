pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../Singletons"

/**
 * Promenade de la mascotte (22/12/2026) : après 25 s dehors sans que je touche au PC (MascotWatch.walkWanted), la mascotte de
 * l'île de cet écran se cache et ressort de derrière le bord haut de la fenêtre active (ou de la plus grande fenêtre de
 * l'écran), puis s'y promène par petits trajets avec des pauses. Elle peut s'y endormir. Au retour de l'utilisateur, elle
 * sursaute et redescend derrière le bord ; la fenêtre de promenade se ferme et la mascotte retrouve sa place dans l'île.
 * Fenêtre transparente au-dessus des fenêtres, sans souris ni clavier, affichée seulement pendant la promenade.
 * Interrupteur : Flags.mascotWalk (Réglages › Apparence › Animations de l'île). Essai : `ipc call dynamique-island mascot walk`.
 */
PanelWindow {
    id: w

    required property var modelData
    readonly property string screenName: modelData ? modelData.name : ""
    readonly property real s: modelData ? (modelData.height / 1080) * Flags.scaleFor(modelData.name) : 1

    screen: modelData
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "dynamique-island-promenade"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    anchors { top: true; left: true; right: true; bottom: true }
    mask: Region {}
    visible: w.walking

    // ── Bord haut de la fenêtre choisie, en coordonnées de l'écran
    property bool hasEdge: false
    property real edgeX: 0
    property real edgeY: 0
    property real edgeW: 0
    /** Pourquoi aucun bord (diagnostic) : "", "écran", "bureau", "fenêtre (n vues)". */
    property string why: "pas encore lu"

    function readEdge() {
        // Propriétés de l'écran plutôt que son lastIpcObject (parfois vide d'un rafraîchissement à l'autre).
        var mon = null, ms = Hyprland.monitors.values, names = [];
        for (var i = 0; i < ms.length; i++) {
            if (!ms[i]) continue;
            names.push(ms[i].name);
            if (ms[i].name === w.screenName) { mon = ms[i]; break; }
        }
        if (!mon) { w.hasEdge = false; w.why = "écran (" + names.join(",") + ")"; return; }
        if (!mon.activeWorkspace) { w.hasEdge = false; w.why = "bureau"; return; }
        var ws = mon.activeWorkspace.id, best = null, bestArea = 0, tl = Hyprland.toplevels.values;
        for (var k = 0; k < tl.length; k++) {
            var o = tl[k] ? tl[k].lastIpcObject : null;
            if (!o || !o.at || !o.size || o.hidden || o.mapped === false || o.fullscreen) continue;
            if (!o.workspace || o.workspace.id !== ws) continue;
            if (o.size[0] < 200 * w.s || o.size[1] < 120 * w.s) continue;
            if (o.focusHistoryID === 0) { best = o; break; }
            var area = o.size[0] * o.size[1];
            if (area > bestArea) { best = o; bestArea = area; }
        }
        if (!best) {
            var o0 = tl.length && tl[0] ? tl[0].lastIpcObject : null;
            w.hasEdge = false; w.why = "fenêtre (" + tl.length + " vues, bureau " + ws + ", ex. " + JSON.stringify(o0).slice(0, 160) + ")"; return;
        }
        w.why = "";
        w.edgeX = best.at[0] - mon.x;
        w.edgeY = best.at[1] - mon.y;
        w.edgeW = best.size[0];
        // Fenêtres en mosaïque : leur bord est juste sous l'île (~50 px) ; la mascotte passe alors derrière l'île au milieu.
        w.hasEdge = w.edgeY > 8 * w.s;
        w.posX = Math.max(w.minX, Math.min(w.maxX, w.posX));
    }
    Timer {
        interval: 1500
        repeat: true
        triggeredOnStart: true
        running: MascotWatch.walkWanted || w.walking
        onTriggered: { Hyprland.refreshMonitors(); Hyprland.refreshToplevels(); w.readEdge(); }
    }

    // ── Départ : l'île de cet écran est au repos et une fenêtre convient ; fin : la mascotte s'est cachée (retour de
    // l'utilisateur) ou la fenêtre a disparu.
    readonly property bool wanted: MascotWatch.walkWanted && MascotWatch.restOk[w.screenName] === true && w.hasEdge
    property bool walking: false
    onWantedChanged: if (wanted && !walking) {
        w.posX = Math.max(w.minX, Math.min(w.maxX, (w.modelData ? w.modelData.width : 1920) / 2));
        w.walking = true;
        MascotWatch.setWalk(w.screenName, true);
    }
    readonly property bool keep: MascotWatch.present && w.hasEdge
    onKeepChanged: if (!keep && walking) endTimer.restart()
    Timer {
        id: endTimer
        interval: 650
        onTriggered: if (!w.keep) { w.walking = false; MascotWatch.setWalk(w.screenName, false); }
    }
    Component.onDestruction: MascotWatch.setWalk(w.screenName, false)
    readonly property string info: JSON.stringify({ hasEdge: w.hasEdge, edge: [Math.round(w.edgeX), Math.round(w.edgeY), Math.round(w.edgeW)],
        wanted: w.wanted, walking: w.walking, why: w.why, shown: mascot.shown, posX: Math.round(w.posX), s: w.s })
    onInfoChanged: MascotWatch.setWalkInfo(w.screenName, w.info)

    // ── Trajets : un point au hasard sur le bord, à petite vitesse, puis une pause ; rien pendant le sommeil
    readonly property real minX: w.edgeX + 46 * w.s
    readonly property real maxX: w.edgeX + Math.max(46 * w.s, w.edgeW - 46 * w.s)
    property real posX: 0
    property bool moving: false
    /** Heure (ms) du prochain départ, tirée au hasard après chaque trajet. */
    property real nextAt: 0
    NumberAnimation {
        id: stroll
        target: w
        property: "posX"
        easing.type: Easing.InOutSine
        onStopped: { w.moving = false; w.nextAt = Date.now() + 2200 + Math.random() * 3800; }
    }
    Timer {
        interval: 400
        repeat: true
        running: w.walking
        onTriggered: {
            if (w.moving || !mascot.shown || MascotWatch.sleepy || Date.now() < w.nextAt) return;
            var to = w.minX + Math.random() * Math.max(0, w.maxX - w.minX);
            if (Math.abs(to - w.posX) < 30 * w.s) { w.nextAt = Date.now() + 1500; return; }
            stroll.to = to;
            stroll.duration = Math.abs(to - w.posX) / (42 * w.s) * 1000;
            w.moving = true;
            stroll.restart();
        }
    }
    onWalkingChanged: if (walking) w.nextAt = Date.now() + 2500; else stroll.stop()
    Connections {
        target: MascotWatch
        function onSleepyChanged() { if (MascotWatch.sleepy) stroll.stop(); }
    }
    // Petits pas : rebond pendant le trajet
    property real stepT: 0
    NumberAnimation on stepT { running: w.moving; loops: Animation.Infinite; from: 0; to: Math.PI; duration: 330 }

    // La mascotte sort de derrière le bord : tout ce qui passe sous le bord est coupé
    Item {
        width: w.width
        height: Math.max(0, w.edgeY + 1)
        clip: true
        Behavior on height { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }

        Mascot {
            id: mascot
            s: w.s
            atBottom: true
            allowed: w.walking
            x: w.posX - width / 2
            y: w.edgeY - 46 * w.s - (w.moving ? Math.abs(Math.sin(w.stepT)) * 2.2 * w.s : 0)
            Behavior on y { enabled: !w.moving; NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
        }
    }
}
