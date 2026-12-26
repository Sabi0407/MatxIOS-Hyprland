pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "../Singletons"

/**
 * Fond d'écran de l'île (remplace l'ancien démon de fond d'écran). Une fenêtre « Arrière-plan » par écran affiche l'image que
 * scripts/wallpaper.sh publie dans ~/.local/state/dynamique-island/wallpaper-show.json :
 *   { fit, seq, outs: { <écran>: { src, t, dur, seq } } }
 *   src   : image affichée ;
 *   t/dur : effet (none, fondu = fondu simple des aperçus, iris, persiennes, mosaique, diagonale, zoom, random = l'une des cinq au hasard) et durée en ms.
 * Ajustement (fit) : crop = remplir, fit = tout voir, stretch = étirer, no = taille d'origine centrée.
 * Au démarrage de l'île, le dernier fond publié s'affiche tout de suite, sans transition.
 */
Scope {
    id: root

    readonly property string showFile: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
        + "/dynamique-island/wallpaper-show.json"
    property var show: ({ fit: "crop", outs: ({}) })
    /** Vrai dès qu'un écran affiche son image : shell.qml attend ce moment pour charger le reste de l'île (le fond d'abord). */
    property bool pret: false

    FileView {
        path: root.showFile
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { root.show = JSON.parse(text()); } catch (e) { }
        }
    }

    // ── Parallaxe : le fond, à peine agrandi, glisse un peu à chaque changement de bureau (bureaux 1-5 et 6-10, un sens commun). ──
    property var wsByScreen: ({})
    Process {
        id: wsProc
        running: Flags.wallParallax
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    var mons = JSON.parse(this.text), out = Object.assign({}, root.wsByScreen);
                    for (var i = 0; i < mons.length; i++) {
                        var id = mons[i].activeWorkspace ? mons[i].activeWorkspace.id : 0;
                        // hors 1-10 (bureau vide de Super+D, spéciaux) : on ne bouge pas
                        if (id >= 1 && id <= 10)
                            out[mons[i].name] = (id - 1) % 5;
                    }
                    root.wsByScreen = out;
                } catch (e) { }
            }
        }
    }
    Connections {
        target: Hyprland
        enabled: Flags.wallParallax
        function onRawEvent(event) {
            var n = event.name;
            if (n === "workspacev2" || n === "focusedmonv2" || n === "moveworkspacev2" || n === "monitoraddedv2")
                wsProc.running = true;
        }
    }

    /** Une image fixe à la taille de l'écran. */
    component Pic: Item {
        id: pic
        property string src: ""
        property string fit: "crop"
        /** Vrai quand l'image est décodée (la transition attend ce moment : sinon l'image arrive en retard et la transition ne se voit pas). */
        property bool ready: false
        onSrcChanged: ready = false
        readonly property int mode: fit === "fit" ? Image.PreserveAspectFit
            : (fit === "stretch" ? Image.Stretch : (fit === "no" ? Image.Pad : Image.PreserveAspectCrop))
        Loader {
            anchors.fill: parent
            active: pic.src !== ""
            sourceComponent: Image {
                onStatusChanged: if (status === Image.Ready) pic.ready = true
                Component.onCompleted: if (status === Image.Ready) pic.ready = true
                source: "file://" + pic.src
                fillMode: pic.mode
                asynchronous: true
                cache: false
                smooth: true
                // Décodée à la taille de l'écran : au-delà (ancien ×1,5), un fond 1080p était agrandi pour rien et pesait 2,25× plus en mémoire.
                sourceSize.width: pic.fit === "no" ? 0 : Math.round(pic.width)
                sourceSize.height: pic.fit === "no" ? 0 : Math.round(pic.height)
            }
        }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Background
            WlrLayershell.namespace: "dynamique-island-wallpaper"
            color: "black"
            mask: Region { }
            visible: cur !== ""

            // Fond de cet écran ; s'il n'a pas (encore) d'entrée dans le fichier (écran branché après la dernière publication),
            // il reprend le fond le plus récent d'un autre écran plutôt que de rester noir.
            readonly property var mine: {
                var o = root.show.outs;
                if (!o)
                    return null;
                if (o[modelData.name])
                    return o[modelData.name];
                var best = null;
                for (var k in o)
                    if (o[k] && o[k].src && (best === null || (o[k].seq || 0) > (best.seq || 0)))
                        best = o[k];
                return best;
            }
            readonly property string fit: root.show.fit || "crop"
            property string cur: ""
            property string inc: ""
            property real p: 0
            property string ttype: "fade"
            property int lastSeq: -1

            onMineChanged: apply()
            Component.onCompleted: apply()

            /** Les cinq transitions : iris (cercle depuis un point au hasard), persiennes (bandes qui s'ouvrent en alternance),
             *  mosaïque (tuiles qui apparaissent dans le désordre), diagonale (balayage à bord doux), zoom (fondu avec léger zoom). */
            readonly property var kinds: ["iris", "persiennes", "mosaique", "diagonale", "zoom"]
            property real irisX: 0.5
            property real irisY: 0.5
            property var tileRnd: []
            readonly property int tilesX: 20
            readonly property int tilesY: 12
            readonly property int blinds: 10

            function apply() {
                var m = win.mine;
                if (!m || m.seq === win.lastSeq || !m.src)
                    return;
                win.lastSeq = m.seq;
                anim.stop();
                win.pending = false;
                startTimeout.stop();
                win.settling = false;
                settleTimer.stop();
                // Transition interrompue : on garde l'image qui dominait (l'entrante seulement si elle était plus qu'à moitié visible), sans saut.
                if (win.inc !== "") { if (win.p >= 0.5) win.cur = win.inc; win.inc = ""; }
                win.p = 0;
                var t = m.t || "random";
                var dur = m.dur || 0;
                if (win.cur === "" || t === "none" || dur <= 0) {
                    win.cur = m.src;
                    return;
                }
                // « random » (et toute ancienne valeur inconnue) : une des cinq au hasard.
                if (t !== "fondu" && win.kinds.indexOf(t) < 0)
                    t = win.kinds[Math.floor(Math.random() * win.kinds.length)];
                win.ttype = t;
                win.irisX = 0.15 + Math.random() * 0.7;
                win.irisY = 0.15 + Math.random() * 0.7;
                var r = [];
                for (var k = 0; k < win.tilesX * win.tilesY; k++) r.push(Math.random());
                win.tileRnd = r;
                win.inc = m.src;
                anim.duration = dur;
                win.pending = true;
                startTimeout.restart();
                win.startIfReady();
            }

            property bool settling: false
            function settleIfReady() {
                if (win.settling && basePic.ready) win.finishSettle();
            }
            function finishSettle() {
                settleTimer.stop();
                win.settling = false;
                win.inc = "";
                win.p = 0;
            }
            Timer { id: settleTimer; interval: 2500; onTriggered: win.finishSettle() }
            Connections {
                target: basePic
                function onReadyChanged() {
                    win.settleIfReady();
                    if (basePic.ready)
                        root.pret = true;
                }
            }

            // La transition ne démarre qu'une fois la nouvelle image décodée (au plus 4 s d'attente).
            property bool pending: false
            function startIfReady() {
                if (win.pending && win.inc !== "" && incPic.ready) {
                    win.pending = false;
                    startTimeout.stop();
                    anim.restart();
                }
            }
            Connections {
                target: incPic
                function onReadyChanged() { win.startIfReady(); }
            }
            Timer {
                id: startTimeout
                interval: 4000
                onTriggered: { if (win.pending) { win.pending = false; anim.restart(); } }
            }

            NumberAnimation {
                id: anim
                target: win
                property: "p"
                from: 0
                to: 1
                easing.type: Easing.InOutCubic
                onFinished: {
                    // L'image entrante reste affichée (masque plein) jusqu'à ce que l'image en place ait fini de se charger : sinon un
                    // éclair noir passait pendant le rechargement.
                    win.p = 1;
                    win.settling = true;
                    settleTimer.restart();
                    win.cur = win.inc;
                    win.settleIfReady();
                }
            }

            // Position dans la rangée de bureaux : -1 (premier) … 1 (dernier) ; 0 quand la parallaxe est coupée.
            property real par: (Flags.wallParallax && root.wsByScreen[modelData.name] !== undefined)
                ? (root.wsByScreen[modelData.name] - 2) / 2 : 0
            Behavior on par { NumberAnimation { duration: Flags.reduceMotion ? 0 : 700; easing.type: Easing.OutCubic } }
            readonly property real parZoom: Flags.wallParallax ? 1.05 : 1

            Item {
                width: parent.width
                height: parent.height
                transform: [
                    Scale { origin.x: win.width / 2; origin.y: win.height / 2; xScale: win.parZoom; yScale: win.parZoom },
                    Translate { x: -win.par * win.width * (win.parZoom - 1) / 2 }
                ]

                // Image en place ; au zoom, elle recule un peu pendant que la nouvelle arrive.
                Item {
                    anchors.fill: parent
                    scale: (win.inc !== "" && win.ttype === "zoom") ? 1 - 0.05 * win.p : 1
                    Pic { id: basePic; anchors.fill: parent; src: win.cur; fit: win.fit }
                }

                Item {
                    id: topWrap
                    anchors.fill: parent
                    visible: win.inc !== ""
                    readonly property bool zoom: win.ttype === "zoom"
                    readonly property bool fade: zoom || win.ttype === "fondu"
                    opacity: fade ? win.p : 1
                    layer.enabled: win.inc !== "" && !fade
                    layer.effect: MultiEffect {
                        maskEnabled: true
                        maskSource: maskItem
                    }
                    Item {
                        anchors.fill: parent
                        scale: topWrap.zoom ? 1.12 - 0.12 * win.p : 1
                        Pic { id: incPic; anchors.fill: parent; src: win.inc; fit: win.fit }
                    }
                }

                /** Masque de la transition (opaque = nouvelle image visible). */
                Item {
                    id: maskItem
                    anchors.fill: parent
                    // Pas « visible: false » : un calque invisible n'est pas redessiné et le masque restait vide. Dessous
                    // l'image en place et quasi transparent, il est mis à jour sans se voir.
                    z: -10
                    opacity: 0.01
                    visible: true
                    // Calque plein écran (une texture de la taille de l'écran) seulement pendant une transition.
                    layer.enabled: win.inc !== ""
                    readonly property real w: width
                    readonly property real h: height
                    readonly property real diag: Math.sqrt(w * w + h * h)

                    // Iris : cercle qui grandit depuis un point au hasard, jusqu'à couvrir l'écran.
                    Rectangle {
                        visible: win.ttype === "iris"
                        readonly property real cx: maskItem.w * win.irisX
                        readonly property real cy: maskItem.h * win.irisY
                        readonly property real dx: Math.max(cx, maskItem.w - cx)
                        readonly property real dy: Math.max(cy, maskItem.h - cy)
                        readonly property real reach: 2 * Math.sqrt(dx * dx + dy * dy)
                        width: Math.max(1, reach * win.p); height: width; radius: width / 2
                        x: cx - width / 2; y: cy - height / 2
                        color: "white"
                    }

                    // Persiennes : des bandes horizontales qui s'ouvrent, une sur deux vers le haut, l'autre vers le bas.
                    Repeater {
                        model: win.ttype === "persiennes" ? win.blinds : 0
                        Rectangle {
                            required property int index
                            readonly property real bh: maskItem.h / win.blinds
                            width: maskItem.w
                            height: bh * Math.min(1, win.p * 1.05)
                            y: index % 2 === 0 ? index * bh : (index + 1) * bh - height
                            color: "white"
                        }
                    }

                    // Mosaïque : tuiles qui apparaissent dans le désordre.
                    Repeater {
                        model: win.ttype === "mosaique" ? win.tilesX * win.tilesY : 0
                        Rectangle {
                            required property int index
                            width: Math.ceil(maskItem.w / win.tilesX) + 1
                            height: Math.ceil(maskItem.h / win.tilesY) + 1
                            x: (index % win.tilesX) * maskItem.w / win.tilesX
                            y: Math.floor(index / win.tilesX) * maskItem.h / win.tilesY
                            readonly property real th: win.tileRnd.length > index ? win.tileRnd[index] : 0
                            color: Qt.rgba(1, 1, 1, Math.max(0, Math.min(1, (win.p - th * 0.7) / 0.3)))
                        }
                    }

                    // Diagonale : balayage incliné à bord doux.
                    Item {
                        visible: win.ttype === "diagonale"
                        width: maskItem.diag * 1.3; height: width
                        x: (maskItem.w - width) / 2; y: (maskItem.h - height) / 2
                        rotation: 35
                        Rectangle {
                            id: sweep
                            readonly property real soft: 280
                            width: Math.max(1, (parent.width + soft) * win.p); height: parent.height
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: "white" }
                                GradientStop { position: Math.max(0, Math.min(0.999, 1 - sweep.soft / Math.max(1, sweep.width))); color: "white" }
                                GradientStop { position: 1.0; color: "#00ffffff" }
                            }
                        }
                    }
                }
            }
        }
    }
}
