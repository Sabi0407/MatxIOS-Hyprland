pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes
import "../Singletons"

/**
 * Mascotte de l'île quand je ne fais rien : une chauve-souris, une méduse ou un kitsune, au choix dans Réglages › Apparence ›
 * Animations de l'île (Flags.mascotKind : "bat", "jelly", "fox"). Style sobre : pas de visage expressif ni de « z », seulement le corps et ses mouvements.
 * Après 2 min sans rien faire, elle sort de derrière l'île ; à 3 min 30 elle s'endort ; au premier mouvement, elle part se
 * remettre à l'abri.
 *  - Chauve-souris, noir et blanc : pendue la tête en bas sous l'île (debout dessus si l'île est en bas), ailes repliées ;
 *    elle les étire de temps en temps, s'enroule dedans pour dormir en se balançant, et les déploie en battant au réveil.
 *  - Méduse, couleurs naturelles (méduse lune : cloche bleu pâle à contour bleu, quatre anneaux violets, frange, bras oraux) :
 *    flotte en se contractant ; endormie, elle pulse lentement et s'estompe.
 *  - Kyubi (Kurama de Naruto en version mini, à la demande) : grosse tête orange aux touffes de joues, longues oreilles à
 *    l'intérieur noir, traînées noires des yeux aux oreilles, yeux rouges mi-clos à pupille fendue, grande bouche aux dents
 *    pointues, bras croisés, neuf grosses queues recourbées en éventail, deux flammes de chakra autour ; il resserre ses
 *    queues pour dormir (flammes éteintes) et les ébouriffe au réveil. Il flotte sous l'île, s'assoit dessus si elle est en bas.
 * Les durées viennent de MascotWatch (IdleMonitor) ; ici, seulement le dessin et les animations. Purement visuelle : aucun clic.
 * Le dessin est fait dans une grille de 58 × 48 unités, agrandie par `s` ; les animations ne tournent que si elle est visible.
 * `allowed` : faux quand l'île n'est pas au repos (carte ouverte, notification, plein écran…) ; une réaction (MascotWatch.poke)
 * la garde visible le temps du sursaut ou de la pirouette. Fatiguée sous 15 % de batterie, elle danse sur les basses de la musique.
 */
