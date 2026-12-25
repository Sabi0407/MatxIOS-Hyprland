import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "Singletons"

// Un écran de verrouillage (une instance par écran). Disposition :
//   barre d'état (Wi-Fi · VPN · batterie) en haut, horloge qui défile, carte de connexion (avatar, champ, YubiKey),
//   carte média (Jellyfin, Spotify…) compacte au centre, sous la connexion.
// Style : Material (aplats tonals) ou verre liquide (verre dépoli réel), selon le réglage de l'île.
Rectangle {
    id: root
    required property var ctx
    required property var pal
    required property var st
    required property var sty
    property string screenName: ""
    /** Aperçu dans Réglages (jamais en vraie session) : pas de focus clavier, fond choisi par l'appelant. */
    property bool preview: false
    property url wallSource: "file://" + Quickshell.env("HOME") + "/.cache/hyprlock/current-wallpaper"

    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"
    readonly property string home: Quickshell.env("HOME")
    readonly property string userName: {
        var u = Quickshell.env("USER") || "";
        return u.length ? u.charAt(0).toUpperCase() + u.slice(1) : "";
    }
    /** Material : police Android (Roboto Flex) ; verre liquide : police de l'île. */
    readonly property string fontFamily: sty.fontChoice === "auto" ? (sty.material ? sty.androidFont : "Adwaita Sans") : sty.uiFont
    /** Même police que la disposition Minimal pour l'horloge et la date (harmonie entre les deux dispositions). */
    readonly property string clockFam: sty.uiFont
    // Géométrie de l'île (mêmes formules que la disposition Minimal) : la barre d'état se pose là où est l'île, à sa hauteur ; avec la
    // Bande minimale elle est collée au bord, coins hauts droits (le haut de la capsule dépasse de l'écran, comme l'encoche de l'île).
    readonly property real isl: Math.max(0.5, height / 1080 * sty.scaleFor(screenName))
    readonly property real barVisH: 38 * isl
    readonly property bool barFlatTop: sty.strip && sty.islandEdge !== "bottom"
    readonly property real barTopExtra: barFlatTop ? barVisH * 0.5 : 0
    readonly property real barY: barFlatTop ? -barTopExtra : 8 * sty.gapFor(screenName) * isl
    readonly property var fr: Qt.locale("fr_FR")
    readonly property bool glass: sty.glass
    // échelle d'interface (1 = écran 1080p)
    readonly property real u: Math.max(0.62, Math.min(1.3, Math.min(width / 1920, height / 1080)))

    // Palette : accent et teinte voisine (même source que l'île : matugen / pywal via hyprlock-colors.conf)
    readonly property color cText: pal.text
    readonly property color cSub: Qt.rgba(pal.text.r, pal.text.g, pal.text.b, 0.62)
    readonly property color cAcc: pal.accent
    readonly property color cAcc2: Qt.hsla((pal.accent.hslHue + 0.11) % 1, Math.min(1, pal.accent.hslSaturation + 0.05),
                                           Math.min(0.84, pal.accent.hslLightness + 0.02), 1)
    readonly property color cardFlat: Qt.tint(Qt.rgba(pal.surface.r, pal.surface.g, pal.surface.b, 1), Qt.rgba(pal.text.r, pal.text.g, pal.text.b, 0.06))
    /** Carte de connexion : teintée par l'accent de la palette (au lieu du gris très sombre) ; en verre liquide, voile translucide de l'accent. */
    readonly property color loginFlat: Qt.tint(Qt.rgba(pal.surface.r, pal.surface.g, pal.surface.b, 1), Qt.rgba(pal.accent.r, pal.accent.g, pal.accent.b, 0.30))
    readonly property color loginGlassTint: Qt.rgba(pal.accent.r, pal.accent.g, pal.accent.b, 0.17)
    /** La palette vient de pywal / matugen, donc de chaque fond d'écran : un accent sombre ou terne rendait les chiffres illisibles sur certains fonds.
     *  Les chiffres gardent la teinte de la palette mais jamais sous 74 % de luminosité. */
    function clockLight(c) { return Qt.hsla(c.hslHue, Math.min(0.92, c.hslSaturation), Math.max(0.74, c.hslLightness), 1); }
    readonly property color fieldFill: glass ? Qt.rgba(0, 0, 0, 0.26) : Qt.rgba(pal.text.r, pal.text.g, pal.text.b, 0.10)

    color: pal.bg
    // Sortie (déverrouillage) : les blocs repartent en cascade (Reveal.leaving), le fond redevient net (même image que le
    // bureau, donc aucun saut), puis l'écran s'efface.
    Connections {
        target: root.ctx
        function onUnlockingChanged() {
            if (root.ctx.unlocking) { bgOut.start(); finalFade.start(); }
        }
    }
    NumberAnimation { id: bgOut; target: bgFx; property: "k"; to: 0; duration: LockMotion.ms(560); easing.type: Easing.InOutCubic }
    SequentialAnimation {
        id: finalFade
        // le vol vers l'île dure jusqu'à ~620 ms : le fondu final attend l'arrivée des blocs
        PauseAnimation { duration: LockMotion.ms(620) }
        NumberAnimation { target: root; property: "opacity"; to: 0; duration: LockMotion.ms(160); easing.type: Easing.InQuad }
    }

    SystemClock { id: clock; precision: SystemClock.Seconds }

    // ── Fond : capture du bureau prise juste avant le verrouillage (sinon le fond d'écran) ──
    Item {
        id: bgRaw
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Image {
            id: wall
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            cache: false
            visible: shot.status !== Image.Ready
            source: root.wallSource
        }
        Image {
            id: shot
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            cache: false
            visible: status === Image.Ready
            source: root.preview ? "" : "file://" + root.runtime + "/qs-lock/shot-" + root.screenName + ".png"
        }
    }
    MultiEffect {
        id: bgFx
        property real k: 0
        anchors.fill: parent
        source: bgRaw
        visible: shot.status === Image.Ready || wall.status === Image.Ready
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 64
        blur: (root.glass ? 0.5 : 1.0) * k
        brightness: (root.glass ? -0.04 : -0.08) * k
        saturation: (root.glass ? 0.18 : -0.05) * k
        scale: 1 + 0.035 * k
        // Au verrouillage : on part du bureau net (capture identique), qui se floute et s'assombrit.
        NumberAnimation on k { from: 0; to: 1; duration: LockMotion.ms(1100); easing.type: Easing.OutCubic }
    }
    Rectangle {
        anchors.fill: parent
        opacity: bgFx.k
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#70000000" }
            GradientStop { position: 0.38; color: "#14000000" }
            GradientStop { position: 0.72; color: "#1c000000" }
            GradientStop { position: 1.0; color: "#92000000" }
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
        Keys.onPressed: event => { root.ctx.poke(); if (event.key === Qt.Key_CapsLock) capsTimer.restart(); }
        Component.onCompleted: if (!root.preview) forceActiveFocus()
    }
    Timer { id: capsTimer; interval: 80; onTriggered: root.ctx.checkCaps() }
    Connections {
        target: root.ctx
        function onBusyChanged() { if (!root.ctx.busy) input.forceActiveFocus(); }
        function onFailsChanged() { shake.restart(); }
    }
    MouseArea { anchors.fill: parent; z: -1; hoverEnabled: true; onPositionChanged: root.ctx.poke(); onPressed: input.forceActiveFocus() }

    // ═════════ Barre d'état (haut) ═════════
    Reveal {
        delay: 520; fromY: -34; leaving: root.ctx.unlocking; flyUp: true; targetY: root.sty.restCenterY(root.height, root.screenName); leaveDelay: 150
        anchors.horizontalCenter: parent.horizontalCenter
        y: root.barY
        width: bar.width; height: bar.height
        GlassCard {
            id: bar
            glass: root.glass; backdrop: bgRaw; radius: root.barVisH / 2; flatColor: root.cardFlat; shadowStrength: 0.6
            height: root.barVisH + root.barTopExtra
            width: barRow.implicitWidth + 44 * root.u
            Row {
                id: barRow
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.barTopExtra + (root.barVisH - height) / 2
                spacing: 14 * root.u

                // Wi-Fi / Ethernet
                Row {
                    spacing: 8 * root.u
                    anchors.verticalCenter: parent.verticalCenter
                    // Material : icône Material Design ; verre liquide : barres de signal
                    MatIcon {
                        visible: !root.glass
                        width: 22 * root.u; height: width
                        anchors.verticalCenter: parent.verticalCenter
                        name: !root.st.loaded ? "wifi" : (root.st.wifi === "" && !root.st.eth) ? "wifi-off" : (root.st.signal >= 55 || root.st.wifi === "") ? "wifi" : "wifi-2"
                        color: root.st.wifi !== "" || root.st.eth || !root.st.loaded ? root.cText : root.cSub
                    }
                    Item {
                        width: 20 * root.u; height: 16 * root.u
                        anchors.verticalCenter: parent.verticalCenter
                        visible: root.glass && root.st.wifi !== ""
                        Repeater {
                            model: 4
                            Rectangle {
                                width: 3.4 * root.u; radius: width / 2
                                height: (4 + index * 3.6) * root.u
                                x: index * 5.4 * root.u; y: parent.height - height
                                color: root.st.signal >= (index + 1) * 22 ? root.cText : Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.28)
                            }
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.st.wifi !== "" ? root.st.wifi : (root.st.eth ? "Ethernet" : (root.st.loaded ? "Hors ligne" : ""))
                        color: root.st.wifi !== "" || root.st.eth ? root.cText : root.cSub
                        font.family: root.fontFamily; font.pixelSize: 15 * root.u; font.weight: Font.Medium
                    }
                }

                // VPN actif (ProtonVPN ou VPN maison)
                Rectangle { width: 1; height: 18 * root.u; color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.2); anchors.verticalCenter: parent.verticalCenter; visible: vpnRow.visible }
                Row {
                    id: vpnRow
                    spacing: 8 * root.u
                    visible: root.st.vpn !== "" || root.st.home
                    anchors.verticalCenter: parent.verticalCenter
                    MatIcon {
                        visible: !root.glass
                        width: 20 * root.u; height: width
                        anchors.verticalCenter: parent.verticalCenter
                        name: "shield"; color: root.cAcc
                    }
                    Item {
                        visible: root.glass
                        width: 14 * root.u; height: 14 * root.u
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle {
                            id: vpnRing
                            anchors.centerIn: parent; width: 8 * root.u; height: width; radius: width / 2; color: "transparent"
                            border.width: 1.5; border.color: root.cAcc; opacity: 0
                            ParallelAnimation {
                                running: vpnRow.visible && root.glass; loops: Animation.Infinite
                                NumberAnimation { target: vpnRing; property: "scale"; from: 1; to: 2.2; duration: LockMotion.loop(1800); easing.type: Easing.OutCubic }
                                NumberAnimation { target: vpnRing; property: "opacity"; from: 0.8; to: 0; duration: LockMotion.loop(1800) }
                            }
                        }
                        Rectangle { anchors.centerIn: parent; width: 8 * root.u; height: width; radius: width / 2; color: root.cAcc }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: (root.st.vpn !== "" ? "VPN · " + root.st.vpn : "") + (root.st.vpn !== "" && root.st.home ? "  ·  " : "") + (root.st.home ? "Maison" : "")
                        color: root.cText
                        font.family: root.fontFamily; font.pixelSize: 15 * root.u; font.weight: Font.Medium
                    }
                }

                // Batterie
                Rectangle { width: 1; height: 18 * root.u; color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.2); anchors.verticalCenter: parent.verticalCenter; visible: batRow.visible }
                Row {
                    id: batRow
                    spacing: 8 * root.u
                    visible: root.st.hasBattery
                    anchors.verticalCenter: parent.verticalCenter
                    readonly property bool low: root.st.batPct <= 20 && !root.st.charging
                    Item {
                        width: 27 * root.u; height: 13 * root.u
                        anchors.verticalCenter: parent.verticalCenter
                        Rectangle {
                            id: batBody
                            width: 24 * root.u; height: parent.height; radius: 3.5 * root.u
                            color: "transparent"; border.width: 1.5; border.color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.7)
                            Rectangle {
                                x: 2.5; y: 2.5; height: parent.height - 5; radius: 1.5 * root.u
                                width: Math.max(2, (parent.width - 5) * root.st.batPct / 100)
                                color: batRow.low ? "#ff4757" : (root.st.charging ? root.cAcc : root.cText)
                            }
                        }
                        Rectangle { x: batBody.width + 1; anchors.verticalCenter: batBody.verticalCenter; width: 2 * root.u; height: 5 * root.u; radius: 1; color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.7) }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.st.batPct + " %"
                        color: batRow.low ? "#ff4757" : root.cText
                        font.family: root.fontFamily; font.pixelSize: 15 * root.u; font.weight: Font.Medium
                    }
                }
            }
        }
    }

    // ═════════ Horloge et date ═════════
    Reveal {
        delay: 260; fromY: 42; fromScale: 0.93; duration: 1000; curve: Easing.OutQuint; leaving: root.ctx.unlocking; flyUp: true; targetY: root.sty.restCenterY(root.height, root.screenName); leaveDelay: 90
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.115
        width: clockCol.width; height: clockCol.height
        Column {
            id: clockCol
            spacing: 14 * root.u
            RollingClock {
                id: clk
                anchors.horizontalCenter: parent.horizontalCenter
                // ombre portée douce : sur un fond moyen ou clair (ex. le fond du mode cours) les chiffres clairs restent lisibles
                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#000000"
                    shadowOpacity: 0.55
                    shadowBlur: 0.7
                    shadowVerticalOffset: 5 * root.u
                    shadowHorizontalOffset: 0
                }
                now: clock.date
                pxSize: Math.round(176 * root.u)
                family: root.clockFam
                c1: root.clockLight(root.cAcc)
                c2: root.clockLight(root.glass ? root.cAcc2 : Qt.tint(root.cAcc, Qt.rgba(root.cAcc2.r, root.cAcc2.g, root.cAcc2.b, 0.35)))
                glow: root.glass
                seconds: root.sty.showSecondsFor(root.screenName)
            }
            Text {
                id: dateText
                anchors.horizontalCenter: parent.horizontalCenter
                text: {
                    var s = clock.date.toLocaleDateString(root.fr, "dddd d MMMM");
                    return s.charAt(0).toUpperCase() + s.slice(1);
                }
                color: root.cSub
                font.family: root.clockFam; font.pixelSize: 20 * root.u; font.weight: Font.Medium
                font.letterSpacing: 1.2
            }
        }
    }

    // ═════════ Carte de connexion ═════════
    Reveal {
        delay: 460; fromY: 58; fromScale: 0.93; duration: 900; curve: Easing.OutBack; overshoot: 0.8; leaving: root.ctx.unlocking; flyUp: true; targetY: root.sty.restCenterY(root.height, root.screenName); leaveDelay: 40
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height * 0.435
        width: login.width; height: login.height
        GlassCard {
            id: login
            bare: true
            glass: root.glass; backdrop: bgRaw; radius: 36 * root.u; flatColor: root.loginFlat; glassTint: root.loginGlassTint
            width: 420 * root.u
            height: col.implicitHeight + 64 * root.u
            Column {
                id: col
                anchors.centerIn: parent
                width: parent.width - 64 * root.u
                spacing: 16 * root.u

                // Avatar : anneau qui respire tant que la YubiKey attend un toucher
                Item {
                    id: avatar
                    width: 104 * root.u; height: width
                    anchors.horizontalCenter: parent.horizontalCenter
                    readonly property bool waiting: (root.ctx.keyState === "touch" || root.ctx.keyState === "retry") && !root.ctx.unlocking
                    property real pop: 0
                    scale: (0.55 + 0.45 * pop) * (root.ctx.unlocking ? 1.12 : 1.0)
                    opacity: Math.min(1, pop * 1.6)
                    Behavior on scale { enabled: avatar.pop >= 1; NumberAnimation { duration: LockMotion.ms(280); easing.type: Easing.OutBack } }
                    SequentialAnimation on pop { running: true; PauseAnimation { duration: LockMotion.ms(760) } NumberAnimation { from: 0; to: 1; duration: LockMotion.ms(700); easing.type: Easing.OutBack; easing.overshoot: 1.6 } }
                    // anneau de réussite : une onde qui part de l'avatar
                    Rectangle {
                        id: okRing
                        anchors.centerIn: parent
                        width: avatar.width; height: width; radius: width / 2
                        color: "transparent"; border.width: 3; border.color: root.cAcc; opacity: 0
                        ParallelAnimation {
                            running: root.ctx.unlocking
                            NumberAnimation { target: okRing; property: "scale"; from: 1.0; to: 2.4; duration: LockMotion.ms(600); easing.type: Easing.OutCubic }
                            NumberAnimation { target: okRing; property: "opacity"; from: 0.85; to: 0; duration: LockMotion.ms(600) }
                        }
                    }
                    // (plus d'anneau qui pulse autour de la photo quand la YubiKey attend : l'état est dans la ligne sous le champ)
                    Item {
                        id: face
                        anchors.fill: parent
                        layer.enabled: true
                        Image {
                            id: img
                            anchors.fill: parent
                            source: "file://" + root.home + "/.cache/hyprlock/avatar-widget/current-rounded.png"
                            cache: false; smooth: true; mipmap: true
                            visible: status === Image.Ready
                        }
                        Rectangle {
                            anchors.fill: parent; radius: width / 2; visible: img.status !== Image.Ready
                            color: Qt.rgba(root.cAcc.r, root.cAcc.g, root.cAcc.b, 0.22)
                            Text { anchors.centerIn: parent; text: root.userName.charAt(0); color: root.cAcc
                                   font.family: root.fontFamily; font.pixelSize: 44 * root.u; font.bold: true }
                        }
                    }
                    Rectangle {
                        anchors.fill: parent; radius: width / 2; color: "transparent"
                        border.width: 3.5 * root.u
                        border.color: root.ctx.failed ? "#ff4757" : root.cAcc
                        Behavior on border.color { ColorAnimation { duration: LockMotion.ms(220) } }
                    }
                }

                // Accueil
                Column {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 2 * root.u
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: {
                            var mins = Math.floor((clock.date.getTime() - root.ctx.startMs) / 60000);
                            if (mins >= 5) return mins >= 60 ? "Absent depuis " + Math.floor(mins / 60) + " h " + ("0" + (mins % 60)).slice(-2) : "Absent depuis " + mins + " min";
                            var h = clock.date.getHours();
                            return h < 5 ? "Bonne nuit" : h < 12 ? "Bonjour" : h < 18 ? "Bon après-midi" : "Bonsoir";
                        }
                        color: root.cSub
                        font.family: root.fontFamily; font.pixelSize: 15 * root.u
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: root.userName
                        color: root.cText
                        font.family: root.fontFamily; font.pixelSize: 28 * root.u; font.bold: true
                    }
                }

                // Champ
                Item {
                    id: fieldBox
                    width: parent.width; height: 52 * root.u
                    transform: Translate { id: shk }
                    SequentialAnimation {
                        id: shake
                        NumberAnimation { target: shk; property: "x"; to: -14; duration: LockMotion.ms(45) }
                        NumberAnimation { target: shk; property: "x"; to: 14; duration: LockMotion.ms(75) }
                        NumberAnimation { target: shk; property: "x"; to: -9; duration: LockMotion.ms(65) }
                        NumberAnimation { target: shk; property: "x"; to: 9; duration: LockMotion.ms(65) }
                        NumberAnimation { target: shk; property: "x"; to: 0; duration: LockMotion.ms(45) }
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: root.glass ? height / 2 : 16 * root.u
                        color: root.fieldFill
                        border.width: root.glass ? 1.5 : 2
                        border.color: root.ctx.failed ? "#ff4757"
                                    : root.ctx.caps ? "#ffa502"
                                    : (root.ctx.busy || root.ctx.buffer.length > 0) ? root.cAcc
                                    : Qt.rgba(root.cText.r, root.cText.g, root.cText.b, root.glass ? 0.18 : 0.12)
                        Behavior on border.color { ColorAnimation { duration: LockMotion.ms(200) } }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 22 * root.u
                        visible: root.ctx.buffer.length === 0
                        text: "Mot de passe"
                        color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.45)
                        font.family: root.fontFamily; font.pixelSize: 16 * root.u
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left; anchors.leftMargin: 22 * root.u
                        spacing: 6 * root.u
                        Repeater {
                            model: Math.min(root.ctx.buffer.length, 18)
                            Rectangle {
                                width: 10 * root.u; height: width; radius: width / 2
                                color: root.cText
                                scale: 0
                                Component.onCompleted: scale = 1
                                Behavior on scale { NumberAnimation { duration: LockMotion.ms(130); easing.type: Easing.OutBack } }
                            }
                        }
                    }
                    // Bouton valider (flèche) / attente
                    Rectangle {
                        id: go
                        width: 38 * root.u; height: width; radius: width / 2
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.right: parent.right; anchors.rightMargin: 7 * root.u
                        readonly property bool armed: root.ctx.buffer.length > 0 || root.ctx.busy
                        color: armed ? root.cAcc : Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.10)
                        Behavior on color { ColorAnimation { duration: LockMotion.ms(180) } }
                        scale: goMa.pressed ? 0.92 : 1
                        Behavior on scale { NumberAnimation { duration: LockMotion.ms(90) } }
                        MatIcon {
                            anchors.centerIn: parent
                            width: 24 * root.u; height: width
                            rotation: 90
                            visible: !root.ctx.busy
                            name: "arrow-up"
                            color: go.armed ? root.pal.bg : root.cSub
                        }
                        Canvas {
                            id: goCv
                            anchors.fill: parent
                            visible: root.ctx.busy
                            renderTarget: Canvas.FramebufferObject
                            property color ink: root.pal.bg
                            onInkChanged: requestPaint()
                            onWidthChanged: requestPaint()
                            RotationAnimator on rotation { running: root.ctx.busy; loops: Animation.Infinite; from: 0; to: 360; duration: LockMotion.loop(900) }
                            onPaint: {
                                var c = getContext("2d"); c.reset();
                                c.strokeStyle = ink; c.lineWidth = 2.6; c.lineCap = "round";
                                c.beginPath(); c.arc(width / 2, height / 2, width * 0.2, 0, Math.PI * 1.5); c.stroke();
                            }
                        }
                        MouseArea { id: goMa; anchors.fill: parent; onClicked: root.ctx.submit() }
                    }
                }

                // État : YubiKey, Maj, refus
                Row {
                    id: statusRow
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 10 * root.u
                    height: 24 * root.u
                    readonly property string msg: {
                        if (root.ctx.unlocking) return "Déverrouillé";
                        if (root.ctx.busy) return "Vérification…";
                        if (root.ctx.failed) return root.ctx.fails + (root.ctx.fails > 1 ? " échecs" : " échec");
                        if (root.ctx.caps) return "Verr. Maj activé";
                        var k = root.ctx.keyState;
                        if (k === "touch" || k === "retry") return "Touche ta YubiKey";
                        if (k === "sleep") return "Clé en veille · Entrée pour la réveiller";
                        if (k === "absent") return "YubiKey absente · tape ton code";
                        return "";
                    }
                    readonly property color tone: root.ctx.failed ? "#ff4757" : root.ctx.caps ? "#ffa502" : root.cAcc
                    // pastille de la clé : icône Material « usb » (Material) ou point (verre liquide)
                    Item {
                        id: keyDot
                        width: 22 * root.u; height: width
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !root.ctx.failed && !root.ctx.caps && !root.ctx.busy && !root.ctx.unlocking && root.ctx.keyState !== "idle" && root.ctx.keyState !== "checking"
                        Rectangle {
                            id: keyRing
                            anchors.centerIn: parent; width: 10 * root.u; height: width; radius: width / 2; color: "transparent"
                            border.width: 1.5; border.color: root.cAcc; opacity: 0
                            ParallelAnimation {
                                running: avatar.waiting; loops: Animation.Infinite
                                NumberAnimation { target: keyRing; property: "scale"; from: 1; to: root.glass ? 2.1 : 2.6; duration: LockMotion.loop(1500); easing.type: Easing.OutCubic }
                                NumberAnimation { target: keyRing; property: "opacity"; from: 0.9; to: 0; duration: LockMotion.loop(1500) }
                            }
                        }
                        MatIcon {
                            visible: !root.glass
                            anchors.centerIn: parent
                            width: 18 * root.u; height: width
                            name: "usb"
                            color: avatar.waiting ? root.cAcc : Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.45)
                        }
                        Rectangle {
                            visible: root.glass
                            anchors.centerIn: parent; width: 10 * root.u; height: width; radius: width / 2
                            color: avatar.waiting ? root.cAcc : "transparent"
                            border.width: avatar.waiting ? 0 : 1.5
                            border.color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.4)
                        }
                    }
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: statusRow.msg
                        color: statusRow.tone
                        font.family: root.fontFamily; font.pixelSize: 15 * root.u; font.weight: Font.Medium
                        opacity: text.length > 0 ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: LockMotion.ms(160) } }
                    }
                }
            }
        }
    }

    // ═════════ Média / Jellyfin (centre, sous la carte de connexion) ═════════
    Reveal {
        delay: 820; fromY: 44; fromScale: 0.94; duration: 800; curve: Easing.OutBack; overshoot: 0.7; leaving: root.ctx.unlocking; flyUp: true; targetY: root.sty.restCenterY(root.height, root.screenName); leaveDelay: 0
        visible: root.st.hasMedia
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.min(parent.height - height - 20 * root.u, Math.max(parent.height * 0.435 + login.height + 44 * root.u, parent.height - height - 48 * root.u))
        width: media.width; height: media.height
        GlassCard {
            id: media
            glass: root.glass; backdrop: bgRaw; radius: 28 * root.u; flatColor: root.cardFlat
            width: 336 * root.u
            height: 104 * root.u
            Row {
                anchors.fill: parent
                anchors.margins: 12 * root.u
                spacing: 13 * root.u
                Item {
                    width: parent.height; height: width
                    Rectangle {
                        id: coverBox
                        visible: !root.st.isSpotify
                        anchors.fill: parent; radius: 18 * root.u
                        color: Qt.rgba(root.cAcc.r, root.cAcc.g, root.cAcc.b, 0.20)
                        layer.enabled: true
                        MatIcon { anchors.centerIn: parent; width: 38 * root.u; height: width; name: "music"; color: root.cAcc; visible: cover.status !== Image.Ready }
                        Image {
                            id: cover
                            anchors.fill: parent
                            source: root.st.mArt
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true; cache: false
                            visible: status === Image.Ready
                            layer.enabled: true
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: coverMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                        }
                    }
                    Item { id: coverMask; anchors.fill: parent; visible: false; layer.enabled: true; Rectangle { anchors.fill: parent; radius: 18 * root.u } }

                    // Spotify : disque vinyle (étiquette = pochette) qui tourne pendant la lecture, avec le bras de lecture
                    Item {
                        id: vinyl
                        visible: root.st.isSpotify
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width * 0.92
                        height: width
                        Item {
                            id: disc
                            anchors.fill: parent
                            NumberAnimation on rotation { from: 0; to: 360; duration: LockMotion.loop(5200); loops: Animation.Infinite; running: vinyl.visible; paused: !root.st.mPlaying }
                            Rectangle { anchors.fill: parent; radius: width / 2; color: "#101010"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16) }
                            Repeater {
                                model: [0.90, 0.80, 0.70, 0.60]
                                Rectangle {
                                    required property real modelData
                                    anchors.centerIn: parent
                                    width: parent.width * modelData; height: width; radius: width / 2
                                    color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.07)
                                }
                            }
                            ClippingRectangle {
                                anchors.centerIn: parent
                                width: parent.width * 0.46; height: width; radius: width / 2
                                color: root.cAcc
                                Image {
                                    anchors.fill: parent
                                    source: root.st.mArt
                                    fillMode: Image.PreserveAspectCrop
                                    asynchronous: true; cache: false
                                    visible: status === Image.Ready
                                }
                            }
                            Rectangle { anchors.centerIn: parent; width: parent.width * 0.07; height: width; radius: width / 2; color: "#262626"; border.width: 1; border.color: "#80000000" }
                        }
                        // reflet fixe (ne tourne pas)
                        Rectangle {
                            anchors.fill: parent; radius: width / 2; color: "transparent"
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.10) }
                                GradientStop { position: 0.45; color: "transparent" }
                                GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.04) }
                            }
                        }
                    }
                    // Bras de lecture : pivot en haut à droite ; posé sur le disque en lecture, relevé en pause
                    Item {
                        id: tonearm
                        visible: root.st.isSpotify
                        readonly property real pivotX: parent.width * 0.98
                        readonly property real pivotY: parent.height * 0.08
                        Item {
                            width: parent.parent.width * 0.62; height: 4 * root.u
                            x: tonearm.pivotX - width; y: tonearm.pivotY - height / 2
                            transformOrigin: Item.Right
                            rotation: root.st.mPlaying ? -20 : -86
                            Behavior on rotation { NumberAnimation { duration: LockMotion.ms(700); easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
                            Rectangle { anchors.fill: parent; radius: height / 2; color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.82) }
                            Rectangle { x: -3 * root.u; anchors.verticalCenter: parent.verticalCenter; width: 12 * root.u; height: 9 * root.u; radius: 2.5 * root.u; color: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.95) }
                        }
                        Rectangle { x: tonearm.pivotX - width / 2; y: tonearm.pivotY - height / 2; width: 11 * root.u; height: width; radius: width / 2; color: root.cAcc }
                    }
                }
                Column {
                    width: parent.width - parent.height - parent.spacing
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 3 * root.u
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: root.st.mTitle; color: root.cText
                        font.family: root.fontFamily; font.pixelSize: 16 * root.u; font.bold: true
                    }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: root.st.mArtist; color: root.cSub
                        font.family: root.fontFamily; font.pixelSize: 13 * root.u
                        visible: text.length > 0
                    }
                    // Material : curseur ondulé ; verre liquide : barre droite (seulement si la durée est connue)
                    WavyBar {
                        visible: !root.glass
                        width: parent.width; height: 12 * root.u
                        progress: root.st.mProgress
                        playing: root.st.mPlaying
                        color: root.cAcc
                        trackColor: Qt.rgba(root.cText.r, root.cText.g, root.cText.b, 0.2)
                        u: root.u
                    }
                    Item { width: 1; height: 3 * root.u; visible: root.glass && root.st.mProgress >= 0 }
                    Rectangle {
                        visible: root.glass && root.st.mProgress >= 0
                        width: parent.width; height: 6 * root.u; radius: height / 2
                        color: Qt.rgba(1, 1, 1, 0.16)
                        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                        Rectangle {
                            height: parent.height; radius: parent.radius; color: root.cAcc
                            width: parent.width * Math.max(0, root.st.mProgress)
                            Behavior on width { NumberAnimation { duration: 900; easing.type: Easing.Linear } }
                            Rectangle { anchors.fill: parent; radius: parent.radius
                                gradient: Gradient { GradientStop { position: 0; color: "#66ffffff" } GradientStop { position: 0.6; color: "#00ffffff" } } }
                        }
                    }
                    Item { width: 1; height: 2 * root.u }
                    Row {
                        spacing: 10 * root.u
                        MediaBtn { kind: "prev"; color: root.cText; width: 28 * root.u; height: width; enabledBtn: root.st.player ? root.st.player.canGoPrevious : root.st.demo; onClicked: root.st.mediaPrev() }
                        MediaBtn { kind: root.st.mPlaying ? "pause" : "play"; tonal: true; color: root.pal.bg; bgColor: root.cAcc; width: 32 * root.u; height: width; enabledBtn: root.st.player ? root.st.player.canTogglePlaying : root.st.demo; onClicked: root.st.mediaToggle() }
                        MediaBtn { kind: "next"; color: root.cText; width: 28 * root.u; height: width; enabledBtn: root.st.player ? root.st.player.canGoNext : root.st.demo; onClicked: root.st.mediaNext() }
                    }
                }
            }
        }
    }
}
