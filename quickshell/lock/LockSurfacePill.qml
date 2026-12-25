import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "Singletons"

// Écran de verrouillage « pilule » (v2 ; la v1 reste disponible : Réglages › Verrouillage › Disposition « Classique »).
// Une seule grosse horloge en verre dépoli au centre d'un fond d'écran net, et la pilule de l'île en haut, au centre.
// Principe (les mêmes raisons que dans la vidéo qui a servi de modèle) : l'horloge est la vedette, rien d'autre ne
// l'encombre ; les complications (avatar, champ de mot de passe) n'existent que quand on en a besoin.
//   - la pilule a la forme et le style de l'île (Material = noir uni ; verre liquide = verre dépoli et liseré) ; au repos elle
//     porte un cadenas et, en discret à côté, la YubiKey (qui respire quand elle attend un toucher) ;
//   - saisie       : la pilule se déploie comme l'île et affiche un point par caractère (cadenas à gauche, YubiKey à droite),
//                    avec un petit « tac » à chaque caractère ; elle se referme quand la saisie est vidée ;
//   - vérification : la pilule respire ;
//   - refus        : la pilule tremble, le cadenas vire au rouge, « Mot de passe incorrect » dessous ;
//   - effacement   : Échap ou Ctrl+Retour arrière vident la saisie ;
//   - Verr. Maj    : une ligne le dit sous la pilule ;
//   - déverrouillage : l'horloge s'envole vers la pilule (là où est l'île), qui l'avale, puis l'écran s'efface.
// Même interface que LockSurface (ctx, pal, st, sty, screenName, preview, wallSource) : shell.qml choisit l'un ou l'autre.
Rectangle {
    id: root
    required property var ctx
    required property var pal
    required property var st
    required property var sty
    property string screenName: ""
    /** Aperçu dans Réglages (jamais en vraie session) : pas de focus clavier, fond choisi par l'appelant. */
    property bool preview: false
    // Fond d'écran de CET écran : relevé dans la carte de l'île (sortie → image ; une vidéo est remplacée par son image fixe).
    // Le lien ~/.cache/hyprlock/current-wallpaper n'est plus créé par l'île.
    property url wallSource: root.pickWall(root.screenName)
    readonly property string stateDir: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    FileView { id: wallMap; path: root.stateDir + "/dynamique-island-wallpaper-map"; blockLoading: true; printErrors: false }
    function pickWall(name) {
        var pic = "";
        var lines = (wallMap.text() || "").split("\n");
        for (var i = 0; i < lines.length; i++) {
            var f = lines[i].split("\t");
            if (f.length >= 2 && f[0] === name) { pic = f[1]; break; }
            if (f.length >= 2 && pic === "") pic = f[1];      // repli : le premier écran de la liste
        }
        if (/\.(mp4|webm|mkv|mov)$/i.test(pic)) pic = root.stateDir + "/dynamique-island-wallpaper-still.png";
        return pic.length ? "file://" + pic : "file://" + Quickshell.env("HOME") + "/.cache/hyprlock/current-wallpaper";
    }

    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    // échelle d'interface (1 = écran 1080p)
    readonly property real u: Math.max(0.5, Math.min(1.5, Math.min(width / 1920, height / 1080)))
    readonly property string hhmm: Qt.formatDateTime(clock.date, "HH:mm")
    readonly property string ss: Qt.formatDateTime(clock.date, "ss")
    // Crème des chiffres et des points : la couleur de texte de la palette, désaturée et éclaircie.
    readonly property color cCream: Qt.hsla(pal.text.hslHue, Math.min(pal.text.hslSaturation, 0.30), 0.84, 1)
    readonly property bool typing: ctx.buffer.length > 0
    /** La saisie ne se voit plus dès que le déverrouillage commence : la pilule reprend la forme de l'île. */
    readonly property bool showTyping: typing && !ctx.unlocking
    // La pilule se pose EXACTEMENT où est l'île (même échelle, même marge, même bord) : au verrouillage la vraie île, visible sur la
    // capture du bureau, est remplacée sans saut par la pilule du verrou, et au déverrouillage l'horloge retourne à cet endroit.
    readonly property real isl: Math.max(0.5, height / 1080 * sty.scaleFor(screenName))
    readonly property real islH: 38 * isl
    // Largeur de repos : la Bande minimale fait 160 px à l'échelle 1 (repliée, la capsule en fait la moitié) ; les faces pilule
    // suivent leur contenu (heure) : ~112 px, estimation.
    readonly property real islW: (sty.strip || sty.clockSecondsFor(screenName) ? 160 : 88) * isl
    readonly property real islGap: sty.strip ? 0 : 8 * sty.gapFor(screenName) * isl      // la Bande est collée au bord, sans marge
    // Bande : coins hauts droits. On prolonge la pilule au-dessus du bord de l'écran (la partie cachée), la partie visible a donc le haut plat.
    readonly property real topExtra: (sty.strip && !islBottom) ? islH * 0.5 : 0
    readonly property bool islBottom: sty.islandEdge === "bottom"
    // Comme dans l'île d'origine : la pilule part de la place de l'île AU REPOS (avec le repli automatique : la petite capsule de
    // moitié collée au bord, qu'on voit sur la capture du bureau), DESCEND se déployer d'une trentaine de pixels quand l'écran se
    // verrouille, et REMONTE se replier dans la capsule du bord quand il se déverrouille.
    readonly property real islDrop: 0      // le mot de passe se saisit DANS l'île, à sa place visible (pas plus bas)
    readonly property real restScale: sty.autoHide ? 0.5 : 1
    readonly property real islCenterY: sty.restCenterY(height, screenName)                  // centre de l'île au repos (peut être au-dessus de l'écran)
    readonly property real lockCenterY: islBottom ? height - islGap - islDrop - islH / 2 : islGap + islDrop + islH / 2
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
    readonly property bool glass: sty.glass

    // ── #4 Horloge adaptée au fond : luminosité moyenne de la zone centrale du fond d'écran (échantillon 32×18). Fond sombre : crème
    //      translucide ; fond clair : l'encre sombre prend le relais, sinon l'horloge disparaîtrait. QS_LOCK_LUM=0..1 force la valeur (essais). ──
    property real lum: parseFloat(Quickshell.env("QS_LOCK_LUM")) >= 0 ? parseFloat(Quickshell.env("QS_LOCK_LUM")) : 0.3
    /** « Chargé » : écart-type de la luminosité de la zone centrale (un fond avec beaucoup de détails, pixel-art, ville…). QS_LOCK_BUSY force la valeur (essais). */
    property real busy: parseFloat(Quickshell.env("QS_LOCK_BUSY")) >= 0 ? parseFloat(Quickshell.env("QS_LOCK_BUSY")) : 0.05
    /** Fond très clair : l'encre sombre prend le relais (au-delà de 0,62 de luminosité ; en dessous, la crème reste lisible grâce au voile ci-dessous). */
    readonly property real lumK: Math.max(0, Math.min(1, (lum - 0.62) / 0.15))
    /** Besoin de lisibilité : fond moyen à clair OU chargé en détails. 0 = fond sombre et calme (rien ne change), 1 = voile, opacité et ombre au maximum. */
    readonly property real leg: Math.max(Math.max(0, Math.min(1, (lum - 0.25) / 0.30)), 0.85 * Math.max(0, Math.min(1, (busy - 0.08) / 0.12))) * (1 - lumK)
    readonly property color ink: Qt.rgba(0.07, 0.09, 0.13, 1)
    /** Couleur des chiffres et de la ligne d'état : crème sur fond sombre, encre sur fond clair. */
    readonly property color tone: Qt.tint(cClock, Qt.rgba(ink.r, ink.g, ink.b, lumK))
    /** Teinte de l'horloge : l'accent de la palette (pywal / matugen, donc le fond d'écran), éclairci à 84 % pour rester lisible, avec la saturation
     *  plafonnée à 75 % (un accent très vif ferait « néon »). Les autres textes gardent la crème neutre (cCream). */
    readonly property color cClock: Qt.hsla(pal.accent.hslHue >= 0 ? pal.accent.hslHue : 0, Math.min(0.75, pal.accent.hslSaturation), 0.84, 1)
    Canvas {
        id: lumCv
        width: 32; height: 18
        visible: false
        renderTarget: Canvas.Image
        function load() { loadImage(root.wallSource); }
        Component.onCompleted: load()
        Connections { target: root; function onWallSourceChanged() { lumCv.load(); } }
        onImageLoaded: requestPaint()
        onPaint: {
            if (parseFloat(Quickshell.env("QS_LOCK_LUM")) >= 0 && parseFloat(Quickshell.env("QS_LOCK_BUSY")) >= 0) return;      // valeurs forcées (essais)
            var ctx = getContext("2d");
            ctx.drawImage(root.wallSource, 0, 0, 32, 18);
            var d = ctx.getImageData(4, 5, 24, 9).data, s = 0, q = 0, n = d.length / 4;
            for (var i = 0; i < d.length; i += 4) {
                var l = (0.2126 * d[i] + 0.7152 * d[i + 1] + 0.0722 * d[i + 2]) / 255;
                s += l; q += l * l;
            }
            var mean = s / Math.max(1, n);
            // le fond est un peu assombri par le verrou (voile + luminosité −10 %) : on tient compte de ce qui est réellement affiché
            root.lum = mean * 0.82;
            root.busy = Math.sqrt(Math.max(0, q / Math.max(1, n) - mean * mean));
        }
    }

    // ── #9 Inactivité : après 12 s sans toucher, l'horloge rapetisse et la pilule se replie ; la moindre touche ou le moindre mouvement les rend. ──
    property bool idle: false
    readonly property real idleK: idleAnim
    property real idleAnim: idle ? 1 : 0
    Behavior on idleAnim { NumberAnimation { duration: LockMotion.ms(root.idle ? 1100 : 260); easing.type: Easing.OutCubic } }
    Timer {
        id: idleTimer
        interval: parseInt(Quickshell.env("QS_LOCK_IDLE_MS")) > 0 ? parseInt(Quickshell.env("QS_LOCK_IDLE_MS")) : 12000     // QS_LOCK_IDLE_MS : essais
        running: (!root.preview || parseInt(Quickshell.env("QS_LOCK_IDLE_MS")) > 0) && !root.typing && !root.ctx.unlocking && !root.ctx.busy
        onTriggered: root.idle = true
    }
    function wake() { root.idle = false; idleTimer.restart(); }

    // ── #8 Fond qui respire : zoom très lent (1,5 % au plus), suspendu en « mouvement réduit » et pendant le déverrouillage ──
    property real breath: 0
    SequentialAnimation on breath {
        running: (!root.preview || Quickshell.env("QS_LOCK_BREATH") === "1") && !LockMotion.reduce && root.arrive >= 1 && !root.ctx.unlocking
        loops: Animation.Infinite
        NumberAnimation { to: 1; duration: LockMotion.loop(16000); easing.type: Easing.InOutSine }
        NumberAnimation { to: 0; duration: LockMotion.loop(16000); easing.type: Easing.InOutSine }
    }

    // Police de l'horloge : une police « Display » SF (celle de la vidéo : conçue pour les grands corps, chasse resserrée) si elle est
    // installée, sinon Inter Display (la variante « display » d'Inter, libre, installée dans ~/.local/share/fonts), sinon la police de l'île (Adwaita Sans). Une police « text » à cette taille aurait un espacement trop lâche.
    readonly property string clockFont: sty.clockFont      // choix de Réglages › Verrouillage › Police (auto = SF si installée)
    readonly property bool sfFont: clockFont.indexOf("SF ") === 0

    color: pal.bg

    SystemClock { id: clock; precision: root.sty.showSecondsFor(root.screenName) ? SystemClock.Seconds : SystemClock.Minutes }

    // ── Sortie (déverrouillage) : tout s'efface, le fond redevient la capture du bureau, puis l'écran s'éteint ──
    property real shown: 0          // 0 → 1 à l'arrivée, 1 → 0 au déverrouillage (fond, ligne d'état)
    property real arrive: 0         // 0 → 1 à l'arrivée, ne redescend pas (horloge et pilule restent jusqu'au bout)
    property real fly: 0            // 0 → 1 au déverrouillage : l'horloge s'envole vers la pilule (là où est l'île)
    NumberAnimation on shown { from: 0; to: 1; duration: LockMotion.ms(1000); easing.type: Easing.OutCubic }
    NumberAnimation on arrive { from: 0; to: 1; duration: LockMotion.ms(1000); easing.type: Easing.OutCubic }
    Connections {
        target: root.ctx
        function onUnlockingChanged() {
            if (root.ctx.unlocking) { outAnim.start(); flyAnim.start(); gulp.start(); finalFade.start(); }
        }
        function onFailsChanged() { root.flashRed(); root.wake(); }
        function onBufferChanged() { root.wake(); }
    }
    NumberAnimation { id: outAnim; target: root; property: "shown"; to: 0; duration: LockMotion.ms(560); easing.type: Easing.InOutCubic }
    // l'horloge part un instant après le début de la fermeture de la pilule, accélère puis ralentit en arrivant (InOutQuart)
    SequentialAnimation {
        id: flyAnim
        PauseAnimation { duration: LockMotion.ms(60) }
        NumberAnimation { target: root; property: "fly"; to: 1; duration: LockMotion.ms(440); easing.type: Easing.InOutQuart }
    }
    SequentialAnimation {
        id: finalFade
        PauseAnimation { duration: LockMotion.ms(600) }
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: LockMotion.ms(160); easing.type: Easing.InQuad }
    }

    // ── Fond : capture du bureau (pour partir sans saut), puis le fond d'écran net par-dessus ──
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
        id: bgFx
        anchors.fill: parent
        source: bgRaw
        visible: shot.status === Image.Ready || wall.status === Image.Ready
        autoPaddingEnabled: false
        brightness: (-0.10 - 0.12 * root.leg) * root.shown
        saturation: -0.32 * root.shown
        contrast: 0.06 * root.shown
        scale: 1 + 0.015 * root.breath * (1 - Math.min(1, root.fly * 2))      // revient à 1 avant la fin du déverrouillage (fond identique au bureau)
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

    // Voile de lisibilité : une bande sombre très douce derrière l'horloge, d'autant plus marquée que le fond est clair ou chargé.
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
            root.wake();
            root.ctx.poke();
            if (event.key === Qt.Key_CapsLock) capsTimer.restart();
            // Ctrl + Retour arrière : tout effacer d'un coup (la pilule redevient celle du repos)
            if (event.key === Qt.Key_Backspace && (event.modifiers & Qt.ControlModifier)) { root.ctx.buffer = ""; event.accepted = true; }
        }
        Component.onCompleted: if (!root.preview) forceActiveFocus()
    }
    Timer { id: capsTimer; interval: 80; onTriggered: root.ctx.checkCaps() }
    Connections {
        target: root.ctx
        function onBusyChanged() { if (!root.ctx.busy) input.forceActiveFocus(); }
    }
    MouseArea { anchors.fill: parent; z: -1; hoverEnabled: true; onPositionChanged: { root.wake(); root.ctx.poke(); } onPressed: input.forceActiveFocus() }

    // ═════════ Horloge translucide ═════════
    // Le chiffre est du TEXTE Qt tracé directement (vectoriel, bords lissés par le moteur de texte) en crème translucide, plus
    // opaque en haut qu'en bas (tranches horizontales d'opacité décroissante, invisibles à l'œil), avec une ombre douce
    // dessous. Il ne passe plus par un masque de pixels (MultiEffect) : c'est ce masque qui dessinait l'escalier sur les bords.
    Text {
        id: clockText                  // modèle de police et mesure (jamais affiché)
        visible: false
        textFormat: root.sty.showSecondsFor(root.screenName) ? Text.RichText : Text.PlainText
        // « Afficher les secondes » (désactivé par défaut) : les secondes en plus petit, sur la même ligne de base
        text: root.sty.showSecondsFor(root.screenName) ? root.hhmm + "<span style=\"font-size:" + Math.round(110 * root.u) + "px\">:" + root.ss + "</span>" : root.hhmm
        font.family: root.clockFont
        font.weight: root.sfFont ? Font.Black : Font.ExtraBold
        font.pixelSize: Math.round(300 * root.u)
        font.letterSpacing: -Math.round(300 * root.u * 0.025)      // chasse resserrée, comme une police « display »
        font.hintingPreference: Font.PreferNoHinting
    }
    component ClockGlyphs: Text {
        textFormat: clockText.textFormat
        text: clockText.text
        font: clockText.font
        // rendu « courbes » (Qt ≥ 6.7) : contours vectoriels, lissage en niveaux de gris, jamais de franges colorées LCD
        renderType: Text.CurveRendering
        antialiasing: true
        smooth: true
    }
    Item {
        id: clockGroup
        readonly property real k: Math.max(0, Math.min(1, (root.arrive - 0.15) / 0.7))
        property real minuteBump: 1
        anchors.fill: parent
        // au déverrouillage l'horloge s'éteint vers la fin du vol (elle se fait « avaler » par la pilule)
        opacity: k * (1 - Math.max(0, (root.fly - 0.55) / 0.45)) * (1 - 0.22 * root.idleK)
        // l'horloge « sort » de la pilule en arrivant (elle descend un peu en grossissant) ; au déverrouillage elle y retourne
        // (× 0,9999 : une échelle différente de 1 oblige Qt à lisser le texte en niveaux de gris ; à l'échelle exacte il utilise le
        // lissage « sous-pixel » LCD, qui colorait les bords en bleu / orange)
        scale: (0.92 + 0.08 * k) * minuteBump * (1 - 0.9 * root.fly) * (1 - 0.16 * root.idleK) * 0.9999
        transformOrigin: Item.Center
        // au déverrouillage l'horloge vole vers la place de l'île (là où la pilule remonte), pas vers la pilule en mouvement
        transform: Translate { y: -(1 - clockGroup.k) * 90 * root.u + Math.min(1, root.fly) * (root.islCenterY - root.height / 2) }

        // ombre douce : copie floue du texte, légèrement décalée vers le bas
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
        // le chiffre : 40 tranches de texte, de l'opacité haute (0,52) à la basse (0,24)
        Item {
            id: face
            // dans une couche : Qt lisse alors le texte en niveaux de gris (hors couche il utilise le lissage « sous-pixel » LCD, dont les
            // franges bleues / orange sur les bords passaient pour des pixels) ; la couche est posée sur des pixels entiers, donc nette
            layer.enabled: true
            layer.smooth: true
            width: clockText.implicitWidth; height: clockText.implicitHeight
            x: Math.round((clockGroup.width - width) / 2)
            y: Math.round((clockGroup.height - height) / 2 - 8 * root.u)
            // avec les secondes : le bloc entier (les chiffres ne sont pas animés un à un)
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
            // #7 : à l'arrivée, les chiffres montent et apparaissent UN À UN (de gauche à droite)
            Repeater {
                model: root.sty.showSecondsFor(root.screenName) ? 0 : root.hhmm.length
                Item {
                    id: dg
                    required property int index
                    // position du chiffre = largeur des caractères qui le précèdent (même police, même chasse)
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
        // une minute de plus : l'horloge « respire » une fois
        Connections { target: root; function onHhmmChanged() { bump.restart(); } }
        SequentialAnimation {
            id: bump
            NumberAnimation { target: clockGroup; property: "minuteBump"; to: 0.975; duration: LockMotion.ms(140); easing.type: Easing.OutQuad }
            NumberAnimation { target: clockGroup; property: "minuteBump"; to: 1; duration: LockMotion.ms(520); easing.type: Easing.OutBack }
        }
    }

    // ═════════ La pilule de l'île (haut, centre) ═════════
    property bool red: false
    function flashRed() { red = true; redTimer.restart(); shake.restart(); }
    Timer { id: redTimer; interval: 900; onTriggered: root.red = false }

    // État de la YubiKey, en discret : « attend » = icône qui respire doucement ; « vérifie » = un peu plus vive ; pas de clé /
    // clé endormie = rien. Jamais de texte.
    readonly property string keyState: root.ctx.keyState
    readonly property bool keyWaiting: keyState === "touch" || keyState === "retry"
    readonly property bool keyVisible: keyState === "touch" || keyState === "retry"

    GlassCard {
        id: pill
        property real shakeX: 0
        property real busyScale: 1
        property real gulpScale: 1
        property real tick: 1          // petit « tac » à chaque caractère tapé
        readonly property int count: Math.min(root.ctx.buffer.length, 18)
        readonly property real dot: 8 * root.isl
        readonly property real gap: 14 * root.isl
        // La forme de l'île : compacte au repos (cadenas + YubiKey), elle s'étire quand on tape pour contenir les points
        // (un par caractère), comme l'île qui se déploie ; elle se referme quand la saisie est vidée.
        width: root.showTyping ? Math.max(224 * root.isl, count * gap + 96 * root.isl) : root.islW
        height: (root.showTyping ? root.islH * 1.18 : root.islH) + root.topExtra
        // coins de l'île au repos : 18 px (restCorner) ; capsule complète quand la saisie agrandit la pilule
        radius: root.showTyping ? (height - root.topExtra) / 2 : Math.min(18 * root.isl, (height - root.topExtra) / 2)
        // s'étire avec un léger rebond, se referme sans rebond (propre au déverrouillage)
        Behavior on width { NumberAnimation { duration: LockMotion.ms(root.showTyping ? 300 : 260); easing.type: root.showTyping ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.3 } }
        Behavior on height { NumberAnimation { duration: LockMotion.ms(root.showTyping ? 300 : 260); easing.type: root.showTyping ? Easing.OutBack : Easing.OutCubic; easing.overshoot: 1.3 } }
        glass: root.glass
        backdrop: bgRaw
        flatColor: "#000000"
        glassTint: Qt.rgba(0, 0, 0, 0.42)
        shadowStrength: root.showTyping ? 0.22 : 0.12      // ombre discrète : à la saisie la pilule restait entourée d'un gros halo noir
        anchors.horizontalCenter: parent.horizontalCenter
        // au bord haut l'île grandit vers le bas, au bord bas vers le haut
        y: root.islCenterY + (root.lockCenterY - root.islCenterY) * root.dropK - root.islH / 2 - root.topExtra - (root.islBottom ? height - root.islH : 0)
        opacity: Math.min(1, root.arrive * 5) * (1 - 0.3 * root.idleK)
        // repliée dans la capsule du bord au repos, pleine taille une fois déployée ; mise à l'échelle autour du centre de la
        // partie visible (la Bande a une partie cachée au-dessus du bord)
        transform: [
            Scale {
                origin.x: pill.width / 2
                origin.y: root.topExtra + (pill.height - root.topExtra) / 2
                xScale: pill.busyScale * pill.gulpScale * pill.tick * (root.restScale + (1 - root.restScale) * root.dropK) * (1 - 0.28 * root.idleK)
                yScale: xScale
            },
            Translate { x: pill.shakeX }
        ]

        // un caractère de plus ou de moins : la pilule fait un petit « tac »
        Connections {
            target: root.ctx
            function onBufferChanged() { if (root.ctx.buffer.length > 0) tickAnim.restart(); }
        }
        SequentialAnimation {
            id: tickAnim
            NumberAnimation { target: pill; property: "tick"; to: 1.07; duration: LockMotion.ms(70); easing.type: Easing.OutQuad }
            NumberAnimation { target: pill; property: "tick"; to: 1.0; duration: LockMotion.ms(220); easing.type: Easing.OutBack; easing.overshoot: 2 }
        }
        // respiration pendant la vérification du mot de passe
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
        // déverrouillage : quand l'horloge arrive, la pilule l'« avale » (petit gonflement)
        SequentialAnimation {
            id: gulp
            PauseAnimation { duration: LockMotion.ms(440) }
            NumberAnimation { target: pill; property: "gulpScale"; to: 1.14; duration: LockMotion.ms(120); easing.type: Easing.OutQuad }
            NumberAnimation { target: pill; property: "gulpScale"; to: 1.0; duration: LockMotion.ms(220); easing.type: Easing.OutBack; easing.overshoot: 1.6 }
        }

        // Contenu : seulement la partie visible de la pilule
        Item {
            id: body
            x: 0; y: root.topExtra
            width: pill.width; height: pill.height - root.topExtra
            // Repos : cadenas (rouge au refus) et, à côté, la YubiKey en discret : elle respire quand elle attend un toucher, disparaît
            // s'il n'y a pas de clé. Jamais de texte.
            Row {
                id: idleRow
                anchors.centerIn: parent
                spacing: 11 * root.isl
                opacity: root.showTyping ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: LockMotion.ms(160) } }
                MatIcon {
                    name: "lock"
                    width: 15 * root.isl; height: width
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.red ? root.pal.danger : root.cCream
                    opacity: root.ctx.busy ? 1 : 0.72
                    Behavior on color { ColorAnimation { duration: LockMotion.ms(200) } }
                }
                MatIcon {
                    name: "usb"
                    visible: opacity > 0.01
                    width: root.keyVisible ? 13 * root.isl : 0
                    height: 13 * root.isl
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.cCream
                    opacity: root.keyVisible ? 0.5 : 0
                    Behavior on opacity { NumberAnimation { duration: LockMotion.ms(300) } }
                    Behavior on width { NumberAnimation { duration: LockMotion.ms(260); easing.type: Easing.OutCubic } }
                }
            }

            // Saisie : cadenas · un point par caractère · YubiKey (discrète)
            Item {
                anchors.fill: parent
                opacity: root.showTyping ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: LockMotion.ms(180) } }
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
                            NumberAnimation on scale { id: pop; from: 0; to: 1; duration: LockMotion.ms(260); easing.type: Easing.OutBack; easing.overshoot: 2.2; running: false }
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
                    Behavior on opacity { NumberAnimation { duration: LockMotion.ms(300) } }
                }
            }
        }
    }

    // Ligne d'état sous la pilule : seulement quand il y a quelque chose à dire (au repos, rien : l'écran reste épuré)
    Text {
        id: note
        readonly property string msg: root.ctx.unlocking ? "" : (root.ctx.failed ? "Mot de passe incorrect"
            : (root.ctx.caps ? "Verr. Maj activé" : ""))
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.islBottom ? pill.y - height - 14 * root.u : pill.y + pill.height + 14 * root.u
        text: msg
        font.family: root.clockFont        // même police que l'horloge (harmonie)
        font.weight: root.sfFont ? Font.Semibold : Font.DemiBold
        font.pixelSize: Math.round(17 * root.u)
        color: root.ctx.failed ? root.pal.danger : Qt.rgba(root.tone.r, root.tone.g, root.tone.b, 0.78 + 0.2 * root.leg)
        opacity: msg.length > 0 ? root.shown : 0
        Behavior on opacity { NumberAnimation { duration: LockMotion.ms(220) } }
    }
}