Item {
    id: m

    property real s: 1
    property bool atBottom: false
    property bool allowed: true

    /** Personnage : "bat", "jelly" ou "fox" (Flags.mascotKind par défaut). */
    property string kind: Flags.mascotKind
    readonly property bool jelly: kind === "jelly"
    readonly property bool fox: kind === "fox"
    readonly property bool bat: !jelly && !fox
    /** Vrai le temps d'une réaction : elle reste visible même si une notification fait grandir l'île, puis se cache. */
    property bool reacting: false
    readonly property bool shown: (allowed || reacting) && MascotWatch.present
    /** Elle dort, après un court moment où elle s'installe (`settling`). */
    property bool asleep: false
    readonly property bool settling: MascotWatch.sleepy && !asleep && shown
    /** Sursaut : retour de l'utilisateur, ou réaction à une notification (jolt). */
    property bool jolt: false
    readonly property bool startled: (MascotWatch.startled && !MascotWatch.peek) || jolt
    readonly property bool tired: MascotWatch.tired
    /** Danse : musique en cours, éveillée. */
    readonly property bool dancing: shown && MascotWatch.music && !asleep && !settling
    /** Clé propre à chaque mascotte (une par écran, plus l'aquarium et la promenade) pour la capture du son. */
    readonly property string audioKey: "mascot-" + Math.random().toString(36).slice(2, 9)
    onDancingChanged: AudioLevel.want(m.audioKey, dancing)
    Component.onDestruction: AudioLevel.want(m.audioKey, false)
    /** Accessoire porté (MascotWatch.hat par défaut ; "" pour aucun, comme dans l'aquarium). */
    property string hatType: MascotWatch.hat
    /** Battement : basses de la musique, attaque rapide et retombée douce. */
    property real beat: 0
    Timer {
        interval: 40
        repeat: true
        running: m.dancing
        onTriggered: {
            var lv = AudioLevel.levels, t = Math.min(1, Math.max(lv[0] || 0, 0.8 * (lv[1] || 0)));
            m.beat += (t - m.beat) * (t > m.beat ? 0.6 : 0.15);
            if (m.jelly) m.pulse = m.beat;
        }
        onRunningChanged: if (!running) m.beat = 0
    }

    // ── Réactions : sursaut (notification) ou pirouette avec deux petits sauts (travail terminé)
    property real spin: 0
    Connections {
        target: MascotWatch
        function onReactTickChanged() {
            if (!m.shown) return;
            m.reacting = true;
            reactHold.restart();
            if (MascotWatch.react === "joy") { joyAnim.restart(); }
            else { m.jolt = true; joltTimer.restart(); hop.restart(); if (m.jelly) pulseAnim.restart(); }
        }
    }
    Timer { id: reactHold; interval: 1100; onTriggered: m.reacting = false }
    Timer { id: joltTimer; interval: 700; onTriggered: m.jolt = false }
    SequentialAnimation {
        id: joyAnim
        ParallelAnimation {
            NumberAnimation { target: m; property: "spin"; from: 0; to: 360; duration: 620; easing.type: Easing.InOutCubic }
            SequentialAnimation {
                NumberAnimation { target: m; property: "hopY"; to: (m.atBottom ? -6 : 6) * m.s; duration: 150; easing.type: Easing.OutQuad }
                NumberAnimation { target: m; property: "hopY"; to: 0; duration: 160; easing.type: Easing.InQuad }
                NumberAnimation { target: m; property: "hopY"; to: (m.atBottom ? -4 : 4) * m.s; duration: 140; easing.type: Easing.OutQuad }
                NumberAnimation { target: m; property: "hopY"; to: 0; duration: 170; easing.type: Easing.InQuad }
            }
        }
        PropertyAction { target: m; property: "spin"; value: 0 }
    }

    width: 58 * s
    height: 48 * s
    visible: appear > 0.01
    opacity: Math.min(1, appear * 1.4)

    /** 0 = cachée derrière l'île, 1 = sortie. */
    property real appear: shown ? 1 : 0
    Behavior on appear { NumberAnimation { duration: m.shown ? 650 : 420; easing.type: m.shown ? Easing.OutCubic : Easing.InCubic } }

    property real hopY: 0
    transform: Translate { y: (1 - m.appear) * (m.atBottom ? 1 : -1) * m.height * 0.95 + m.hopY }

    // ── Couleurs : chauve-souris noir et blanc, méduse lune
    readonly property color batBody: "#141416"
    readonly property color batHead: "#1a1a1c"
    readonly property color batWing: "#0f0f11"
    readonly property color batRim: "#9c9ca0"
    readonly property color bellTop: Qt.rgba(0.90, 0.95, 1.0, 0.97)
    readonly property color bellLow: Qt.rgba(0.60, 0.74, 0.97, 0.92)
    readonly property color bellRim: "#4c6cc2"
    readonly property color gonad: "#9358d4"
    readonly property color armColor: "#86a2e4"
    readonly property color fringe: "#7f99dc"

    // ── Sommeil : après un court moment pour s'installer ; un réveil la réveille tout de suite
    onSettlingChanged: {
        if (settling) sleepTimer.restart(); else sleepTimer.stop();
        calm();
    }
    Timer { id: sleepTimer; interval: 1700; onTriggered: m.asleep = true }
    onShownChanged: if (!shown) m.asleep = false
    onAsleepChanged: {
        calm();
        if (pulseAnim.running) pulseAnim.restart();
    }
    Connections {
        target: MascotWatch
        function onSleepyChanged() { if (!MascotWatch.sleepy) m.asleep = false; }
    }
    onStartledChanged: if (startled) { hop.restart(); if (jelly) pulseAnim.restart(); }
    SequentialAnimation {
        id: hop
        NumberAnimation { target: m; property: "hopY"; to: (m.atBottom ? 4 : -4) * m.s; duration: 110; easing.type: Easing.OutQuad }
        NumberAnimation { target: m; property: "hopY"; to: 0; duration: 260; easing.type: Easing.OutQuad }
    }
    /** Coupe l'étirement d'ailes en cours (installation, sommeil). */
    function calm(): void { stretch.stop(); stretchK = 0; }

    // ── Yeux de la chauve-souris (deux points) : clignements éveillée, fermés endormie
    property real lid: 1
    Timer {
        interval: 3200
        repeat: true
        running: m.shown && !m.jelly && !m.asleep && !m.settling
        onTriggered: { blink.restart(); interval = 2500 + Math.floor(Math.random() * 4500); }
    }
    SequentialAnimation {
        id: blink
        NumberAnimation { target: m; property: "lid"; to: 0; duration: 70 }
        NumberAnimation { target: m; property: "lid"; to: 1; duration: 110 }
    }
    // Fermeture lente, réouverture immédiate (un Behavior rouvrait les yeux en 700 ms au réveil)
    readonly property real lidTarget: asleep ? 0 : (settling ? 0.4 : 1)
    onLidTargetChanged: {
        blink.stop();
        if (lidTarget < 1) { lidAnim.to = lidTarget; lidAnim.restart(); }
        else { lidAnim.stop(); lid = 1; }
    }
    NumberAnimation { id: lidAnim; target: m; property: "lid"; duration: 700; easing.type: Easing.InOutQuad }

    // ── Chauve-souris : angle des ailes depuis l'épaule (0 = déployée, ~78 = repliée, ~98 = enroulée autour du corps)
    property real wingBase: asleep ? 98 : (settling ? 55 : (tired ? 90 : 78))
    Behavior on wingBase { NumberAnimation { duration: 650; easing.type: Easing.InOutQuad } }
    property real stretchK: 0
    property real flapK: 0
    readonly property real wingRot: startled ? 6 + flapK * 44 : wingBase - stretchK * 42
    /** 0 = aile déployée, 1 = repliée en cape. */
    readonly property real foldK: Math.max(0, Math.min(1, (wingRot - 10) / 66))
    Timer {
        interval: 6000
        repeat: true
        running: m.visible && m.bat && !m.asleep && !m.settling && !m.startled
        onTriggered: { stretch.restart(); interval = 6000 + Math.floor(Math.random() * 7000); }
    }
    SequentialAnimation {
        id: stretch
        NumberAnimation { target: m; property: "stretchK"; to: 1; duration: 420; easing.type: Easing.OutCubic }
        PauseAnimation { duration: 500 }
        NumberAnimation { target: m; property: "stretchK"; to: 0; duration: 560; easing.type: Easing.InOutQuad }
    }
    SequentialAnimation {
        running: m.startled && m.bat
        loops: Animation.Infinite
        NumberAnimation { target: m; property: "flapK"; to: 1; duration: 90; easing.type: Easing.OutQuad }
        NumberAnimation { target: m; property: "flapK"; to: 0; duration: 110; easing.type: Easing.InQuad }
    }
    // Balancement autour des pattes : léger éveillée, plus ample endormie
    property real swingK: 0
    SequentialAnimation on swingK {
        running: m.visible && m.bat
        loops: Animation.Infinite
        NumberAnimation { from: -1; to: 1; duration: 1600; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: -1; duration: 1600; easing.type: Easing.InOutSine }
    }
    property real swingAmp: startled ? 0 : (asleep ? 6 : (dancing ? 2 + 7 * beat : 2))
    Behavior on swingAmp { NumberAnimation { duration: 900 } }

    // ── Méduse : ondulation (frange, bras) et contraction de la cloche
    property real wave: 0
    NumberAnimation on wave {
        running: m.visible && (m.jelly || m.fox)
        loops: Animation.Infinite
        from: 0
        to: 2 * Math.PI
        duration: 2800
    }
    property real pulse: 0
    SequentialAnimation {
        id: pulseAnim
        running: m.visible && m.jelly && !m.dancing
        loops: Animation.Infinite
        NumberAnimation { target: m; property: "pulse"; to: m.tired ? 0.7 : 1; duration: m.asleep ? 900 : (m.tired ? 700 : 380); easing.type: Easing.OutQuad }
        NumberAnimation { target: m; property: "pulse"; to: 0; duration: m.asleep ? 2400 : (m.tired ? 2200 : 1300); easing.type: Easing.InOutSine }
        PauseAnimation { duration: m.asleep ? 700 : (m.tired ? 900 : 300) }
    }
    property real tentAmp: startled ? 26 : (asleep ? 6 : (settling ? 9 : 13))
    Behavior on tentAmp { NumberAnimation { duration: 600 } }

    // ── Kitsune : éventail des queues (angle de base et écartement), ondulation, oreilles, souffle, flammes
    readonly property color foxFur: "#ec681b"
    readonly property color foxTail: "#e8601a"
    readonly property color foxLine: "#561f08"
    readonly property color foxMark: "#140a06"
    readonly property color foxLight: "#f8964c"
    readonly property color foxEye: "#140a06"
    readonly property color foxIris: "#e31b1b"
    /** Écartement de l'éventail (1 = 17° entre deux queues) : grand ouvert éveillé, resserré derrière lui pour dormir
     *  (seules les pointes dépassent autour de la tête), ébouriffé au réveil. */
    property real tailSpread: startled ? 1.25 : (asleep ? 0.38 : (settling ? 0.65 : (tired ? 0.72 : 1)))
    Behavior on tailSpread { NumberAnimation { duration: m.startled ? 200 : 900; easing.type: Easing.InOutQuad } }
    property real tailSway: startled ? 0 : (asleep ? 1.2 : (dancing ? 4 + 11 * beat : 4))
    Behavior on tailSway { enabled: !m.dancing; NumberAnimation { duration: 700 } }
    /** Oreilles : 0 = dressées, 1 = couchées (sommeil) ; frémissement de temps en temps. */
    property real earK: asleep ? 1 : (settling || tired ? 0.5 : 0)
    Behavior on earK { NumberAnimation { duration: 700; easing.type: Easing.InOutQuad } }
    property real earTwitch: 0
    Timer {
        interval: 5000
        repeat: true
        running: m.visible && m.fox && !m.asleep && !m.settling
        onTriggered: { twitch.restart(); interval = 4000 + Math.floor(Math.random() * 6000); }
    }
    SequentialAnimation {
        id: twitch
        NumberAnimation { target: m; property: "earTwitch"; to: 1; duration: 80 }
        NumberAnimation { target: m; property: "earTwitch"; to: 0; duration: 160 }
        NumberAnimation { target: m; property: "earTwitch"; to: 0.7; duration: 70 }
        NumberAnimation { target: m; property: "earTwitch"; to: 0; duration: 150 }
    }
    property real breathe: 0
    SequentialAnimation on breathe {
        running: m.visible && m.fox
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: m.asleep ? 1900 : 1300; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: m.asleep ? 2300 : 1500; easing.type: Easing.InOutSine }
    }
    property real fireK: asleep ? 0 : (settling || tired ? 0.35 : 1)
    Behavior on fireK { NumberAnimation { duration: 1100 } }

    // ── Aile de chauve-souris : membrane festonnée, bras et trois doigts, pouce au poignet ; pivote à l'épaule.
    // Repliée, elle se raccourcit en cape le long du corps (foldK) ; les os ne se voient que déployée. `rim` : voir BatShape.
    component Wing: Shape {
        id: wing
        property bool isLeft: false
        property bool rim: false
        width: 1
        height: 1
        preferredRendererType: Shape.CurveRenderer
        transform: [
            Scale { xScale: 1 - 0.45 * m.foldK; yScale: 1 - 0.3 * m.foldK },
            Rotation { angle: wing.isLeft ? -m.wingRot : m.wingRot }
        ]
        ShapePath {
            fillColor: wing.rim ? "transparent" : m.batWing
            strokeColor: wing.rim ? m.batRim : "transparent"
            strokeWidth: wing.rim ? 1.3 : 0
            joinStyle: ShapePath.RoundJoin
            PathSvg {
                path: wing.isLeft
                    ? "M 0 0 L -13 -8 L -26 -4 Q -23 -0.5 -24 5 Q -19.5 4.5 -17 10 Q -10 6 -1.5 8 Z"
                    : "M 0 0 L 13 -8 L 26 -4 Q 23 -0.5 24 5 Q 19.5 4.5 17 10 Q 10 6 1.5 8 Z"
            }
        }
        ShapePath {
            fillColor: "transparent"
            strokeColor: wing.rim ? "transparent" : Qt.rgba(1, 1, 1, 0.3 * (1 - m.foldK))
            strokeWidth: 0.5
            capStyle: ShapePath.RoundCap
            PathSvg {
                path: wing.isLeft
                    ? "M -13 -8 L -24 5 M -13 -8 L -17 10 M -13 -8 L -11.6 -10.2"
                    : "M 13 -8 L 24 5 M 13 -8 L 17 10 M 13 -8 L 11.6 -10.2"
            }
        }
    }

    // ── Queue de Kyubi : grosse flamme de fourrure recourbée vers l'extérieur (miroir à gauche), reflet clair ; pivote autour de
    // la hanche (origine).
    component FoxTail: Item {
        id: ft
        property int idx: 0
        width: 1
        height: 1
        rotation: (ft.idx - 4) * 17 * m.tailSpread + m.tailSway * Math.sin(m.wave + ft.idx * 0.7)
        transformOrigin: Item.TopLeft
        Shape {
            preferredRendererType: Shape.CurveRenderer
            transform: Scale { xScale: ft.idx < 4 ? -1 : 1 }
            ShapePath {
                fillColor: m.foxTail
                strokeColor: m.foxLine
                strokeWidth: 0.9
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: "M -2.6 0 C -8.4 -6.4 -9.8 -17.6 -5.2 -26.6 C -3.6 -29.8 -0.4 -32 2.8 -31.2 C 1 -29.2 0.8 -26.6 2 -24 C 5.8 -16 6.8 -7 2.6 0 Z" }
            }
            ShapePath {
                fillColor: "transparent"
                strokeColor: m.foxLight
                strokeWidth: 0.8
                capStyle: ShapePath.RoundCap
                PathSvg { path: "M -1.2 -4 C -4.6 -10 -5.6 -17.4 -3.2 -23.6" }
            }
        }
    }
    // ── Flamme de chakra (halo orangé + cœur jaune pâle), qui flotte autour du renard.
    component FoxFire: Shape {
        width: 1
        height: 1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Qt.rgba(1.0, 0.42, 0.12, 0.5)
            strokeColor: "transparent"
            strokeWidth: 0
            PathSvg { path: "M 0 -5 C 2.4 -2.4 3.8 -0.2 3.8 1.6 C 3.8 3.9 2 4.8 0 4.8 C -2 4.8 -3.8 3.9 -3.8 1.6 C -3.8 -0.2 -2.4 -2.4 0 -5 Z" }
        }
        ShapePath {
            fillColor: Qt.rgba(1.0, 0.86, 0.55, 0.95)
            strokeColor: "transparent"
            strokeWidth: 0
            PathSvg { path: "M 0 -2.6 C 1.3 -1.1 2 0.2 2 1.3 C 2 2.5 1.1 3 0 3 C -1.1 3 -2 2.5 -2 1.3 C -2 0.2 -1.3 -1.1 0 -2.6 Z" }
        }
    }

    // ── Accessoire de saison, dessiné debout, base au point d'origine (posé sur la tête) : bonnet de Noël (pompon qui
    // retombe), chapeau de fête (cône à pois), chapeau de sorcière (bord large).
    component Hat: Shape {
        id: hat
        property string type: m.hatType
        width: 1
        height: 1
        visible: type !== ""
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: hat.type === "noel" ? "#d8282f" : (hat.type === "fete" ? "#4f86f7" : "transparent")
            strokeColor: hat.type === "noel" ? "#8e1419" : (hat.type === "fete" ? "#2a4fa8" : "transparent")
            strokeWidth: 0.5
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: hat.type === "noel" ? "M -5 0 Q -4 -6.5 1 -9.4 Q 4.4 -11 6.8 -6.6 Q 4.2 -7.8 2.6 -6.2 Q 3.6 -3 5 0 Z"
                : (hat.type === "fete" ? "M -4.2 0 L 0 -10.5 L 4.2 0 Q 0 1.1 -4.2 0 Z" : "") }
        }
        ShapePath {
            fillColor: hat.type === "halloween" ? "#2a2140" : "transparent"
            strokeColor: hat.type === "halloween" ? "#120d1f" : "transparent"
            strokeWidth: 0.5
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: hat.type === "halloween" ? "M -7.4 0.2 Q 0 -2.6 7.4 0.2 Q 0 1.6 -7.4 0.2 Z M -3.6 -0.8 Q -1.6 -6.2 2.4 -11.2 Q 1.8 -6.8 3.6 -0.8 Q 0 0 -3.6 -0.8 Z" : "" }
        }
        // Bordure blanche et pompon (Noël), pois et pompon (fête), ruban (sorcière)
        ShapePath {
            fillColor: hat.type === "noel" ? "#f5f5f2" : (hat.type === "fete" ? "#ffd84a" : (hat.type === "halloween" ? "#e8862a" : "transparent"))
            strokeColor: hat.type === "noel" ? "#b9b9b4" : "transparent"
            strokeWidth: 0.4
            PathRectangle { x: hat.type === "noel" ? -5.9 : 0; y: hat.type === "noel" ? -1.5 : 0; width: hat.type === "noel" ? 11.8 : 0; height: hat.type === "noel" ? 3 : 0; radius: 1.5 }
            PathAngleArc { centerX: hat.type === "noel" ? 6.9 : (hat.type === "fete" ? 0 : 0); centerY: hat.type === "noel" ? -6.6 : (hat.type === "fete" ? -10.6 : 0)
                radiusX: hat.type === "halloween" ? 0 : 1.6; radiusY: hat.type === "halloween" ? 0 : 1.6; startAngle: 0; sweepAngle: 360 }
            PathAngleArc { centerX: -1.6; centerY: -2.6; radiusX: hat.type === "fete" ? 0.8 : 0; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            PathAngleArc { centerX: 1.3; centerY: -5.4; radiusX: hat.type === "fete" ? 0.7 : 0; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            PathAngleArc { centerX: 1.9; centerY: -1.6; radiusX: hat.type === "fete" ? 0.7 : 0; radiusY: radiusX; startAngle: 0; sweepAngle: 360 }
            PathRectangle { x: hat.type === "halloween" ? -3.3 : 0; y: hat.type === "halloween" ? -2.4 : 0; width: hat.type === "halloween" ? 6.8 : 0; height: hat.type === "halloween" ? 1.4 : 0; radius: 0.3 }
        }
    }

    // ── Chauve-souris dessinée debout, deux fois : d'abord un liseré gris (trait large, rim), puis la silhouette noire
    // par-dessus. Seul le contour extérieur reste visible, sans trait à l'intérieur de la silhouette. Tout en tracés
    // vectoriels (nets à toutes les échelles ; un Rectangle agrandi par Scale devient flou).
    component BatShape: Item {
        id: bs
        property bool rim: false
        width: 58
        height: 48
        // Pattes (accrochées au bord de l'île) et corps
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillRule: ShapePath.WindingFill
                fillColor: bs.rim ? "transparent" : m.batBody
                strokeColor: bs.rim ? m.batRim : "transparent"
                strokeWidth: bs.rim ? 1.3 : 0
                PathRectangle { x: 26.05; y: 35; width: 1.5; height: 9; radius: 0.75 }
                PathRectangle { x: 30.45; y: 35; width: 1.5; height: 9; radius: 0.75 }
                PathRectangle { x: 22; y: 16; width: 14; height: 22; radius: 7 }
            }
        }
        Wing { x: 23.5; y: 19; isLeft: true; rim: bs.rim }
        Wing { x: 34.5; y: 19; rim: bs.rim }
        // Oreilles pointues et tête
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: bs.rim ? "transparent" : m.batHead
                strokeColor: bs.rim ? m.batRim : "transparent"
                strokeWidth: bs.rim ? 1.3 : 0
                joinStyle: ShapePath.RoundJoin
                PathSvg { path: "M 23.4 9.5 L 22.9 0.8 Q 23.1 0 23.8 0.6 L 28 7.4 Z M 34.6 9.5 L 35.1 0.8 Q 34.9 0 34.2 0.6 L 30 7.4 Z" }
            }
            ShapePath {
                fillColor: bs.rim ? "transparent" : m.batHead
                strokeColor: bs.rim ? m.batRim : "transparent"
                strokeWidth: bs.rim ? 1.3 : 0
                PathRectangle { x: 22.5; y: 6.5; width: 13; height: 11; radius: 5.5 }
            }
        }
    }

    Item {
        width: 58
        height: 48
        transform: [
            Rotation { origin.x: 29; origin.y: 24; angle: m.spin },
            Scale { xScale: m.s; yScale: m.s }
        ]

        // ═══ Chauve-souris
        Item {
            anchors.fill: parent
            visible: m.bat
            // Un peu plus grande que la grille, et balancée, autour des pattes (qui restent au bord de l'île)
            transform: [
                Scale { origin.x: 29; origin.y: m.atBottom ? 44 : 4; xScale: 1.2; yScale: 1.2 },
                Rotation { origin.x: 29; origin.y: m.atBottom ? 44 : 4; angle: m.swingK * m.swingAmp }
            ]

            Item {
                anchors.fill: parent
                // Dessinée debout ; retournée pour pendre sous l'île
                rotation: m.atBottom ? 0 : 180

                BatShape { rim: true }
                BatShape {}
                Hat { x: 29; y: 7.2; rotation: -8; scale: 0.9 }
                // Yeux : deux points blancs
                Shape {
                    anchors.fill: parent
                    visible: m.lid > 0.05
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: "#f4f4f4"
                        strokeColor: "transparent"
                        strokeWidth: 0
                        PathRectangle { x: 25.35; y: 11.8 - 0.85 * m.lid; width: 1.7; height: 1.7 * m.lid; radius: Math.min(width, height) / 2 }
                        PathRectangle { x: 30.95; y: 11.8 - 0.85 * m.lid; width: 1.7; height: 1.7 * m.lid; radius: Math.min(width, height) / 2 }
                    }
                }
            }
        }

        // ═══ Méduse lune
        Item {
            width: 58
            height: 48
            visible: m.jelly
            y: (m.atBottom ? -10 : 0) - m.pulse * 2 + Math.sin(m.wave) * 1.1 + (m.tired ? 2.5 : 0)
            opacity: m.asleep ? 0.8 : 1
            Behavior on opacity { NumberAnimation { duration: 1200 } }
            // Les pièces se chevauchent : un calque pour que la transparence soit celle de l'ensemble.
            // Calque rendu à 2× sa taille affichée (s × 1,15) puis lissé : à 58 × 48 px agrandi sans lissage,
            // la méduse était pixelisée.
            layer.enabled: visible
            layer.smooth: true
            layer.mipmap: true
            layer.textureSize: Qt.size(Math.ceil(width * Math.max(1, m.s) * 1.15 * 2), Math.ceil(height * Math.max(1, m.s) * 1.15 * 2))
            transform: Scale { origin.x: 29; origin.y: 11; xScale: 1.15; yScale: 1.15 }

            // Bras oraux : quatre rubans au centre, trois segments chacun, en retard l'un sur l'autre
            Repeater {
                model: [{ x: 23.5, l: 6 }, { x: 27, l: 7.4 }, { x: 31, l: 7.4 }, { x: 34.5, l: 6 }]
                delegate: Item {
                    id: arm
                    required property var modelData
                    required property int index
                    x: modelData.x
                    y: 30
                    Rectangle {
                        x: -width / 2
                        width: 2.5
                        height: arm.modelData.l
                        radius: width / 2
                        color: m.armColor
                        transformOrigin: Item.Top
                        rotation: m.tentAmp * 0.6 * Math.sin(m.wave + arm.index * 1.7)
                        Rectangle {
                            x: (parent.width - width) / 2
                            y: parent.height - width / 2
                            width: 2.1
                            height: arm.modelData.l
                            radius: width / 2
                            color: m.armColor
                            transformOrigin: Item.Top
                            rotation: m.tentAmp * Math.sin(m.wave + arm.index * 1.7 - 0.9)
                            Rectangle {
                                x: (parent.width - width) / 2
                                y: parent.height - width / 2
                                width: 1.6
                                height: arm.modelData.l * 0.85
                                radius: width / 2
                                color: m.armColor
                                transformOrigin: Item.Top
                                rotation: m.tentAmp * Math.sin(m.wave + arm.index * 1.7 - 1.8)
                            }
                        }
                    }
                }
            }

            // Cloche, qui se contracte (plus étroite, plus haute) à chaque poussée ; la frange suit le bord
            Item {
                width: 58
                height: 48
                transform: Scale { origin.x: 29; origin.y: 11; xScale: 1 - m.pulse * 0.09; yScale: 1 + m.pulse * 0.06 }

                // Frange : filaments fins le long du bord
                Repeater {
                    model: 9
                    delegate: Rectangle {
                        id: thread
                        required property int index
                        readonly property real t: (index + 0.5) / 9
                        x: 9.6 + t * 38.8 - width / 2
                        y: 30 + 10 * t * (1 - t) - 0.5
                        width: 0.9
                        height: 6 + 3 * Math.abs(Math.sin(index * 2.3))
                        radius: width / 2
                        color: m.fringe
                        transformOrigin: Item.Top
                        rotation: m.tentAmp * 0.8 * Math.sin(m.wave * 1.3 + thread.index * 0.7)
                    }
                }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: m.bellRim
                        strokeWidth: 1.1
                        joinStyle: ShapePath.RoundJoin
                        fillGradient: LinearGradient {
                            x1: 0; y1: 11
                            x2: 0; y2: 33
                            GradientStop { position: 0.0; color: m.bellTop }
                            GradientStop { position: 1.0; color: m.bellLow }
                        }
                        PathSvg { path: "M 9 30 C 9 18 17.5 11 29 11 C 40.5 11 49 18 49 30 Q 29 35 9 30 Z" }
                    }
                }
                // Quatre anneaux violets vus à travers la cloche (ellipses vectorielles : nettes même petites)
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: Qt.alpha(m.gonad, 0.18)
                        strokeColor: m.gonad
                        strokeWidth: 1.2
                        PathAngleArc { centerX: 21.2; centerY: 21.4; radiusX: 2.5; radiusY: 2.1; startAngle: 0; sweepAngle: 360 }
                        PathAngleArc { centerX: 26.4; centerY: 18.8; radiusX: 2.5; radiusY: 2.1; startAngle: 0; sweepAngle: 360 }
                        PathAngleArc { centerX: 31.6; centerY: 18.8; radiusX: 2.5; radiusY: 2.1; startAngle: 0; sweepAngle: 360 }
                        PathAngleArc { centerX: 36.8; centerY: 21.4; radiusX: 2.5; radiusY: 2.1; startAngle: 0; sweepAngle: 360 }
                    }
                }
                // Reflet discret sur le haut de la cloche
                Rectangle { x: 15.5; y: 15; width: 7; height: 2.4; radius: 1.2; rotation: -24; color: Qt.rgba(1, 1, 1, 0.6) }
                Hat { x: 30; y: 11.8; rotation: -10; scale: 1.05 }
            }
        }

        // ═══ Kitsune
        Item {
            width: 58
            height: 48
            visible: m.fox
            // Sous l'île il flotte (léger bercement), un peu descendu pour que les oreilles dépassent ; posé dessus si l'île est en bas.
            y: (m.atBottom ? 0 : 7 + Math.sin(m.wave) * 0.9) - 1.6 * m.beat

            // Neuf queues depuis la hanche : les extérieures d'abord, la centrale par-dessus
            Item {
                x: 29
                y: 40
                Repeater {
                    model: [0, 8, 1, 7, 2, 6, 3, 5, 4]
                    delegate: FoxTail {
                        required property int modelData
                        idx: modelData
                    }
                }
            }

            // Flammes : dans les coins hauts, devant l'éventail
            FoxFire {
                x: 5 + 2 * Math.sin(m.wave)
                y: 10 + 2.6 * Math.cos(m.wave * 0.8)
                opacity: m.fireK
                scale: 0.95 + 0.12 * Math.sin(m.wave * 3)
            }
            FoxFire {
                x: 53 - 2 * Math.sin(m.wave + 1.3)
                y: 13 + 2.6 * Math.cos(m.wave * 0.9 + 1)
                opacity: m.fireK
                scale: 0.9 + 0.12 * Math.sin(m.wave * 3 + 2)
            }

            // Corps assis (souffle : léger gonflement vers le haut), pieds griffus et bras croisés
            Item {
                width: 58
                height: 48
                transform: Scale { origin.x: 29; origin.y: 46; xScale: 1 + 0.015 * m.breathe; yScale: 1 + 0.03 * m.breathe }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: m.foxFur
                        strokeColor: m.foxLine
                        strokeWidth: 0.9
                        joinStyle: ShapePath.RoundJoin
                        PathSvg { path: "M 21.6 45.6 C 20.4 38 21.4 30 24.6 25.4 L 33.4 25.4 C 36.6 30 37.6 38 36.4 45.6 Z" }
                        PathRectangle { x: 21.6; y: 42.6; width: 6.2; height: 3.8; radius: 1.9 }
                        PathRectangle { x: 30.2; y: 42.6; width: 6.2; height: 3.8; radius: 1.9 }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: m.foxMark
                        strokeWidth: 0.55
                        capStyle: ShapePath.RoundCap
                        PathSvg { path: "M 22.8 45.4 L 22.4 46.6 M 24.6 45.8 L 24.4 47 M 26.4 45.4 L 26.4 46.6 M 31.6 45.4 L 31.6 46.6 M 33.4 45.8 L 33.6 47 M 35.2 45.4 L 35.6 46.6" }
                    }
                    // Bras croisés : celui de gauche passe derrière, celui de droite devant
                    ShapePath {
                        fillColor: m.foxFur
                        strokeColor: m.foxLine
                        strokeWidth: 0.85
                        joinStyle: ShapePath.RoundJoin
                        PathSvg { path: "M 21.6 29.2 Q 21.8 27 24 27.8 L 36 33 Q 37.4 34.4 35.8 35.8 L 34 35.6 L 22.4 31.4 Q 21.2 30.6 21.6 29.2 Z" }
                    }
                    ShapePath {
                        fillColor: m.foxFur
                        strokeColor: m.foxLine
                        strokeWidth: 0.85
                        joinStyle: ShapePath.RoundJoin
                        PathSvg { path: "M 36.4 29.2 Q 36.2 27 34 27.8 L 22 33 Q 20.6 34.4 22.2 35.8 L 24 35.6 L 35.6 31.4 Q 36.8 30.6 36.4 29.2 Z" }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: m.foxMark
                        strokeWidth: 0.5
                        capStyle: ShapePath.RoundCap
                        PathSvg { path: "M 21.4 34.2 L 20.6 34.8 M 21.6 35.4 L 20.8 36.2 M 36.6 34.2 L 37.4 34.8 M 36.4 35.4 L 37.2 36.2" }
                    }
                }

                // Tête : se baisse un peu en s'endormant
                Item {
                    width: 58
                    height: 48
                    y: 1.6 * m.earK

                    // Longues oreilles (pivotent vers l'extérieur en se couchant), intérieur noir
                    Item {
                        x: 22.6; y: 10.6
                        rotation: -34 * m.earK - 7 * m.earTwitch
                        Shape {
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                fillColor: m.foxFur; strokeColor: m.foxLine; strokeWidth: 0.9; joinStyle: ShapePath.RoundJoin
                                PathSvg { path: "M -2.4 2 L -4.2 -9.4 Q -4 -10.4 -3 -9.8 L 3.8 -2 Z" }
                            }
                            ShapePath {
                                fillColor: m.foxMark; strokeColor: "transparent"; strokeWidth: 0
                                PathSvg { path: "M -2 0 L -3.2 -7.2 L 2 -1.8 Z" }
                            }
                        }
                    }
                    Item {
                        x: 35.4; y: 10.6
                        rotation: 34 * m.earK + 7 * m.earTwitch
                        Shape {
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                fillColor: m.foxFur; strokeColor: m.foxLine; strokeWidth: 0.9; joinStyle: ShapePath.RoundJoin
                                PathSvg { path: "M 2.4 2 L 4.2 -9.4 Q 4 -10.4 3 -9.8 L -3.8 -2 Z" }
                            }
                            ShapePath {
                                fillColor: m.foxMark; strokeColor: "transparent"; strokeWidth: 0
                                PathSvg { path: "M 2 0 L 3.2 -7.2 L -2 -1.8 Z" }
                            }
                        }
                    }

                    Shape {
                        anchors.fill: parent
                        preferredRendererType: Shape.CurveRenderer
                        // Grosse tête, touffes de joues pointues
                        ShapePath {
                            fillColor: m.foxFur
                            strokeColor: m.foxLine
                            strokeWidth: 0.9
                            joinStyle: ShapePath.RoundJoin
                            PathSvg { path: "M 16.2 20.6 L 19.2 18.6 C 18.6 14 21.5 8 29 8 C 36.5 8 39.4 14 38.8 18.6 L 41.8 20.6 L 37.6 21.6 C 35.6 24.8 32.4 26.8 29 26.8 C 25.6 26.8 22.4 24.8 20.4 21.6 Z" }
                        }
                        // Traînées noires : du coin intérieur de l'œil jusque sous l'oreille
                        ShapePath {
                            fillColor: m.foxMark
                            strokeColor: "transparent"
                            strokeWidth: 0
                            PathSvg { path: "M 27.6 16.6 Q 24 14.2 19.8 10.8 Q 20.6 14.8 22.4 17.2 Q 25.2 18.4 27.6 16.6 Z M 30.4 16.6 Q 34 14.2 38.2 10.8 Q 37.4 14.8 35.6 17.2 Q 32.8 18.4 30.4 16.6 Z" }
                        }
                        // Yeux rouges mi-clos (paupière plate en haut), pupille fendue
                        ShapePath {
                            fillColor: m.lid >= 0.2 ? m.foxIris : "transparent"
                            strokeColor: "transparent"
                            strokeWidth: 0
                            PathSvg { path: "M 22.9 16 L 27 16.7 Q 25.6 18.5 23.6 17.6 Z M 35.1 16 L 31 16.7 Q 32.4 18.5 34.4 17.6 Z" }
                        }
                        ShapePath {
                            fillColor: m.lid >= 0.2 ? m.foxEye : "transparent"
                            strokeColor: "transparent"
                            strokeWidth: 0
                            PathSvg { path: "M 25.1 16.3 L 25.5 17.1 L 25.1 18 L 24.7 17.1 Z M 32.9 16.3 L 33.3 17.1 L 32.9 18 L 32.5 17.1 Z" }
                        }
                        // Sourcils froncés
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: m.foxMark
                            strokeWidth: 1.1
                            capStyle: ShapePath.RoundCap
                            PathSvg { path: "M 22.4 14.2 L 27.6 15.8 M 35.6 14.2 L 30.4 15.8" }
                        }
                        // Truffe
                        ShapePath {
                            fillColor: m.foxEye
                            strokeColor: "transparent"
                            strokeWidth: 0
                            PathSvg { path: "M 27.5 19.6 Q 29 19 30.5 19.6 Q 29.9 21.1 29 21.3 Q 28.1 21.1 27.5 19.6 Z" }
                        }
                        // Grande bouche renfrognée (coins vers le bas) et rangée de dents pointues
                        ShapePath {
                            fillColor: "#3a0c06"
                            strokeColor: m.foxLine
                            strokeWidth: 0.5
                            joinStyle: ShapePath.RoundJoin
                            PathSvg { path: "M 23.2 23.6 Q 29 21.6 34.8 23.6 Q 32.6 26 29 26.1 Q 25.4 26 23.2 23.6 Z" }
                        }
                        ShapePath {
                            fillColor: "#fffaf0"
                            strokeColor: "transparent"
                            strokeWidth: 0
                            PathSvg { path: "M 24 23.4 L 24.9 24.8 L 25.8 23 L 26.8 24.6 L 27.9 22.8 L 29 24.5 L 30.1 22.8 L 31.2 24.6 L 32.2 23 L 33.1 24.8 L 34 23.4 Q 29 21.9 24 23.4 Z" }
                        }
                        // Yeux fermés (paupières baissées : sommeil, clignement)
                        ShapePath {
                            fillColor: "transparent"
                            strokeColor: m.lid < 0.2 ? m.foxIris : "transparent"
                            strokeWidth: 0.7
                            capStyle: ShapePath.RoundCap
                            PathSvg { path: "M 23 16.6 L 26.8 17.2 M 35 16.6 L 31.2 17.2" }
                        }
                    }
                    Hat { x: 29.4; y: 8.6; rotation: -9; scale: 0.85 }
                }
            }
        }
    }
}
