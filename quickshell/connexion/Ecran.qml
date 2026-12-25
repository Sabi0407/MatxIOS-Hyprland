import QtQuick
import QtQuick.Effects
import Quickshell
import "Singletons"

// Écran de connexion, une surface par écran. Même allure que la face « Minimal » du verrou (code repris de
// lock/LockSurfacePill.qml) : grosse horloge translucide sur le fond net assombri, pilule de l'île en haut (cadenas ; YubiKey
// quand elle est branchée, qui respire quand PAM attend son toucher ; un point par caractère tapé ; tremble en rouge au refus),
// ligne d'état dessous seulement quand il y a quelque chose à dire. En plus du verrou : ta photo et ton nom en bas, la session
// (quand il y en a plusieurs : clic pour changer), Veille / Redémarrer / Éteindre en bas à droite (second clic pour confirmer).
// Entrée : le mot de passe part tout de suite ; Entrée sur un champ vide passe à la YubiKey. Échap : vide la saisie, ou annule
// la vérification en cours ; en essai, sur un champ vide, quitte. Succès : l'horloge s'envole dans la pilule, puis la session démarre.
Rectangle {
    id: root
    required property var session
    required property var donnees
    property string screenName: ""
    property bool principal: true
    // mêmes noms que dans le verrou (le code de LockSurfacePill.qml est repris tel quel autant que possible)
    readonly property var ctx: session
    readonly property var pal: donnees
    readonly property var sty: donnees

    readonly property url wallSource: donnees.fondPour(screenName)
    // échelle d'interface (1 = écran 1080p)
    readonly property real u: Math.max(0.5, Math.min(1.5, Math.min(width / 1920, height / 1080)))
    readonly property string hhmm: Qt.formatDateTime(clock.date, "HH:mm")
    readonly property string ss: Qt.formatDateTime(clock.date, "ss")
    readonly property color cCream: Qt.hsla(pal.text.hslHue, Math.min(pal.text.hslSaturation, 0.30), 0.84, 1)
    readonly property bool typing: ctx.buffer.length > 0
    readonly property bool showTyping: typing && !ctx.unlocking
    // La pilule se pose là où l'île apparaîtra après la connexion (même échelle, même marge, même bord que dans ta session).
    readonly property real isl: Math.max(0.5, height / 1080 * sty.scaleFor(screenName))
    readonly property real islH: 38 * isl
    readonly property real islW: (sty.strip || sty.clockSecondsFor(screenName) ? 160 : 88) * isl
    readonly property real islGap: sty.strip ? 0 : 8 * sty.gapFor(screenName) * isl
    readonly property real topExtra: (sty.strip && !islBottom) ? islH * 0.5 : 0
    readonly property bool islBottom: sty.islandEdge === "bottom"
    readonly property real restScale: sty.autoHide ? 0.5 : 1
    readonly property real islCenterY: sty.restCenterY(height, screenName)
    readonly property real lockCenterY: islBottom ? height - islGap - islH / 2 : islGap + islH / 2
    property bool dropGo: false
    Timer { interval: 120; running: true; onTriggered: root.dropGo = true }
    property real dropK: (dropGo && !ctx.unlocking) ? 1 : 0
    Behavior on dropK {
        NumberAnimation {
            duration: Mouvement.ms(root.ctx.unlocking ? 400 : 560)
            easing.type: root.ctx.unlocking ? Easing.InOutCubic : Easing.OutBack
            easing.overshoot: 0.8
        }
    }
    readonly property bool glass: sty.glass

    // ── Horloge adaptée au fond (luminosité et « charge » de la zone centrale, échantillon 32×18) : crème sur fond sombre,
    //    voile et encre sombre sur fond clair ou chargé ──
    property real lum: 0.3
    property real busy: 0.05
    readonly property real lumK: Math.max(0, Math.min(1, (lum - 0.62) / 0.15))
    readonly property real leg: Math.max(Math.max(0, Math.min(1, (lum - 0.25) / 0.30)), 0.85 * Math.max(0, Math.min(1, (busy - 0.08) / 0.12))) * (1 - lumK)
    readonly property color ink: Qt.rgba(0.07, 0.09, 0.13, 1)
    readonly property color tone: Qt.tint(cClock, Qt.rgba(ink.r, ink.g, ink.b, lumK))
    readonly property color cClock: Qt.hsla(pal.accent.hslHue >= 0 ? pal.accent.hslHue : 0, Math.min(0.75, pal.accent.hslSaturation), 0.84, 1)
    Canvas {
        id: lumCv
        width: 32; height: 18
        visible: false
        renderTarget: Canvas.Image
        function load() { if (root.wallSource.toString().length) loadImage(root.wallSource); }
        Component.onCompleted: load()
        Connections { target: root; function onWallSourceChanged() { lumCv.load(); } }
        onImageLoaded: requestPaint()
        onPaint: {
            if (!root.wallSource.toString().length) return;
            var c = getContext("2d");
            c.drawImage(root.wallSource, 0, 0, 32, 18);
            var d = c.getImageData(4, 5, 24, 9).data, s = 0, q = 0, n = d.length / 4;
            for (var i = 0; i < d.length; i += 4) {
                var l = (0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2]) / 255;
                s += l; q += l * l;
            }
            var mean = s / Math.max(1, n);
            root.lum = mean * 0.82;
            root.busy = Math.sqrt(Math.max(0, q / Math.max(1, n) - mean * mean));
        }
    }

    // ── Inactivité : après 12 s sans toucher, l'horloge rapetisse et le reste s'estompe ; la moindre activité les rend ──
    property bool idle: false
    readonly property real idleK: idleAnim
    property real idleAnim: idle ? 1 : 0
    Behavior on idleAnim { NumberAnimation { duration: Mouvement.ms(root.idle ? 1100 : 260); easing.type: Easing.OutCubic } }
    Timer {
        id: idleTimer
        interval: 12000
        running: !root.typing && !root.ctx.unlocking && !root.ctx.busy
        onTriggered: root.idle = true
    }
    function wake() { root.idle = false; idleTimer.restart(); }

    // ── Fond qui respire : zoom très lent (1,5 % au plus) ──
    property real breath: 0
    SequentialAnimation on breath {
        running: !Mouvement.reduce && root.arrive >= 1 && !root.ctx.unlocking
        loops: Animation.Infinite
        NumberAnimation { to: 1; duration: Mouvement.loop(16000); easing.type: Easing.InOutSine }
        NumberAnimation { to: 0; duration: Mouvement.loop(16000); easing.type: Easing.InOutSine }
    }

    readonly property string clockFont: sty.clockFont
    readonly property bool sfFont: clockFont.indexOf("SF ") === 0
    readonly property string textFont: sty.uiFont

    color: pal.bg

    SystemClock { id: clock; precision: root.sty.showSecondsFor(root.screenName) ? SystemClock.Seconds : SystemClock.Minutes }

    // ── Arrivée et sortie ──
    property real shown: 0          // 0 → 1 à l'arrivée, 1 → 0 au succès (fond, textes du bas)
    property real arrive: 0         // 0 → 1 à l'arrivée (horloge, pilule)
    property real fly: 0            // 0 → 1 au succès : l'horloge s'envole vers la pilule
    NumberAnimation on shown { from: 0; to: 1; duration: Mouvement.ms(1000); easing.type: Easing.OutCubic }
    NumberAnimation on arrive { from: 0; to: 1; duration: Mouvement.ms(1000); easing.type: Easing.OutCubic }
    Connections {
        target: root.ctx
        function onUnlockingChanged() {
            if (root.ctx.unlocking) { outAnim.start(); flyAnim.start(); gulp.start(); finalFade.start(); }
        }
        function onFailsChanged() { root.flashRed(); root.wake(); }
        function onBufferChanged() { root.wake(); }
    }
    NumberAnimation { id: outAnim; target: root; property: "shown"; to: 0; duration: Mouvement.ms(560); easing.type: Easing.InOutCubic }
    SequentialAnimation {
        id: flyAnim
        PauseAnimation { duration: Mouvement.ms(60) }
        NumberAnimation { target: root; property: "fly"; to: 1; duration: Mouvement.ms(440); easing.type: Easing.InOutQuart }
    }
    SequentialAnimation {
        id: finalFade
        PauseAnimation { duration: Mouvement.ms(600) }
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Mouvement.ms(160); easing.type: Easing.InQuad }
    }

    // ── Fond : le fond d'écran de ta session (copié), net, assombri et désaturé comme au verrouillage ──
    Item {
        id: bgRaw
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.smooth: true
        Image {
            id: wall
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            cache: false
            smooth: true
            mipmap: true
            source: root.wallSource
        }
    }
    MultiEffect {
        anchors.fill: parent
        source: bgRaw
        visible: wall.status === Image.Ready
        autoPaddingEnabled: false
        brightness: (-0.10 - 0.12 * root.leg) * root.shown
        saturation: -0.32 * root.shown
        contrast: 0.06 * root.shown
        opacity: root.shown
        scale: 1 + 0.015 * root.breath * (1 - Math.min(1, root.fly * 2))
    }
    Rectangle {
        anchors.fill: parent
        opacity: root.shown
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#52080604" }
            GradientStop { position: 0.45; color: "#24080604" }
            GradientStop { position: 1.0; color: "#66080604" }
        }
    }
    // Voile de lisibilité derrière l'horloge, d'autant plus marqué que le fond est clair ou chargé.
    Rectangle {
        width: parent.width
        height: Math.round(clockText.implicitHeight * 1.9)
        y: Math.round(root.height / 2 - 8 * root.u - height / 2)
        opacity: root.shown * root.leg * (1 - root.fly)
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#00060610" }
            GradientStop { position: 0.5; color: "#8C060610" }
            GradientStop { position: 1.0; color: "#00060610" }
        }
    }

    // ── Clavier : un TextInput caché reçoit la saisie (écran principal) ; le contenu est partagé entre les écrans ──
    TextInput {
        id: input
        width: 1; height: 1; opacity: 0
        echoMode: TextInput.Password
        focus: root.principal
        text: root.ctx.buffer
        enabled: root.principal && !root.ctx.busy && !root.ctx.unlocking
        onTextEdited: { root.ctx.buffer = text; root.ctx.failed = false; root.ctx.poke(); }
        Keys.onReturnPressed: root.ctx.submit()
        Keys.onEnterPressed: root.ctx.submit()
        Keys.onPressed: event => {
            root.wake();
            if (event.key === Qt.Key_CapsLock) capsTimer.restart();
            if (event.key === Qt.Key_Backspace && (event.modifiers & Qt.ControlModifier)) { root.ctx.buffer = ""; event.accepted = true; }
        }
        Component.onCompleted: if (root.principal) forceActiveFocus()
    }
    // Échap marche aussi pendant une vérification (le champ est alors désactivé) : raccourci de la fenêtre, pas du champ
    Shortcut { sequence: "Escape"; enabled: root.principal; onActivated: root.echap() }
    function echap() {
        root.wake();
        if (root.ctx.busy) { root.ctx.annuler(); return; }
        if (root.ctx.buffer.length) { root.ctx.buffer = ""; return; }
        if (root.ctx.essai) Qt.quit();
    }
    Timer { id: capsTimer; interval: 80; onTriggered: root.ctx.checkCaps() }
    Connections {
        target: root.ctx
        function onBusyChanged() { if (!root.ctx.busy && root.principal) input.forceActiveFocus(); }
    }
    MouseArea { anchors.fill: parent; z: -1; hoverEnabled: true; onPositionChanged: root.wake(); onPressed: if (root.principal) input.forceActiveFocus() }

    // ═════════ Horloge translucide (comme le verrou) ═════════
    Text {
        id: clockText
        visible: false
        textFormat: root.sty.showSecondsFor(root.screenName) ? Text.RichText : Text.PlainText
        text: root.sty.showSecondsFor(root.screenName) ? root.hhmm + "<span style=\"font-size:" + Math.round(110 * root.u) + "px\">:" + root.ss + "</span>" : root.hhmm
        font.family: root.clockFont
        font.weight: root.sfFont ? Font.Black : Font.ExtraBold
        font.pixelSize: Math.round(300 * root.u)
        font.letterSpacing: -Math.round(300 * root.u * 0.025)
        font.hintingPreference: Font.PreferNoHinting
    }
    component ClockGlyphs: Text {
        textFormat: clockText.textFormat
        text: clockText.text
        font: clockText.font
        renderType: Text.CurveRendering
        antialiasing: true
        smooth: true
    }
    Item {
        id: clockGroup
        readonly property real k: Math.max(0, Math.min(1, (root.arrive - 0.15) / 0.7))
        property real minuteBump: 1
        anchors.fill: parent
        opacity: k * (1 - Math.max(0, (root.fly - 0.55) / 0.45)) * (1 - 0.22 * root.idleK)
        scale: (0.92 + 0.08 * k) * minuteBump * (1 - 0.9 * root.fly) * (1 - 0.16 * root.idleK) * 0.9999
        transformOrigin: Item.Center
        transform: Translate { y: -(1 - clockGroup.k) * 90 * root.u + Math.min(1, root.fly) * (root.islCenterY - root.height / 2) }

        Item {
            id: shadowSrc
            visible: false
            layer.enabled: true
            width: clockText.implicitWidth; height: clockText.implicitHeight
            ClockGlyphs { color: "black" }
        }
        MultiEffect {
            source: shadowSrc
            width: shadowSrc.width; height: shadowSrc.height
            x: Math.round((clockGroup.width - width) / 2)
            y: Math.round((clockGroup.height - height) / 2 - 8 * root.u + 7 * root.u)
            blurEnabled: true
            blur: 0.6
            blurMax: 40
            opacity: (0.22 + 0.28 * root.leg) * clockGroup.k * (1 - root.fly)
        }
        Item {
            id: face
            layer.enabled: true
            layer.smooth: true
            width: clockText.implicitWidth; height: clockText.implicitHeight
            x: Math.round((clockGroup.width - width) / 2)
            y: Math.round((clockGroup.height - height) / 2 - 8 * root.u)
            Repeater {
                model: root.sty.showSecondsFor(root.screenName) ? 40 : 0
                Item {
                    id: slice
                    required property int index
                    y: Math.round(index * face.height / 40)
                    width: face.width
                    height: Math.round((index + 1) * face.height / 40) - y
                    clip: true
                    ClockGlyphs {
                        y: -slice.y
                        color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, (0.52 + 0.33 * root.leg) - (0.28 + 0.05 * root.leg) * slice.index / 39)
                    }
                }
            }
            Repeater {
                model: root.sty.showSecondsFor(root.screenName) ? 0 : root.hhmm.length
                Item {
                    id: dg
                    required property int index
                    TextMetrics { id: tmA; font: clockText.font; text: root.hhmm.substring(0, dg.index) }
                    TextMetrics { id: tmB; font: clockText.font; text: root.hhmm.substring(0, dg.index + 1) }
                    readonly property real x0: Math.round(tmA.advanceWidth)
                    readonly property real x1: Math.round(tmB.advanceWidth)
                    readonly property real dk: Math.max(0, Math.min(1, (root.arrive - 0.10 - index * 0.11) / 0.45))
                    x: x0
                    width: Math.max(1, x1 - x0)
                    height: face.height
                    clip: true
                    opacity: dk
                    transform: Translate { y: (1 - dg.dk) * 56 * root.u }
                    Repeater {
                        model: 40
                        Item {
                            id: dslice
                            required property int index
                            y: Math.round(index * face.height / 40)
                            width: dg.width
                            height: Math.round((index + 1) * face.height / 40) - y
                            clip: true
                            ClockGlyphs {
                                x: -dg.x0
                                y: -dslice.y
                                color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, (0.52 + 0.33 * root.leg) - (0.28 + 0.05 * root.leg) * dslice.index / 39)
                            }
                        }
                    }
                }
            }
        }
        Connections { target: root; function onHhmmChanged() { bump.restart(); } }
        SequentialAnimation {
            id: bump
            NumberAnimation { target: clockGroup; property: "minuteBump"; to: 0.975; duration: Mouvement.ms(140); easing.type: Easing.OutQuad }
            NumberAnimation { target: clockGroup; property: "minuteBump"; to: 1; duration: Mouvement.ms(520); easing.type: Easing.OutBack }
        }
    }

    // ═════════ La pilule de l'île (haut, centre) ═════════
    property bool red: false
    function flashRed() { red = true; redTimer.restart(); shake.restart(); }
    Timer { id: redTimer; interval: 900; onTriggered: root.red = false }
    // YubiKey : discrète quand elle est branchée (Entrée sur un champ vide l'utilise), plus vive quand PAM attend son toucher
    readonly property bool keyWaiting: ctx.keyState === "touch"
    readonly property bool keyVisible: ctx.keyPresent || keyWaiting
    property real keyPulse: 1
    SequentialAnimation on keyPulse {
        running: root.keyWaiting
        loops: Animation.Infinite
        NumberAnimation { to: 0.35; duration: Mouvement.loop(700); easing.type: Easing.InOutSine }
        NumberAnimation { to: 1; duration: Mouvement.loop(700); easing.type: Easing.InOutSine }
        onRunningChanged: if (!running) root.keyPulse = 1
    }

    GlassCard {
        id: pill
        property real shakeX: 0
        property real busyScale: 1
        property real gulpScale: 1
        property real tick: 1
        readonly property int count: Math.min(root.ctx.buffer.length, 18)
        readonly property real dot: 8 * root.isl
        readonly property real gap: 14 * root.isl
        width: root.showTyping ? Math.max(224 * root.isl, count * gap + 96 * root.isl) : root.islW
        height: (root.showTyping ? root.islH * 1.18 : root.islH) + root.topExtra
        radius: root.showTyping ? (height - root.topExtra) / 2 : Math.min(18 * root.isl, (height - root.topExtra) / 2)
        Behavior on width { NumberAnimation { duration: Mouvement.ms(root.showTyping ? 300 : 260); easing.type: root.showTyping ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.3 } }
        Behavior on height { NumberAnimation { duration: Mouvement.ms(root.showTyping ? 300 : 260); easing.type: root.showTyping ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.3 } }
        glass: root.glass
        backdrop: bgRaw
        flatColor: "#000000"
        glassTint: Qt.rgba(0, 0, 0, 0.42)
        shadowStrength: root.showTyping ? 0.22 : 0.12
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.islCenterY + (root.lockCenterY - root.islCenterY) * root.dropK - root.islH / 2 - root.topExtra - (root.islBottom ? height - root.islH : 0)
        opacity: Math.min(1, root.arrive * 5) * (1 - 0.3 * root.idleK)
        transform: [
            Scale {
                origin.x: pill.width / 2
                origin.y: root.topExtra + (pill.height - root.topExtra) / 2
                xScale: pill.busyScale * pill.gulpScale * pill.tick * (root.restScale + (1 - root.restScale) * root.dropK) * (1 - 0.28 * root.idleK)
                yScale: xScale
            },
            Translate { x: pill.shakeX }
        ]

        Connections {
            target: root.ctx
            function onBufferChanged() { if (root.ctx.buffer.length > 0) tickAnim.restart(); }
        }
        SequentialAnimation {
            id: tickAnim
            NumberAnimation { target: pill; property: "tick"; to: 1.07; duration: Mouvement.ms(70); easing.type: Easing.OutQuad }
            NumberAnimation { target: pill; property: "tick"; to: 1.0; duration: Mouvement.ms(220); easing.type: Easing.OutBack; easing.overshoot: 2 }
        }
        SequentialAnimation {
            running: root.ctx.busy && !root.keyWaiting
            loops: Animation.Infinite
            NumberAnimation { target: pill; property: "busyScale"; to: 1.06; duration: Mouvement.loop(420); easing.type: Easing.InOutSine }
            NumberAnimation { target: pill; property: "busyScale"; to: 1.0; duration: Mouvement.loop(420); easing.type: Easing.InOutSine }
            onRunningChanged: if (!running) pill.busyScale = 1
        }
        SequentialAnimation {
            id: shake
            NumberAnimation { target: pill; property: "shakeX"; to: -10 * root.isl; duration: 55 }
            NumberAnimation { target: pill; property: "shakeX"; to: 9 * root.isl; duration: 70 }
            NumberAnimation { target: pill; property: "shakeX"; to: -6 * root.isl; duration: 70 }
            NumberAnimation { target: pill; property: "shakeX"; to: 3 * root.isl; duration: 60 }
            NumberAnimation { target: pill; property: "shakeX"; to: 0; duration: 60 }
        }
        SequentialAnimation {
            id: gulp
            PauseAnimation { duration: Mouvement.ms(440) }
            NumberAnimation { target: pill; property: "gulpScale"; to: 1.14; duration: Mouvement.ms(120); easing.type: Easing.OutQuad }
            NumberAnimation { target: pill; property: "gulpScale"; to: 1.0; duration: Mouvement.ms(220); easing.type: Easing.OutBack; easing.overshoot: 1.6 }
        }

        Item {
            id: body
            x: 0; y: root.topExtra
            width: pill.width; height: pill.height - root.topExtra
            // Repos : cadenas (rouge au refus) et, à côté, la YubiKey quand elle est branchée.
            Row {
                anchors.centerIn: parent
                spacing: 11 * root.isl
                opacity: root.showTyping ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: Mouvement.ms(160) } }
                MatIcon {
                    name: "lock"
                    width: 15 * root.isl; height: width
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.red ? root.pal.danger : root.cCream
                    opacity: root.ctx.busy ? 1 : 0.72
                    Behavior on color { ColorAnimation { duration: Mouvement.ms(200) } }
                }
                MatIcon {
                    name: "usb"
                    visible: opacity > 0.01
                    width: root.keyVisible ? 13 * root.isl : 0
                    height: 13 * root.isl
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.cCream
                    opacity: root.keyVisible ? (root.keyWaiting ? root.keyPulse : 0.5) : 0
                    Behavior on width { NumberAnimation { duration: Mouvement.ms(260); easing.type: Easing.OutCubic } }
                }
            }
            // Saisie : cadenas · un point par caractère · YubiKey (discrète)
            Item {
                anchors.fill: parent
                opacity: root.showTyping ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Mouvement.ms(180) } }
                MatIcon {
                    name: "lock"
                    width: 16 * root.isl; height: width
                    anchors.verticalCenter: parent.verticalCenter
                    x: 20 * root.isl
                    color: root.red ? root.pal.danger : Qt.rgba(root.cCream.r, root.cCream.g, root.cCream.b, 0.75)
                }
                Row {
                    anchors.centerIn: parent
                    spacing: pill.gap - pill.dot
                    Repeater {
                        model: pill.count
                        Rectangle {
                            width: pill.dot; height: width; radius: width / 2
                            color: root.red ? root.pal.danger : root.cCream
                            Component.onCompleted: pop.start()
                            NumberAnimation on scale { id: pop; from: 0; to: 1; duration: Mouvement.ms(260); easing.type: Easing.OutBack; easing.overshoot: 2.2; running: false }
                        }
                    }
                }
                MatIcon {
                    name: "usb"
                    width: 15 * root.isl; height: width
                    anchors.verticalCenter: parent.verticalCenter
                    x: parent.width - width - 20 * root.isl
                    color: root.cCream
                    opacity: root.keyVisible ? 0.55 : 0
                    Behavior on opacity { NumberAnimation { duration: Mouvement.ms(300) } }
                }
            }
        }
    }

    // Ligne d'état sous la pilule : seulement quand il y a quelque chose à dire
    Text {
        id: note
        readonly property bool bad: root.ctx.erreur !== "" || root.ctx.failed
        readonly property string msg: root.ctx.unlocking ? "" : (root.ctx.erreur !== "" ? root.ctx.erreur
            : (root.ctx.failed ? (root.ctx.raisonEchec === "cle" ? "Connexion refusée" : "Mot de passe incorrect")
            : (root.ctx.info !== "" ? root.ctx.info
            : (root.ctx.caps ? "Verr. Maj activé" : ""))))
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.islBottom ? pill.y - height - 14 * root.u : pill.y + pill.height + 14 * root.u
        text: msg
        font.family: root.clockFont
        font.weight: Font.DemiBold
        font.pixelSize: Math.round(17 * root.u)
        color: bad ? root.pal.danger : Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.78 + 0.2 * root.leg)
        opacity: msg.length > 0 ? root.shown : 0
        Behavior on opacity { NumberAnimation { duration: Mouvement.ms(220) } }
    }

    // ═════════ En bas : qui se connecte (photo, nom, session) ═════════
    Column {
        id: who
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(72 * root.u)
        spacing: Math.round(10 * root.u)
        opacity: root.shown * (1 - 0.4 * root.idleK)
        transform: Translate { y: (1 - root.arrive) * 24 * root.u }

        Item {
            id: avatarBox
            width: Math.round(60 * root.u); height: width
            anchors.horizontalCenter: parent.horizontalCenter
            Image {
                id: avatarImg
                anchors.fill: parent
                source: root.donnees.avatar
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: Math.round(avatarBox.width * 2)
                sourceSize.height: Math.round(avatarBox.height * 2)
                smooth: true
                mipmap: true
                visible: false
            }
            Item {
                id: avatarMask
                anchors.fill: parent
                visible: false
                layer.enabled: true
                Rectangle { anchors.fill: parent; radius: width / 2 }
            }
            MultiEffect {
                anchors.fill: parent
                source: avatarImg
                visible: avatarImg.status === Image.Ready
                autoPaddingEnabled: false
                maskEnabled: true
                maskSource: avatarMask
                maskThresholdMin: 0.3
                maskSpreadAtMin: 0.6
            }
            // sans photo : l'initiale
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                visible: avatarImg.status !== Image.Ready
                color: Qt.rgba(root.cCream.r, root.cCream.g, root.cCream.b, 0.14)
                Text {
                    anchors.centerIn: parent
                    text: root.donnees.nom.length ? root.donnees.nom.charAt(0).toUpperCase() : "?"
                    font.family: root.textFont
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.round(avatarBox.width * 0.42)
                    color: root.cCream
                }
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: "transparent"
                border.width: Math.max(1, Math.round(1.5 * root.u))
                border.color: Qt.rgba(root.cCream.r, root.cCream.g, root.cCream.b, 0.32)
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.donnees.nom
            font.family: root.textFont
            font.weight: Font.DemiBold
            font.pixelSize: Math.round(19 * root.u)
            color: Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.92)
        }
        // la session, seulement s'il y a un choix (clic : la suivante)
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.ctx.sessions.length > 1
            width: sessRow.implicitWidth; height: sessRow.implicitHeight
            Row {
                id: sessRow
                spacing: Math.round(4 * root.u)
                Text {
                    text: root.ctx.session.nom
                    font.family: root.textFont
                    font.pixelSize: Math.round(14 * root.u)
                    color: Qt.rgba(root.cCream.r, root.cCream.g, root.cCream.b, sessArea.containsMouse ? 0.95 : 0.6)
                }
                MatIcon {
                    name: "chevron"
                    width: Math.round(14 * root.u); height: width
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.rgba(root.cCream.r, root.cCream.g, root.cCream.b, sessArea.containsMouse ? 0.95 : 0.6)
                }
            }
            MouseArea {
                id: sessArea
                anchors.fill: parent
                anchors.margins: -Math.round(6 * root.u)
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { root.ctx.sessionSuivante(); if (root.principal) input.forceActiveFocus(); }
            }
        }
    }

    // ═════════ En bas à droite : Veille, Redémarrer, Éteindre (second clic pour confirmer) ═════════
    Row {
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Math.round(32 * root.u)
        spacing: Math.round(12 * root.u)
        opacity: root.shown * (1 - 0.4 * root.idleK)
        visible: root.principal
        Repeater {
            model: [
                { icone: "moon", action: "veille", nom: "Veille" },
                { icone: "restart", action: "redemarrer", nom: "Redémarrer" },
                { icone: "power", action: "eteindre", nom: "Éteindre" }
            ]
            Item {
                id: btn
                required property var modelData
                readonly property bool armed: root.ctx.confirmation === modelData.action
                width: Math.round(44 * root.u); height: width
                GlassCard {
                    anchors.fill: parent
                    radius: width / 2
                    glass: root.glass
                    backdrop: bgRaw
                    flatColor: btn.armed ? Qt.rgba(root.pal.danger.r, root.pal.danger.g, root.pal.danger.b, 0.85) : Qt.rgba(0, 0, 0, btnArea.containsMouse ? 0.62 : 0.42)
                    glassTint: btn.armed ? Qt.rgba(root.pal.danger.r, root.pal.danger.g, root.pal.danger.b, 0.45) : Qt.rgba(0, 0, 0, btnArea.containsMouse ? 0.38 : 0.22)
                    shadowStrength: 0.12
                }
                MatIcon {
                    anchors.centerIn: parent
                    width: Math.round(20 * root.u); height: width
                    name: btn.modelData.icone
                    color: root.cCream
                    opacity: btnArea.containsMouse || btn.armed ? 1 : 0.78
                }
                MouseArea {
                    id: btnArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.wake(); root.ctx.agir(btn.modelData.action); if (root.principal) input.forceActiveFocus(); }
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.bottom: parent.top
                    anchors.bottomMargin: Math.round(8 * root.u)
                    text: btn.modelData.nom
                    font.family: root.textFont
                    font.pixelSize: Math.round(13 * root.u)
                    color: root.cCream
                    opacity: btnArea.containsMouse ? 0.9 : 0
                    Behavior on opacity { NumberAnimation { duration: Mouvement.ms(140) } }
                }
            }
        }
    }

    // ═════════ Bandeau d'essai (outils/essai.sh, ou vrai greetd sur tty3) ═════════
    Rectangle {
        visible: root.ctx.boutonsSimules && root.principal
        x: Math.round(24 * root.u); y: root.height - height - Math.round(32 * root.u)
        width: essaiText.implicitWidth + Math.round(28 * root.u)
        height: essaiText.implicitHeight + Math.round(16 * root.u)
        radius: height / 2
        color: Qt.rgba(0, 0, 0, 0.55)
        opacity: root.shown
        Text {
            id: essaiText
            anchors.centerIn: parent
            text: root.ctx.essai ? "Essai · mot de passe « test » · Entrée sur champ vide : YubiKey simulée · Échap : quitter"
                : "Essai greetd · vrai mot de passe ou YubiKey · l'écran revient après la connexion · boutons simulés"
            font.family: root.textFont
            font.pixelSize: Math.round(13 * root.u)
            color: root.cCream
        }
    }
}
