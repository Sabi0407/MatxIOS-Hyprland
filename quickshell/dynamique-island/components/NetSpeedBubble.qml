import QtQuick
import "../Singletons"

/**
 * Débit Internet permanent (coin haut droit) : « ↓ 1,2 Mo/s  ↑ 45 Ko/s »,
 * cadenas vert quand un VPN est actif. Largeur des valeurs réservée (chiffres
 * tabulaires) pour que la capsule ne bouge pas à chaque seconde.
 * Au survol, elle s'ouvre vers le bas :
 *   - les deux VPN (Home VPN, ProtonVPN) : clic = activer / couper ;
 *   - le pays ProtonVPN : clic = s'y connecter.
 * La carte dépliée est élargie (292 px) avec des sections étiquetées et des
 * boutons pleine largeur, pour rester lisible.
 * (Les services du homelab hors ligne n'y sont plus affichés, à la demande :
 *  voir Réglages › Homelab.)
 */
Capsule {
    id: nb

    // HoverHandler (passif) et non MouseArea : il reste « survolé » au-dessus
    // des boutons VPN, sinon la bulle se refermait/rouvrait en boucle.
    readonly property bool open: hoverH.hovered
    /** Une fenêtre passe sous la bulle : elle ne capte plus que la bande libre au-dessus de la fenêtre (coverStrip, en px) ;
     *  survol de cette bande = la capsule apparaît et la carte VPN s'ouvre (alors elle capte tout, le temps du survol) ; plus bas, tout va à la fenêtre (boutons d'extensions, menu). */
    property bool covered: false
    property real coverStrip: 0
    readonly property real inputH: covered && !open ? Math.min(height, coverStrip) : height
    /** Île repliée (masquage automatique) alors que le débit reste affiché : version discrète mais lisible (un peu plus petite et estompée). Au survol, taille normale. */
    property bool calm: false

    // ── Mode discret : un point coloré au repos ; les chiffres seulement si le trafic est notable (pendant 3 s après) ou au survol.
    readonly property real busyDown: 512 * 1024      // 500 Ko/s
    readonly property real busyUp: 256 * 1024        // 250 Ko/s
    readonly property bool busyNow: NetSpeed.down > busyDown || NetSpeed.up > busyUp
    onBusyNowChanged: if (busyNow) holdTimer.restart()
    Timer { id: holdTimer; interval: 3000 }
    // Discret : rien au repos (pas de point). La capsule reste visible quand le trafic est notable, au survol, ou si Proton VPN a un problème (liseré orange / rouge).
    // Visible en permanence (le mode « point » a été abandonné).
    readonly property bool dotMode: false
    // Capsule sans cadre ni fond en mode point ; elle revient entière dès qu'il y a du trafic ou au survol.
    bare: dotMode
    // Repli : capsule plus petite et un peu translucide (toujours lisible) ; au survol, taille normale et carte VPN.
    // Pas d'état intermédiaire : visible normalement. L'option « Masquer le débit » (Flags.netAutoHide) le fait se replier avec l'île.
    // Au survol seulement : invisible au repos (0.02 garde l'élément « visible » pour que le survol le réveille) ; la capsule
    // reste visible si Proton VPN a un problème (liseré orange / rouge).
    /** Dynamic V2 : toujours visible (le réglage « au survol seulement » est ignoré). */
    property bool forceVisible: false
    opacity: shown ? (covered ? (hoverH.hovered ? 1 : 0.02) : (Flags.netHoverOnly && !forceVisible && !open && !ringOn) ? 0.02 : 1) : 0
    scale: 1
    transformOrigin: Item.TopRight
    Behavior on scale { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
    readonly property real pad: 14 * s
    width: Math.round(open ? Math.max(row.implicitWidth + 18 * s, 292 * s) : row.implicitWidth + 18 * s)
    // Zone du débit : plus haute à l'ouverture pour que la ligne ne colle pas au bord haut.
    property real headH: open ? baseH + 12 * s : baseH
    Behavior on headH { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    height: open ? headH + panel.implicitHeight + pad + 4 * s : baseH
    Behavior on width { NumberAnimation { duration: Ui.material ? Motion.medium2 : (Ui.liquid ? Motion.medium1 : Motion.fast); easing.type: Ui.material ? Easing.BezierSpline : (Ui.liquid && Motion.springs ? Easing.OutBack : Motion.easeStandard); easing.bezierCurve: Motion.curveEmphasized; easing.overshoot: 0.9 } }
    Behavior on height { NumberAnimation { duration: Ui.material ? Motion.medium2 : (Ui.liquid ? Motion.medium1 : Motion.fast); easing.type: Ui.material ? Easing.BezierSpline : (Ui.liquid && Motion.springs ? Easing.OutBack : Motion.easeStandard); easing.bezierCurve: Motion.curveEmphasized; easing.overshoot: 0.9 } }

    HoverHandler { id: hoverH; enabled: nb.shown }

    // Liseré d'état, seulement quand ça se passe mal : ProtonVPN voulu mais
    // pas connecté (orange), ou Kill Switch actif sans tunnel = Internet
    // bloqué (rouge). Rien quand tout va bien ou pendant une bascule.
    readonly property color stateRing: Vpn.protonToggling || Vpn.protonConnected || !Flags.protonWanted ? Qt.rgba(0, 0, 0, 0)
        : Vpn.killSwitch ? Qt.alpha(Theme.stateBad, 0.9)
        : Qt.alpha(Theme.onGlow, 0.85)
    readonly property bool nsOn: Vpn.netshield !== "off"
    readonly property bool ringOn: stateRing.a > 0
    // La carte dépliée prend des coins de surface (la bulle repliée reste une pilule).
    radius: open ? Math.round(20 * s) : (strip ? baseH / 2 : 13 * s)
    Behavior on radius { NumberAnimation { duration: Ui.material ? Motion.medium2 : (Ui.liquid ? Motion.medium1 : Motion.fast); easing.type: Ui.material ? Easing.BezierSpline : (Ui.liquid && Motion.springs ? Easing.OutBack : Motion.easeStandard); easing.bezierCurve: Motion.curveEmphasized; easing.overshoot: 0.9 } }
    // Material : pas de liseré rond, l'alerte est un contour ondulé de la même couleur ; la forme, elle, ondule pendant la connexion.
    waveAnimated: Vpn.protonToggling
    alertWave: ringOn
    alertTint: stateRing
    // Aucun contour (demande du 12/12/2026) : ni liseré, ni GlassRim ; seul le liseré d'ALERTE (VPN voulu mais déconnecté, Kill Switch) reste.
    rim: false
    border.width: ringOn && !Ui.material ? 1.5 : 0
    border.color: ringOn ? stateRing : "transparent"
    Behavior on border.color { ColorAnimation { duration: Motion.standard } }

    // Verre liquide : le fond reste translucide et flouté (comme le reste de
    // l'île) ; seul un plancher de 60 % d'opacité au survol, car la carte est
    // dense. Les fonds de boutons et le texte discret viennent du thème.
    minFill: open ? 0.6 : 0
    Behavior on minFill { NumberAnimation { duration: Motion.fast } }
    readonly property color btn: Theme.frameBg
    readonly property color label: Theme.faint

    // Échelle de la ligne de débit : agrandie à l'ouverture pour rester
    // proportionnée à la carte (boutons de 12 px en dessous).
    property real k: open ? 1.3 : 1
    Behavior on k { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

    // Conteneur qui rogne le contenu (la bulle elle-même ne rogne pas : son
    // ombre déborde). Tout ce qui suit est à l'intérieur.
    Item {
    anchors.fill: parent
    clip: true

    // ── Repliée : cadenas VPN + débits
    Row {
        id: row
        opacity: nb.dotMode ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: Motion.standard } }
        // Positions arrondies au pixel : centré, le texte tombait sur un
        // demi-pixel (largeur impaire avec le drapeau) et sortait flou.
        x: Math.round((nb.width - width) / 2)
        y: Math.round(nb.headH / 2 - height / 2 + (nb.open ? 2 * nb.s : 0))
        spacing: 5 * nb.s * nb.k

        // Connexion ProtonVPN en cours : anneau qui tourne autour du cadenas.
        // Connecté : seulement le drapeau (cadenas pour le VPN maison seul).
        Item {
            id: lockBox
            visible: Vpn.protonToggling || (Vpn.homeConnected && !Vpn.protonConnected)
            anchors.verticalCenter: parent.verticalCenter
            width: 14 * nb.s * nb.k
            height: 14 * nb.s * nb.k
            property bool justConnected: false
            Connections {
                target: Vpn
                function onProtonConnectedChanged() {
                    if (Vpn.protonConnected) { lockBox.justConnected = true; checkTimer.restart(); }
                }
            }
            Timer { id: checkTimer; interval: 1500; onTriggered: lockBox.justConnected = false }
            Canvas {
                id: spinRing
                anchors.fill: parent
                visible: Vpn.protonToggling
                onVisibleChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d"), c = width / 2;
                    ctx.reset();
                    ctx.lineWidth = 1.6 * nb.s;
                    ctx.lineCap = "round";
                    ctx.strokeStyle = Qt.alpha(Theme.cream, 0.18);
                    ctx.beginPath(); ctx.arc(c, c, c - 1.2 * nb.s, 0, 2 * Math.PI); ctx.stroke();
                    ctx.strokeStyle = Theme.vermLit;
                    ctx.beginPath(); ctx.arc(c, c, c - 1.2 * nb.s, -Math.PI / 2, Math.PI / 3); ctx.stroke();
                }
                RotationAnimation on rotation {
                    running: spinRing.visible && nb.shown
                    from: 0; to: 360; duration: Motion.ms(900); loops: Animation.Infinite
                }
            }
            GlyphIcon {
                anchors.centerIn: parent
                width: (lockBox.justConnected && !Vpn.protonToggling ? 9 : 8) * nb.s
                height: width
                name: lockBox.justConnected && !Vpn.protonToggling ? "check" : "lock"
                color: Vpn.protonToggling ? Theme.iconDim : Theme.stateGood
                stroke: 2
                scale: lockBox.justConnected && !Vpn.protonToggling ? 1.15 : 1
                Behavior on scale { NumberAnimation { duration: Motion.glide; easing.type: Easing.OutBack } }
            }
        }
        // Initiales du pays ProtonVPN (la charge du serveur reste au survol)
        Text {
            visible: Vpn.protonConnected && Vpn.connectedCountry.length > 0 && !Vpn.protonToggling
            anchors.verticalCenter: parent.verticalCenter
            text: Vpn.connectedCountry.toUpperCase()
            color: Theme.vermLit
            font.family: Theme.font
            font.pixelSize: 10.5 * nb.s * nb.k
            font.weight: Font.Bold
            font.letterSpacing: 0.6 * nb.s
        }
        // Icône du profil actif à côté du pays (aimant, éclair ou globe).
        GlyphIcon {
            readonly property var profile: Vpn.protonConnected && !Vpn.protonToggling
                ? Vpn.profiles.find(p => Vpn.profileActive(p)) : undefined
            visible: profile !== undefined
            anchors.verticalCenter: parent.verticalCenter
            width: 11 * nb.s * nb.k
            height: width
            name: profile ? profile.icon : ""
            color: Theme.vermLit
            stroke: 2
        }
        Item { visible: Vpn.connected; width: 2 * nb.s; height: 1 }

        Repeater {
            // Modèle fixe (24/12/2026) : un tableau construit sur NetSpeed.down/up recréait les deux rangées à chaque mesure.
            model: 2
            delegate: Row {
                required property int index
                readonly property real val: index === 0 ? NetSpeed.down : NetSpeed.up
                spacing: 3 * nb.s * nb.k
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool busy: val >= 102400
                Item { width: index > 0 ? 3 * nb.s * nb.k : 0; height: 1 }
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 10 * nb.s * nb.k
                    height: 10 * nb.s * nb.k
                    name: index === 0 ? "arrow-down" : "arrow-up"
                    color: parent.busy ? Theme.vermLit : Theme.iconDim
                    stroke: 2
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(implicitWidth, 46 * nb.s * nb.k)
                    text: index === 0 ? NetSpeed.downText : NetSpeed.upText
                    color: parent.busy ? Theme.cream : Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10.5 * nb.s * nb.k
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }
    }

    // Filet qui s'estompe vers les bords (plus doux qu'un trait plein).
    // Invisible en Material (Theme.hair y est transparent).
    component Sep: Rectangle {
        height: 1
        visible: !Ui.flat
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: Qt.alpha(Theme.hair, 0) }
            GradientStop { position: 0.5; color: Theme.hair }
            GradientStop { position: 1.0; color: Qt.alpha(Theme.hair, 0) }
        }
    }

    // Tuile de choix (profil, VPN, pays) : active = couleur d'accent matugen / pywal, mêmes teintes que
    // les tuiles actives de la carte Wi-Fi ; sinon neutre. Pas de coche, de point ni d'emoji.
    component Tile: Rectangle {
        id: tl
        property string text: ""
        property bool on: false
        property bool busy: false
        property bool enabledTile: true
        // Grisée mais cliquable (VPN pas connecté : un clic le connecte).
        property bool dimmed: false
        property real fontPx: Ui.fs.labelM
        signal clicked()
        height: Math.round(28 * nb.s)
        radius: height / 2
        opacity: !enabledTile ? 0.35 : (busy ? 0.6 : (dimmed ? 0.5 : 1))
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        color: on ? (tlArea.containsMouse ? Ui.tileOnHover : Ui.tileOn) : (tlArea.containsMouse ? Ui.tileOffHover : Ui.tileOff)
        border.width: Ui.flat ? 0 : 1
        border.color: on ? Ui.tileOnEdge : Ui.tileEdge
        Behavior on color { ColorAnimation { duration: Motion.fast } }
        GlassHighlight {}
        Text {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 12 * nb.s)
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            text: tl.text
            color: tl.on ? Ui.tileOnText : Theme.subtle
            font.family: Theme.font
            font.pixelSize: tl.fontPx * nb.s
            font.weight: Font.Bold
        }
        MouseArea {
            id: tlArea
            anchors.fill: parent
            enabled: tl.enabledTile && !tl.busy
            hoverEnabled: true
            cursorShape: tl.enabledTile ? Qt.PointingHandCursor : Qt.ForbiddenCursor
            onClicked: tl.clicked()
        }
    }

    // Ligne « libellé + interrupteur » (Kill Switch, NetShield) :
    // interrupteur commun LinkToggle (Material 3 ou verre selon le style).
    component ToggleRow: Item {
        id: tr
        property string label: ""
        property bool on: false
        property bool busy: false
        // Grisée mais cliquable (réglage sans effet tant que le VPN n'est pas connecté).
        property bool dimmed: false
        property real s: 1
        signal toggled()
        height: 24 * s
        opacity: busy ? 0.5 : (dimmed ? 0.4 : 1)
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
        MouseArea {
            anchors.fill: parent
            enabled: !tr.busy
            cursorShape: Qt.PointingHandCursor
            onClicked: tr.toggled()
        }
        Text {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: tr.label
            color: tr.on ? Theme.cream : (Theme.glassLiquid ? Theme.iconDim : Theme.subtle)
            font.family: Theme.font
            font.pixelSize: Ui.fs.labelM * tr.s
            font.weight: Font.DemiBold
        }
        LinkToggle {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            s: tr.s * (Ui.material ? 0.72 : 1.05)
            on: tr.on
            opacity: tr.busy ? 0.5 : 1
            onToggled: if (!tr.busy) tr.toggled()
        }
    }

    // ── Dépliée : VPN
    Column {
        id: panel
        x: nb.pad
        y: nb.headH
        width: nb.width - 2 * nb.pad
        spacing: 10 * nb.s
        opacity: nb.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }

        Sep { width: parent.width }

        // Profils : un clic règle mode, Kill Switch (et NetShield).
        Column {
            width: parent.width
            spacing: 6 * nb.s
            Row {
                id: profRow
                width: parent.width
                spacing: 6 * nb.s
                Repeater {
                    model: Vpn.profiles
                    delegate: Tile {
                        required property var modelData
                        width: (profRow.width - (Vpn.profiles.length - 1) * profRow.spacing) / Vpn.profiles.length
                        text: modelData.label
                        fontPx: Ui.fs.labelS
                        on: (Vpn.protonConnected || Vpn.protonToggling) && Vpn.profileActive(modelData)
                        enabledTile: !(Vpn.protonToggling || Vpn.killSwitchBusy)
                        onClicked: Vpn.applyProfile(modelData)
                    }
                }
            }
        }

        // Interrupteurs VPN : deux boutons de même largeur.
        Column {
            width: parent.width
            spacing: 6 * nb.s
            Row {
                id: chips
                width: parent.width
                spacing: 8 * nb.s
                Repeater {
                    model: [
                        { key: "home", label: "Home VPN", on: Vpn.homeConnected, busy: Vpn.homeToggling },
                        { key: "proton", label: "ProtonVPN", on: Vpn.protonConnected, busy: Vpn.protonToggling }
                    ]
                    delegate: Tile {
                        required property var modelData
                        width: (chips.width - chips.spacing) / 2
                        text: modelData.label
                        on: modelData.on
                        dimmed: !modelData.on
                        busy: modelData.busy
                        onClicked: modelData.key === "home" ? Vpn.toggleHome() : Vpn.toggleProton()
                    }
                }
            }
        }

        // Pays ProtonVPN : clic = (re)connecter ProtonVPN sur ce pays. La case allumée est le pays du serveur réel
        // (connexion depuis le terminal comprise) ; un pays hors liste (ex. NL) s'ajoute en dernière case.
        Column {
            width: parent.width
            spacing: 6 * nb.s
            Grid {
                id: countryGrid
                width: parent.width
                columns: 3
                spacing: 6 * nb.s
                Repeater {
                    model: Vpn.shownCountries
                    delegate: Tile {
                        required property var modelData
                        width: (countryGrid.width - 2 * countryGrid.spacing) / 3
                        text: modelData.code
                        on: (Vpn.protonConnected || Vpn.protonToggling) && Vpn.activeCountry === modelData.code
                        enabledTile: Vpn.modeOk(modelData.code)
                        onClicked: Vpn.useCountry(modelData.code)
                    }
                }
            }
        }

        // NetShield : bloque malwares, pubs et traqueurs (DNS de Proton). Actif =
        // niveau complet ; l'ancien niveau « malware seul » compte comme actif.
        ToggleRow {
            width: parent.width
            s: nb.s
            label: "NetShield"
            on: nb.nsOn
            dimmed: !Vpn.protonConnected
            busy: Vpn.killSwitchBusy || Vpn.protonToggling
            onToggled: Vpn.setNetshield(nb.nsOn ? "off" : "malware-ads-trackers")
        }

        // Kill Switch : coupe Internet si le tunnel ProtonVPN tombe (aucune
        // fuite de l'IP réelle). Le CLI ne le change que déconnecté : le clic
        // coupe, règle puis reconnecte.
        ToggleRow {
            width: parent.width
            s: nb.s
            label: "Kill Switch"
            on: Vpn.killSwitch
            busy: Vpn.killSwitchBusy || Vpn.protonToggling
            onToggled: Vpn.setKillSwitch(!Vpn.killSwitch)
        }

        // Serveur actuel avec sa charge.
        // « Serveur plus léger » = le moins chargé du même pays. Au-delà du
        // seuil (65 % par défaut) pendant ~1 min, l'île bascule toute seule,
        // sans couper Internet.
        Column {
            visible: Vpn.protonConnected && Vpn.protonServer.length > 0
            width: parent.width
            spacing: 6 * nb.s
            Sep { width: parent.width }
            // Serveur actuel + sa charge ; l'icône discrète bascule sur le serveur le moins chargé du pays.
            Item {
                visible: Vpn.protonConnected && Vpn.protonServer.length > 0
                width: parent.width
                height: 18 * nb.s
                Text {
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: Vpn.protonServer + (Vpn.protonLoad >= 0 ? " · " + Vpn.protonLoad + " %" : "")
                    color: Vpn.protonLoad >= Math.max(Vpn.autoLoad, 1) && Vpn.autoLoad > 0 ? Theme.stateBad : Vpn.protonLoad >= 50 ? Theme.onGlow : (Theme.glassLiquid ? Theme.iconDim : Theme.subtle)
                    font.family: Theme.font
                    font.pixelSize: Ui.fs.bodyS * nb.s
                    font.features: { "tnum": 1 }
                }
                GlyphIcon {
                    id: lighterIcon
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: 11 * nb.s
                    height: 11 * nb.s
                    name: "refresh"
                    stroke: 1.9
                    color: Vpn.protonToggling ? Theme.vermLit : (lighterArea.containsMouse ? Theme.cream : Theme.faint)
                    RotationAnimator {
                        target: lighterIcon
                        running: Vpn.protonToggling
                        from: 0; to: 360; duration: Motion.ms(900); loops: Animation.Infinite
                        onRunningChanged: if (!running) lighterIcon.rotation = 0
                    }
                    MouseArea {
                        id: lighterArea
                        anchors.fill: parent
                        anchors.margins: -7 * nb.s
                        hoverEnabled: true
                        enabled: !Vpn.protonToggling
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Vpn.reconnectLighter()
                    }
                }
            }
        }
    }
    }
}
