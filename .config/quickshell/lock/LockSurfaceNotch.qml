import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import "Singletons"

// Écran de verrouillage « encoche » (v3), le plus minimal : un fond d'écran net et RIEN d'autre que l'île.
//   - repos        : l'encoche (la pilule de l'île, à sa vraie place, avec sa vraie forme) porte l'heure ; à côté, en discret, la
//                    YubiKey quand elle attend un toucher ;
//   - saisie       : l'encoche se déploie et affiche un point par caractère (cadenas à gauche, YubiKey ou « MAJ » à droite), avec un petit
//                    « tac » à chaque caractère ; elle se referme sur l'heure quand la saisie est vidée ;
//   - vérification : l'encoche respire ;
//   - refus        : l'encoche tremble et dit « Mot de passe incorrect » en rouge, jusqu'à la saisie suivante ;
//   - effacement   : Échap ou Ctrl+Retour arrière vident la saisie ;
//   - déverrouillage : l'encoche retourne à sa place de repos, le fond redevient le bureau, puis l'écran s'efface.
// S'adapte à la face de l'île (Réglages › Apparence › Dynamic Island) : Dynamic V2 et Épuré = pilule flottante ; Barre fine = encoche
// collée au bord, haut plat ; repli automatique, bord haut ou bas, échelle et marge : mêmes formules que l'île, donc elle se pose
// exactement où est l'île. Même interface que LockSurface et LockSurfacePill (ctx, pal, st, sty, screenName, preview, wallSource).
Rectangle {
    id: root
    required property var ctx
    required property var pal
    required property var st
    required property var sty
    property string screenName: ""
    /** Aperçu dans Réglages (jamais en vraie session) : pas de focus clavier, fond choisi par l'appelant. */
    property bool preview: false
    property url wallSource: root.pickWall(root.screenName)
    readonly property string stateDir: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    FileView { id: wallMap; path: root.stateDir + "/dynamique-island-wallpaper-map"; blockLoading: true; printErrors: false }
    function pickWall(name) {
        var pic = "";
        var lines = (wallMap.text() || "").split("\n");
        for (var i = 0; i < lines.length; i++) {
            var f = lines[i].split("\t");
            if (f.length >= 2 && f[0] === name) { pic = f[1]; break; }
            if (f.length >= 2 && pic === "") pic = f[1];
        }
        if (/\.(mp4|webm|mkv|mov)$/i.test(pic)) pic = root.stateDir + "/dynamique-island-wallpaper-still.png";
        return pic.length ? "file://" + pic : "file://" + Quickshell.env("HOME") + "/.cache/hyprlock/current-wallpaper";
    }

    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property bool glass: sty.glass

    // ── Géométrie de l'île (mêmes formules que la disposition « pilule ») ──
    readonly property real isl: Math.max(0.5, height / 1080 * sty.scaleFor(screenName))
    readonly property real islH: 38 * isl
    readonly property bool secs: sty.showSecondsFor(screenName) || sty.clockSecondsFor(screenName)
    readonly property real islW: (sty.strip || secs ? 160 : 88) * isl
    readonly property real islGap: sty.strip ? 0 : 8 * sty.gapFor(screenName) * isl
    readonly property bool islBottom: sty.islandEdge === "bottom"
    readonly property real topExtra: (sty.strip && !islBottom) ? islH * 0.5 : 0
    readonly property real restScale: sty.autoHide ? 0.5 : 1
    readonly property real islCenterY: sty.restCenterY(height, screenName)
    readonly property real lockCenterY: islBottom ? height - islGap - islH / 2 : islGap + islH / 2
    property bool dropGo: false
    Timer { interval: 120; running: true; onTriggered: root.dropGo = true }
    property real dropK: (dropGo && !ctx.unlocking) ? 1 : 0
    Behavior on dropK {
        NumberAnimation {
            duration: LockMotion.ms(root.ctx.unlocking ? 400 : 560)
            easing.type: root.ctx.unlocking ? Easing.InOutCubic : Easing.OutBack
            easing.overshoot: 0.8
        }
    }

    // ── Couleurs : l'heure et les points prennent l'accent de la palette (pywal / matugen), éclairci pour rester lisible sur le noir ──
    readonly property color cTone: Qt.hsla(pal.accent.hslHue >= 0 ? pal.accent.hslHue : 0, Math.min(0.75, pal.accent.hslSaturation), 0.86, 1)
    readonly property color cDim: Qt.rgba(cTone.r, cTone.g, cTone.b, 0.6)

    // ── État affiché ──
    readonly property bool typing: ctx.buffer.length > 0
    readonly property bool showTyping: typing && !ctx.unlocking
    readonly property bool failing: ctx.failed && !showTyping && !ctx.unlocking
    readonly property bool expanded: showTyping || failing
    readonly property string hhmm: Qt.formatDateTime(clock.date, secs ? "HH:mm:ss" : "HH:mm")
    // Date courte (« ven. 20 »), à côté de l'heure
    readonly property string dateStr: clock.date.toLocaleDateString(Qt.locale("fr_FR"), "ddd d")
    // Batterie : seulement en charge ou sous le seuil (20 %, QS_LOCK_BATMAX pour les essais), sinon rien
    readonly property int batMax: parseInt(Quickshell.env("QS_LOCK_BATMAX")) > 0 ? parseInt(Quickshell.env("QS_LOCK_BATMAX")) : 20
    readonly property bool showBat: sty.notchBattery && st.hasBattery && (st.charging || st.batPct <= batMax)
    readonly property color batColor: st.charging ? cTone : (st.batPct <= 10 ? pal.danger : (st.batPct <= batMax ? pal.warn : cTone))
    // Après trois refus, le message donne le nombre d'essais
    readonly property string failMsg: (sty.notchTries && ctx.fails >= 3) ? "Incorrect, " + ctx.fails + " essais" : "Mot de passe incorrect"
    // Aperçu du dernier caractère saisi, une demi-seconde (option)
    property string peekChar: ""
    property int lastLen: 0
    Timer { id: peekTimer; interval: 500; onTriggered: root.peekChar = "" }
    Connections {
        target: root.ctx
        function onBufferChanged() {
            var n = root.ctx.buffer.length;
            if (root.sty.notchPeek && n > root.lastLen && n <= 18) {
                root.peekChar = root.ctx.buffer.charAt(n - 1);
                peekTimer.restart();
            } else {
                root.peekChar = "";
            }
            root.lastLen = n;
        }
    }
    // Reflet à l'arrivée : verre liquide seulement
    readonly property bool shineOn: glass && sty.notchShine
    property real sweep: 0
    NumberAnimation on sweep { from: 0; to: 1; duration: LockMotion.ms(1100); easing.type: Easing.InOutSine; running: root.shineOn && root.arrive >= 1 }
    readonly property string clockFont: sty.clockFont
    readonly property bool keyWaiting: ctx.keyState === "touch" || ctx.keyState === "retry"

    color: pal.bg
    SystemClock { id: clock; precision: root.secs ? SystemClock.Seconds : SystemClock.Minutes }
    TextMetrics { id: tmFail; text: root.failMsg; font.family: root.clockFont; font.weight: Font.DemiBold; font.pixelSize: Math.round(15 * root.isl) }

    // ── Sortie (déverrouillage) ──
    property real shown: 0
    property real arrive: 0
    NumberAnimation on shown { from: 0; to: 1; duration: LockMotion.ms(1000); easing.type: Easing.OutCubic }
    NumberAnimation on arrive { from: 0; to: 1; duration: LockMotion.ms(1000); easing.type: Easing.OutCubic }
    Connections {
        target: root.ctx
        function onUnlockingChanged() {
            if (root.ctx.unlocking) { outAnim.start(); finalFade.start(); }
        }
        function onFailsChanged() { root.shakeNow(); }
    }
    NumberAnimation { id: outAnim; target: root; property: "shown"; to: 0; duration: LockMotion.ms(560); easing.type: Easing.InOutCubic }
    SequentialAnimation {
        id: finalFade
        PauseAnimation { duration: LockMotion.ms(560) }
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: LockMotion.ms(160); easing.type: Easing.InQuad }
    }

    // ── Fond : capture du bureau (pour partir sans saut), puis le fond d'écran par-dessus ──
    Item {
        id: bgRaw
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.smooth: true
        Image {
            id: shot
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            cache: false
            smooth: true
            mipmap: true
            source: root.preview ? "" : "file://" + root.runtime + "/qs-lock/shot-" + root.screenName + ".png"
        }
        Image {
            id: wall
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            cache: false
            smooth: true
            mipmap: true
            source: root.wallSource
            opacity: shot.status === Image.Ready ? root.shown : 1
        }
    }
    MultiEffect {
        anchors.fill: parent
        source: bgRaw
        visible: shot.status === Image.Ready || wall.status === Image.Ready
        autoPaddingEnabled: false
        brightness: -0.12 * root.shown
        saturation: -0.30 * root.shown
        contrast: 0.06 * root.shown
    }
    Rectangle {
        anchors.fill: parent
        opacity: root.shown
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#52080604" }
            GradientStop { position: 0.45; color: "#1c080604" }
            GradientStop { position: 1.0; color: "#4a080604" }
        }
    }

    // ── Clavier : un TextInput caché reçoit la saisie ; le contenu est partagé entre les écrans ──
    TextInput {
        id: input
        width: 1; height: 1; opacity: 0
        echoMode: TextInput.Password
        focus: !root.preview
        text: root.ctx.buffer
        enabled: !root.ctx.busy && !root.ctx.unlocking
        onTextEdited: { root.ctx.buffer = text; root.ctx.failed = false; }
        Keys.onReturnPressed: root.ctx.submit()
        Keys.onEnterPressed: root.ctx.submit()
        Keys.onEscapePressed: root.ctx.buffer = ""
        Keys.onPressed: event => {
            root.ctx.poke();
            if (event.key === Qt.Key_CapsLock) capsTimer.restart();
            if (event.key === Qt.Key_Backspace && (event.modifiers & Qt.ControlModifier)) { root.ctx.buffer = ""; event.accepted = true; }
        }
        Component.onCompleted: if (!root.preview) forceActiveFocus()
    }
    Timer { id: capsTimer; interval: 80; onTriggered: root.ctx.checkCaps() }
    Connections {
        target: root.ctx
        function onBusyChanged() { if (!root.ctx.busy) input.forceActiveFocus(); }
    }
    MouseArea { anchors.fill: parent; z: -1; hoverEnabled: true; onPositionChanged: root.ctx.poke(); onPressed: input.forceActiveFocus() }

    // ═════════ L'encoche (l'île, en haut au centre) ═════════
    function shakeNow() { shake.restart(); }

    GlassCard {
        id: pill
        property real shakeX: 0
        property real busyScale: 1
        property real tick: 1
        readonly property int count: Math.min(root.ctx.buffer.length, 18)
        readonly property real dot: 8 * root.isl
        readonly property real gap: 14 * root.isl
        readonly property real restW: Math.max(root.islW, restRow.implicitWidth + 40 * root.isl)
        width: root.showTyping ? Math.max(224 * root.isl, count * gap + 96 * root.isl)
            : (root.failing ? Math.max(root.islW, tmFail.advanceWidth + 52 * root.isl) : restW)
        height: (root.expanded ? root.islH * 1.18 : root.islH) + root.topExtra
        radius: root.expanded ? (height - root.topExtra) / 2 : Math.min(18 * root.isl, (height - root.topExtra) / 2)
        Behavior on width { NumberAnimation { duration: LockMotion.ms(root.expanded ? 300 : 260); easing.type: root.expanded ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.3 } }
        Behavior on height { NumberAnimation { duration: LockMotion.ms(root.expanded ? 300 : 260); easing.type: root.expanded ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.3 } }
        glass: root.glass
        backdrop: bgRaw
        flatColor: "#000000"
        glassTint: Qt.rgba(0, 0, 0, 0.42)
        shadowStrength: root.expanded ? 0.22 : 0.12
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.islCenterY + (root.lockCenterY - root.islCenterY) * root.dropK - root.islH / 2 - root.topExtra - (root.islBottom ? height - root.islH : 0)
        opacity: Math.min(1, root.arrive * 5)
        transform: [
            Scale {
                origin.x: pill.width / 2
                origin.y: root.topExtra + (pill.height - root.topExtra) / 2
                xScale: pill.busyScale * pill.tick * (root.restScale + (1 - root.restScale) * root.dropK)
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
            NumberAnimation { target: pill; property: "tick"; to: 1.07; duration: LockMotion.ms(70); easing.type: Easing.OutQuad }
            NumberAnimation { target: pill; property: "tick"; to: 1.0; duration: LockMotion.ms(220); easing.type: Easing.OutBack; easing.overshoot: 2 }
        }
        SequentialAnimation {
            running: root.ctx.busy
            loops: Animation.Infinite
            NumberAnimation { target: pill; property: "busyScale"; to: 1.06; duration: LockMotion.loop(420); easing.type: Easing.InOutSine }
            NumberAnimation { target: pill; property: "busyScale"; to: 1.0; duration: LockMotion.loop(420); easing.type: Easing.InOutSine }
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

        // Contenu : seulement la partie visible de l'encoche
        Item {
            id: body
            x: 0; y: root.topExtra
            width: pill.width; height: pill.height - root.topExtra

            // Repos : l'heure, et la YubiKey en discret quand elle attend un toucher
            Row {
                id: restRow
                anchors.centerIn: parent
                spacing: 9 * root.isl
                opacity: root.expanded ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: LockMotion.ms(160) } }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.hhmm
                    color: root.cTone
                    font.family: root.clockFont
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.round(16 * root.isl)
                    font.letterSpacing: 0.4 * root.isl
                    font.features: { "tnum": 1 }
                    renderType: Text.CurveRendering
                }
                Text {
                    visible: root.sty.notchDate
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.dateStr
                    color: root.cDim
                    font.family: root.clockFont
                    font.weight: Font.Medium
                    font.pixelSize: Math.round(13 * root.isl)
                    renderType: Text.CurveRendering
                }
                Row {
                    visible: root.showBat
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 2 * root.isl
                    MatIcon {
                        visible: root.st.charging
                        name: "bolt"
                        width: 12 * root.isl; height: width
                        anchors.verticalCenter: parent.verticalCenter
                        color: root.batColor
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.st.batPct + "%"
                        color: root.batColor
                        font.family: root.clockFont
                        font.weight: Font.DemiBold
                        font.pixelSize: Math.round(12 * root.isl)
                        font.features: { "tnum": 1 }
                    }
                }
                MatIcon {
                    name: "usb"
                    visible: opacity > 0.01
                    width: root.keyWaiting ? 12 * root.isl : 0
                    height: 12 * root.isl
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.cTone
                    opacity: root.keyWaiting ? 0.5 : 0
                    Behavior on opacity { NumberAnimation { duration: LockMotion.ms(300) } }
                    Behavior on width { NumberAnimation { duration: LockMotion.ms(260); easing.type: Easing.OutCubic } }
                }
            }

            // Saisie : cadenas, un point par caractère, YubiKey ou « MAJ »
            Item {
                anchors.fill: parent
                opacity: root.showTyping ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: LockMotion.ms(180) } }
                MatIcon {
                    name: "lock"
                    width: 16 * root.isl; height: width
                    anchors.verticalCenter: parent.verticalCenter
                    x: 20 * root.isl
                    color: root.cDim
                }
                Row {
                    anchors.centerIn: parent
                    spacing: pill.gap - pill.dot
                    Repeater {
                        model: pill.count
                        Item {
                            id: dotSlot
                            required property int index
                            readonly property bool peeking: root.peekChar !== "" && index === pill.count - 1
                            width: pill.dot; height: width
                            Rectangle {
                                anchors.fill: parent; radius: width / 2
                                color: root.cTone
                                opacity: dotSlot.peeking ? 0 : 1
                                Component.onCompleted: pop.start()
                                NumberAnimation on scale { id: pop; from: 0; to: 1; duration: LockMotion.ms(260); easing.type: Easing.OutBack; easing.overshoot: 2.2; running: false }
                            }
                            Text {
                                visible: dotSlot.peeking
                                anchors.centerIn: parent
                                text: root.peekChar
                                color: root.cTone
                                font.family: root.clockFont
                                font.weight: Font.Bold
                                font.pixelSize: Math.round(14 * root.isl)
                            }
                        }
                    }
                }
                MatIcon {
                    visible: !root.ctx.caps
                    name: "usb"
                    width: 15 * root.isl; height: width
                    anchors.verticalCenter: parent.verticalCenter
                    x: parent.width - width - 20 * root.isl
                    color: root.cTone
                    opacity: root.keyWaiting ? 0.55 : 0
                    Behavior on opacity { NumberAnimation { duration: LockMotion.ms(300) } }
                }
                Text {
                    visible: root.ctx.caps
                    anchors.verticalCenter: parent.verticalCenter
                    x: parent.width - width - 18 * root.isl
                    text: "MAJ"
                    color: root.cTone
                    opacity: 0.7
                    font.family: root.clockFont
                    font.weight: Font.DemiBold
                    font.pixelSize: Math.round(11 * root.isl)
                    font.letterSpacing: 0.8 * root.isl
                }
            }

            // Vérification : une fine barre qui glisse sous les points (en plus de la respiration)
            Rectangle {
                id: prog
                visible: root.sty.notchProgress && root.ctx.busy
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 5 * root.isl
                width: parent.width * 0.5
                height: Math.max(2, 2 * root.isl)
                radius: height / 2
                color: Qt.rgba(root.cTone.r, root.cTone.g, root.cTone.b, 0.2)
                clip: true
                Rectangle {
                    width: prog.width * 0.35; height: prog.height; radius: prog.radius
                    color: root.cTone
                    SequentialAnimation on x {
                        running: prog.visible
                        loops: Animation.Infinite
                        NumberAnimation { from: -prog.width * 0.35; to: prog.width; duration: LockMotion.loop(900); easing.type: Easing.InOutQuad }
                    }
                }
            }

            // Refus : le message, en rouge, dans l'encoche
            Text {
                anchors.centerIn: parent
                text: root.failMsg
                color: root.pal.danger
                font.family: root.clockFont
                font.weight: Font.DemiBold
                font.pixelSize: Math.round(15 * root.isl)
                opacity: root.failing ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: LockMotion.ms(160) } }
            }
        }

        // Reflet qui traverse l'encoche une fois, à l'arrivée (verre liquide seulement)
        Rectangle {
            id: shine
            readonly property real sp: -0.15 + root.sweep * 1.3
            visible: root.shineOn && root.sweep > 0 && root.sweep < 1
            anchors.fill: parent
            radius: pill.radius
            opacity: Math.sin(Math.PI * Math.min(1, Math.max(0, root.sweep)))
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#00ffffff" }
                GradientStop { position: Math.max(0, Math.min(1, shine.sp - 0.14)); color: "#00ffffff" }
                GradientStop { position: Math.max(0, Math.min(1, shine.sp)); color: "#4dffffff" }
                GradientStop { position: Math.max(0, Math.min(1, shine.sp + 0.14)); color: "#00ffffff" }
                GradientStop { position: 1.0; color: "#00ffffff" }
            }
        }
    }
}
