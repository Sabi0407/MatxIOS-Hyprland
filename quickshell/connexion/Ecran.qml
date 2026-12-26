import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import "Singletons"

// Écran de connexion, une surface par écran : une CARTE Material au centre (heure fine dont les chiffres roulent, date en petites
// capitales, champ du mot de passe en pilule scindée, ligne d'indication), au halo de la couleur d'accent, sur le fond d'écran
// de ta session à peine assombri (plus sombre seulement autour de la carte), sans flou. Volontairement différent du verrou (grosse horloge et
// pilule en haut) : on voit tout de suite que c'est l'écran de connexion (26/12/2026).
// Champ : cadenas ; un point par caractère tapé ; la YubiKey quand elle est branchée (elle respire quand PAM attend son
// toucher) ; ⇪ quand Verr. Maj est actif ; bouton ➜ dans la couleur d'accent (même effet qu'Entrée), anneau qui tourne pendant la
// vérification. Refus : la carte tremble et le champ rougit. Ligne d'indication sous le champ, vide le plus souvent : erreur,
// question de PAM, « Touche ta YubiKey », avertissement après 2 refus, ou l'astuce « Entrée sur un champ vide : YubiKey »
// quelques secondes à l'arrivée et quand on branche la clé.
// En bas à droite, ⏻ toujours visible : un clic déplie Redémarrer / Éteindre (second clic pour confirmer). La session seulement
// s'il y en a plusieurs ; sur un second écran, le fond seul. Entrée : le mot de passe part tout de suite ; Entrée sur un champ
// vide passe à la YubiKey. Échap : annule la vérification en cours, replie le menu ⏻ ou vide la saisie ; en essai, sur un champ
// vide, quitte. Succès : la carte rapetisse et s'efface avec le fond, puis la session démarre.
Rectangle {
    id: root
    required property var session
    required property var donnees
    property string screenName: ""
    property bool principal: true
    readonly property var ctx: session
    readonly property var pal: donnees
    readonly property var sty: donnees

    readonly property url wallSource: donnees.fondPour(screenName)
    // échelle d'interface (1 = écran 1080p)
    readonly property real u: Math.max(0.5, Math.min(1.5, Math.min(width / 1920, height / 1080)))
    readonly property string heure: Qt.formatDateTime(clock.date, sty.showSecondsFor(screenName) ? "HH:mm:ss" : "HH:mm")
    readonly property string dateLongue: clock.date.toLocaleDateString(Qt.locale("fr_FR"), "dddd d MMMM")
    readonly property bool typing: ctx.buffer.length > 0
    readonly property bool showTyping: typing && !ctx.unlocking
    readonly property bool glass: sty.glass
    readonly property string textFont: sty.uiFont

    // ── Couleurs Material, tirées de la palette du fond (celle de l'île) ──
    readonly property color encre: pal.text                                                  // texte principal
    readonly property color encreDouce: pal.subtle                                           // texte secondaire
    readonly property color carteFond: Qt.tint(pal.surface, Qt.rgba(pal.accent.r, pal.accent.g, pal.accent.b, 0.08))
    readonly property color champFond: Qt.tint(pal.surface, Qt.rgba(pal.text.r, pal.text.g, pal.text.b, 0.09))
    readonly property color accent: pal.accent
    // Encre sur l'accent : sombre sur un accent clair, claire sur un accent sombre
    readonly property color surAccent: (0.2126 * accent.r + 0.7152 * accent.g + 0.0722 * accent.b) > 0.5 ? Qt.rgba(0.07, 0.08, 0.10, 1) : "white"
    function teinte(c, a) { return Qt.rgba(c.r, c.g, c.b, a); }

    // ── Fond plus ou moins assombri selon sa clarté (échantillon 32×18 de la zone centrale) ──
    property real lum: 0.3
    property real busy: 0.05
    readonly property real leg: Math.max(Math.max(0, Math.min(1, (lum - 0.25) / 0.30)), 0.85 * Math.max(0, Math.min(1, (busy - 0.08) / 0.12)))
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

    // ── Inactivité : après 12 s sans toucher, la carte s'estompe un peu ; la moindre activité la rend ──
    property bool idle: false
    property real idleK: idle ? 1 : 0
    Behavior on idleK { NumberAnimation { duration: Mouvement.ms(root.idle ? 1100 : 260); easing.type: Easing.OutCubic } }
    Timer {
        id: idleTimer
        interval: 12000
        running: !root.typing && !root.ctx.unlocking && !root.ctx.busy
        onTriggered: root.idle = true
    }
    function wake() { root.idle = false; idleTimer.restart(); }

    color: pal.bg

    SystemClock { id: clock; precision: root.sty.showSecondsFor(root.screenName) ? SystemClock.Seconds : SystemClock.Minutes }

    // ── Arrivée et sortie ──
    property real shown: 0          // 0 → 1 à l'arrivée (fondu court), 1 → 0 au succès
    NumberAnimation on shown { from: 0; to: 1; duration: Mouvement.ms(400); easing.type: Easing.OutCubic }
    Connections {
        target: root.ctx
        function onUnlockingChanged() {
            if (root.ctx.unlocking) { outAnim.start(); finalFade.start(); }
        }
        function onFailsChanged() { root.flashRed(); root.wake(); }
        function onBufferChanged() { root.wake(); }
    }
    NumberAnimation { id: outAnim; target: root; property: "shown"; to: 0; duration: Mouvement.ms(560); easing.type: Easing.InOutCubic }
    SequentialAnimation {
        id: finalFade
        PauseAnimation { duration: Mouvement.ms(600) }
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: Mouvement.ms(160); easing.type: Easing.InQuad }
    }

    // ── Fond : le fond d'écran de ta session (copié), net, assombri et désaturé ──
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
        brightness: (-0.04 - 0.08 * root.leg) * root.shown
        saturation: -0.12 * root.shown
        contrast: 0.04 * root.shown
        opacity: root.shown
    }
    Rectangle {
        anchors.fill: parent
        opacity: root.shown
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#2a080604" }
            GradientStop { position: 0.45; color: "#0c080604" }
            GradientStop { position: 1.0; color: "#38080604" }
        }
    }
    // Assombrissement seulement autour de la carte : le fond reste visible ailleurs, la carte reste lisible
    Shape {
        anchors.fill: parent
        visible: root.principal
        opacity: root.shown
        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.width / 2
                centerY: carte.y + carte.height / 2
                centerRadius: Math.round(560 * root.u)
                focalX: centerX
                focalY: centerY
                GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.42 + 0.14 * root.leg) }
                GradientStop { position: 0.35; color: Qt.rgba(0, 0, 0, 0.30 + 0.10 * root.leg) }
                GradientStop { position: 0.7; color: Qt.rgba(0, 0, 0, 0.12 + 0.05 * root.leg) }
                GradientStop { position: 1.0; color: "transparent" }
            }
            PathRectangle { x: 0; y: 0; width: root.width; height: root.height }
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
        if (root.menuAlim) { root.replierAlim(); return; }
        if (root.ctx.buffer.length) { root.ctx.buffer = ""; return; }
        if (root.ctx.essai) Qt.quit();
    }
    Timer { id: capsTimer; interval: 80; onTriggered: root.ctx.checkCaps() }
    Connections {
        target: root.ctx
        function onBusyChanged() { if (!root.ctx.busy && root.principal) input.forceActiveFocus(); }
    }
    MouseArea {
        anchors.fill: parent
        z: -1
        hoverEnabled: true
        onPositionChanged: root.wake()
        onPressed: if (root.principal) input.forceActiveFocus()
    }

    // ── Refus et YubiKey ──
    property bool red: false
    function flashRed() { red = true; redTimer.restart(); shake.restart(); }
    Timer { id: redTimer; interval: 900; onTriggered: root.red = false }
    // YubiKey : discrète quand elle est branchée (Entrée sur un champ vide l'utilise), plus vive quand PAM attend son toucher
    readonly property bool keyWaiting: ctx.keyState === "touch"
    readonly property bool keyVisible: ctx.keyPresent || keyWaiting
    property real keyPulse: 1
    // Astuce « Entrée sur un champ vide : YubiKey » : 5 s à l'arrivée et quand on branche la clé, puis elle s'efface
    property bool astuce: false
    function montrerAstuce() { if (root.keyVisible) { root.astuce = true; astuceTimer.restart(); } }
    Timer { id: astuceTimer; interval: 5000; onTriggered: root.astuce = false }
    onKeyVisibleChanged: montrerAstuce()
    Component.onCompleted: montrerAstuce()
    SequentialAnimation on keyPulse {
        running: root.keyWaiting
        loops: Animation.Infinite
        NumberAnimation { to: 0.35; duration: Mouvement.loop(700); easing.type: Easing.InOutSine }
        NumberAnimation { to: 1; duration: Mouvement.loop(700); easing.type: Easing.InOutSine }
        onRunningChanged: if (!running) root.keyPulse = 1
    }

    // ═════════ La carte ═════════
    readonly property real pad: Math.round(32 * u)
    readonly property real champH: Math.round(56 * u)
    readonly property real coinInterieur: Math.round(8 * u)     // coins intérieurs de la pilule scindée (Material 3)
    // L'heure : Roboto Flex fine, chiffres de même largeur (tnum) ; plus petite avec les secondes, pour tenir dans la carte
    readonly property int tailleHeure: Math.round((sty.showSecondsFor(screenName) ? 64 : 96) * u)
    TextMetrics { id: tmZero; text: "0"; font.family: root.textFont; font.pixelSize: root.tailleHeure; font.weight: Font.Light; font.features: { "tnum": 1 } }
    TextMetrics { id: tmDeuxPoints; text: ":"; font.family: root.textFont; font.pixelSize: root.tailleHeure; font.weight: Font.Light; font.features: { "tnum": 1 } }
    FontMetrics { id: fmHeure; font.family: root.textFont; font.pixelSize: root.tailleHeure; font.weight: Font.Light }
    // Un caractère de l'heure ; un chiffre qui change roule : l'ancien monte et s'efface, le nouveau arrive d'en bas
    component Chiffre: Item {
        id: ch
        property string caractere: "0"
        property string montre: caractere
        readonly property bool fixe: caractere === ":"
        width: Math.round(fixe ? tmDeuxPoints.advanceWidth : tmZero.advanceWidth)
        height: Math.ceil(fmHeure.height)
        clip: true
        onCaractereChanged: {
            if (caractere === montre) return;
            ancien.text = montre;
            montre = caractere;
            if (!fixe) roule.restart();
        }
        Text {
            id: actuel
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: ch.montre
            color: root.encre
            font.family: root.textFont; font.pixelSize: root.tailleHeure; font.weight: Font.Light; font.features: { "tnum": 1 }
        }
        Text {
            id: ancien
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            opacity: 0
            color: root.encre
            font: actuel.font
        }
        ParallelAnimation {
            id: roule
            NumberAnimation { target: actuel; property: "y"; from: ch.height * 0.5; to: 0; duration: Mouvement.ms(560); easing.type: Easing.OutCubic }
            NumberAnimation { target: actuel; property: "opacity"; from: 0; to: 1; duration: Mouvement.ms(420) }
            NumberAnimation { target: ancien; property: "y"; from: 0; to: -ch.height * 0.5; duration: Mouvement.ms(420); easing.type: Easing.InCubic }
            NumberAnimation { target: ancien; property: "opacity"; from: 1; to: 0; duration: Mouvement.ms(300) }
        }
    }
    // Halo de la couleur d'accent autour de la carte : 14 couches arrondies de plus en plus larges et transparentes (un vrai
    // dégradé ; 5 couches seulement se voyaient en marches)
    Item {
        visible: root.principal
        x: carte.x; y: carte.y
        width: carte.width; height: carte.height
        opacity: carte.opacity
        Repeater {
            model: 14
            Rectangle {
                required property int index
                readonly property real g: (index + 1) * Math.round(3 * root.u)
                x: -g
                y: -g + Math.round(6 * root.u)
                width: parent.width + 2 * g
                height: parent.height + 2 * g
                radius: carte.radius + g
                color: root.teinte(root.accent, 0.026 * Math.pow(1 - index / 14, 1.6))
            }
        }
    }
    GlassCard {
        id: carte
        visible: root.principal
        property real shakeX: 0
        width: Math.round(384 * root.u)
        height: contenu.implicitHeight + Math.round(34 * root.u) + Math.round(26 * root.u)
        radius: Math.round(32 * root.u)
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round((root.height - height) / 2 - 24 * root.u + (1 - root.shown) * 16 * root.u)
        glass: root.glass
        backdrop: bgRaw
        flatColor: root.teinte(root.carteFond, 0.94)
        glassTint: Qt.rgba(0, 0, 0, 0.30)
        shadowStrength: 0.6
        opacity: root.shown * (1 - 0.18 * root.idleK)
        transform: [
            Scale {
                origin.x: carte.width / 2
                origin.y: carte.height / 2
                xScale: 1 - 0.04 * (1 - root.shown) * (root.ctx.unlocking ? 1 : 0)
                yScale: xScale
            },
            Translate { x: carte.shakeX }
        ]
        SequentialAnimation {
            id: shake
            NumberAnimation { target: carte; property: "shakeX"; to: -10 * root.u; duration: 55 }
            NumberAnimation { target: carte; property: "shakeX"; to: 9 * root.u; duration: 70 }
            NumberAnimation { target: carte; property: "shakeX"; to: -6 * root.u; duration: 70 }
            NumberAnimation { target: carte; property: "shakeX"; to: 3 * root.u; duration: 60 }
            NumberAnimation { target: carte; property: "shakeX"; to: 0; duration: 60 }
        }

        Column {
            id: contenu
            x: root.pad
            y: Math.round(34 * root.u)
            width: carte.width - 2 * root.pad
            spacing: 0

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                Repeater {
                    model: root.heure.length
                    Chiffre {
                        required property int index
                        caractere: root.heure.charAt(index)
                    }
                }
            }
            Item { width: 1; height: Math.round(4 * root.u) }
            // La date en petites capitales espacées
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                text: root.dateLongue.toUpperCase()
                font.family: root.textFont
                font.weight: Font.Medium
                font.pixelSize: Math.round(13 * root.u)
                font.letterSpacing: Math.round(2.4 * root.u)
                color: root.encreDouce
            }
            Item { width: 1; height: Math.round(30 * root.u) }

            // Le champ : pilule scindée (Material 3) ; à gauche la saisie, à droite le bouton ➜, séparés par un fin espace
            Row {
                width: parent.width
                height: root.champH
                spacing: Math.round(3 * root.u)
            Rectangle {
                id: champ
                width: parent.width - bouton.width - parent.spacing
                height: parent.height
                topLeftRadius: height / 2
                bottomLeftRadius: height / 2
                topRightRadius: root.coinInterieur
                bottomRightRadius: root.coinInterieur
                color: root.champFond
                border.width: Math.round(2 * root.u)
                border.color: root.red ? root.pal.danger : root.teinte(root.accent, root.showTyping || root.ctx.busy ? 0.85 : 0)
                Behavior on border.color { ColorAnimation { duration: Mouvement.ms(180) } }
                MatIcon {
                    id: cadenas
                    name: "lock"
                    width: Math.round(20 * root.u); height: width
                    x: Math.round(20 * root.u)
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.red ? root.pal.danger : root.encreDouce
                    Behavior on color { ColorAnimation { duration: Mouvement.ms(200) } }
                }
                // Vide : « Mot de passe » ; sinon un point par caractère (au plus ce que le champ peut montrer)
                Text {
                    anchors.left: cadenas.right
                    anchors.leftMargin: Math.round(14 * root.u)
                    anchors.verticalCenter: parent.verticalCenter
                    text: "Mot de passe"
                    font.family: root.textFont
                    font.pixelSize: Math.round(16 * root.u)
                    color: root.encreDouce
                    opacity: root.showTyping ? 0 : 0.8
                    Behavior on opacity { NumberAnimation { duration: Mouvement.ms(140) } }
                }
                // Zone des points : du cadenas jusqu'à la première icône visible à droite (⇪, clé ou bouton)
                Item {
                    id: zonePoints
                    anchors.left: cadenas.right
                    anchors.leftMargin: Math.round(16 * root.u)
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property real limite: root.ctx.caps ? capsIcone.x : (root.keyVisible ? cleIcone.x : champ.width - Math.round(8 * root.u))
                    width: Math.max(0, limite - x - Math.round(10 * root.u))
                    height: Math.round(9 * root.u)
                    readonly property int maxi: Math.max(1, Math.floor((width + Math.round(7 * root.u)) / Math.round(16 * root.u)))
                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Math.round(7 * root.u)
                    Repeater {
                        model: Math.min(root.ctx.buffer.length, zonePoints.maxi)
                        Rectangle {
                            width: Math.round(9 * root.u); height: width; radius: width / 2
                            color: root.red ? root.pal.danger : root.encre
                            Component.onCompleted: pop.start()
                            NumberAnimation on scale { id: pop; from: 0; to: 1; duration: Mouvement.ms(220); easing.type: Easing.OutBack; easing.overshoot: 2; running: false }
                        }
                    }
                }
                }
                MatIcon {
                    id: capsIcone
                    name: "capslock"
                    width: root.ctx.caps ? Math.round(18 * root.u) : 0
                    height: Math.round(18 * root.u)
                    anchors.right: cleIcone.left
                    anchors.rightMargin: root.ctx.caps ? Math.round(10 * root.u) : 0
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.encre
                    opacity: root.ctx.caps ? 0.9 : 0
                    Behavior on opacity { NumberAnimation { duration: Mouvement.ms(200) } }
                }
                MatIcon {
                    id: cleIcone
                    name: "usb"
                    width: Math.round(18 * root.u); height: width
                    anchors.right: parent.right
                    anchors.rightMargin: Math.round(18 * root.u)
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.keyWaiting ? root.accent : root.encreDouce
                    opacity: root.keyVisible ? (root.keyWaiting ? root.keyPulse : 0.6) : 0
                    Behavior on opacity { NumberAnimation { duration: Mouvement.ms(260) } }
                }
            }
                // Bouton ➜ (même effet qu'Entrée) : tonal au repos, plein dans l'accent pendant la saisie ; anneau qui tourne pendant
                // la vérification
                Rectangle {
                    id: bouton
                    readonly property bool actif: root.showTyping || root.ctx.busy
                    width: Math.round(64 * root.u)
                    height: parent.height
                    topLeftRadius: root.coinInterieur
                    bottomLeftRadius: root.coinInterieur
                    topRightRadius: height / 2
                    bottomRightRadius: height / 2
                    color: actif ? (boutonArea.containsMouse ? Qt.lighter(root.accent, 1.08) : root.accent)
                        : Qt.tint(root.champFond, root.teinte(root.accent, boutonArea.containsMouse ? 0.40 : 0.26))
                    Behavior on color { ColorAnimation { duration: Mouvement.ms(180) } }
                    MatIcon {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: -Math.round(2 * root.u)
                        width: Math.round(22 * root.u); height: width
                        name: "arrow"
                        color: bouton.actif ? root.surAccent : root.encre
                        visible: !root.ctx.busy
                    }
                    Shape {
                        anchors.centerIn: parent
                        anchors.horizontalCenterOffset: -Math.round(2 * root.u)
                        width: Math.round(20 * root.u); height: width
                        visible: root.ctx.busy
                        preferredRendererType: Shape.CurveRenderer
                        ShapePath {
                            strokeColor: root.surAccent
                            strokeWidth: Math.max(2, Math.round(2.5 * root.u))
                            fillColor: "transparent"
                            capStyle: ShapePath.RoundCap
                            PathAngleArc {
                                centerX: Math.round(10 * root.u); centerY: centerX
                                radiusX: Math.round(8 * root.u); radiusY: radiusX
                                startAngle: 0; sweepAngle: 270
                            }
                        }
                        RotationAnimation on rotation { from: 0; to: 360; duration: Mouvement.loop(900); loops: Animation.Infinite; running: root.ctx.busy }
                    }
                    MouseArea {
                        id: boutonArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        enabled: !root.ctx.busy && !root.ctx.unlocking
                        onClicked: { root.wake(); root.ctx.submit(); if (root.principal) input.forceActiveFocus(); }
                    }
                }
            }

            // Ligne d'indication : toujours là (la carte ne change pas de taille), vide quand rien ne compte
            Item { width: 1; height: Math.round(12 * root.u) }
            // Le dernier message reste écrit pendant qu'il s'efface (fondu), la ligne garde sa hauteur
            Text {
                id: note
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                // Avertissement : faillock bloque le compte 10 min au 3e échec (sudo compris) ; l'écran ne voit que ses refus à lui
                readonly property bool alerte: root.ctx.fails >= 2
                readonly property string msg: root.ctx.unlocking ? ""
                    : (root.ctx.erreur !== "" ? root.ctx.erreur
                    : (root.ctx.info !== "" && !root.keyWaiting ? root.ctx.info
                    : (root.keyWaiting ? "Touche ta YubiKey"
                    : (alerte ? "Au 3e échec, compte bloqué 10 min"
                    : (root.astuce && !root.typing ? "Entrée sur un champ vide : YubiKey" : "")))))
                readonly property color teinteMsg: root.ctx.erreur !== "" ? root.pal.danger : (alerte && !root.keyWaiting ? root.pal.warn : root.encreDouce)
                property string affiche: " "
                property color couleur: root.encreDouce
                onMsgChanged: if (msg !== "") { affiche = msg; couleur = teinteMsg; }
                onTeinteMsgChanged: if (msg !== "") couleur = teinteMsg
                text: affiche
                font.family: root.textFont
                font.weight: root.ctx.erreur !== "" ? Font.DemiBold : Font.Normal
                font.pixelSize: Math.round(14 * root.u)
                color: couleur
                opacity: msg !== "" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: Mouvement.ms(note.msg !== "" ? 160 : 600) } }
                elide: Text.ElideRight
            }
        }
    }

    // ═════════ En bas : la session, seulement s'il y en a plusieurs (clic : la suivante) ═════════
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Math.round(72 * root.u)
        visible: root.principal && root.ctx.sessions.length > 1
        opacity: root.shown * (1 - 0.4 * root.idleK)
        width: sessRow.implicitWidth; height: sessRow.implicitHeight
        Row {
            id: sessRow
            spacing: Math.round(4 * root.u)
            Text {
                text: root.ctx.session.nom
                font.family: root.textFont
                font.pixelSize: Math.round(14 * root.u)
                color: root.teinte(root.encre, sessArea.containsMouse ? 0.95 : 0.6)
            }
            MatIcon {
                name: "chevron"
                width: Math.round(14 * root.u); height: width
                anchors.verticalCenter: parent.verticalCenter
                color: root.teinte(root.encre, sessArea.containsMouse ? 0.95 : 0.6)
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

    // ═════════ En bas à droite : l'icône ⏻, toujours visible ; un clic déplie Redémarrer / Éteindre (second clic pour confirmer :
    //           le bouton rougit et « Clique encore » s'affiche au-dessus), › les replie ; sans survol, le menu se replie seul
    //           au bout de 5 s ═════════
    property bool menuAlim: false
    function replierAlim() {
        root.menuAlim = false;
        root.ctx.confirmation = "";
    }
    Timer {
        interval: 5000
        running: root.menuAlim && !alimHover.hovered && root.ctx.confirmation === ""
        onTriggered: root.replierAlim()
    }
    Row {
        id: alimRow
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Math.round(32 * root.u)
        spacing: Math.round(12 * root.u)
        visible: root.principal
        opacity: root.shown * (1 - 0.35 * root.idleK)
        HoverHandler { id: alimHover }
        Repeater {
            model: [
                { icone: "restart", action: "redemarrer", nom: "Redémarrer" },
                { icone: "power", action: "eteindre", nom: "Éteindre" }
            ]
            Item {
                id: btn
                required property var modelData
                readonly property bool armed: root.ctx.confirmation === modelData.action
                width: root.menuAlim ? Math.round(44 * root.u) : 0
                height: Math.round(44 * root.u)
                visible: width > 0.5
                opacity: root.menuAlim ? 1 : 0
                Behavior on width { NumberAnimation { duration: Mouvement.ms(220); easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: Mouvement.ms(180) } }
                GlassCard {
                    anchors.fill: parent
                    radius: height / 2
                    glass: root.glass
                    backdrop: bgRaw
                    flatColor: btn.armed ? root.teinte(root.pal.danger, 0.85) : root.teinte(root.carteFond, btnArea.containsMouse ? 1 : 0.9)
                    glassTint: btn.armed ? root.teinte(root.pal.danger, 0.45) : Qt.rgba(0, 0, 0, btnArea.containsMouse ? 0.38 : 0.22)
                    shadowStrength: 0.3
                }
                MatIcon {
                    anchors.centerIn: parent
                    width: Math.round(20 * root.u); height: width
                    name: btn.modelData.icone
                    color: root.encre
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
                    text: btn.armed ? "Clique encore" : btn.modelData.nom
                    font.family: root.textFont
                    font.pixelSize: Math.round(13 * root.u)
                    color: root.encre
                    opacity: btnArea.containsMouse || btn.armed ? 0.9 : 0
                    Behavior on opacity { NumberAnimation { duration: Mouvement.ms(140) } }
                }
            }
        }
        // L'icône elle-même : ⏻ menu fermé, › menu ouvert (le replie et annule une confirmation en attente)
        Item {
            width: Math.round(44 * root.u); height: width
            GlassCard {
                anchors.fill: parent
                radius: width / 2
                glass: root.glass
                backdrop: bgRaw
                flatColor: root.teinte(root.carteFond, alimArea.containsMouse ? 1 : 0.9)
                glassTint: Qt.rgba(0, 0, 0, alimArea.containsMouse ? 0.38 : 0.22)
                shadowStrength: 0.3
            }
            MatIcon {
                anchors.centerIn: parent
                width: Math.round(20 * root.u); height: width
                name: root.menuAlim ? "chevron" : "power"
                color: root.encre
                opacity: alimArea.containsMouse || root.menuAlim ? 1 : 0.72
            }
            MouseArea {
                id: alimArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.wake();
                    if (root.menuAlim) root.replierAlim(); else root.menuAlim = true;
                    if (root.principal) input.forceActiveFocus();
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
            color: root.encre
        }
    }
}
