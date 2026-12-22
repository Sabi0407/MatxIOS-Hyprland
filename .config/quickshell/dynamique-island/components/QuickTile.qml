import QtQuick
import Quickshell
import "../Singletons"

/** Grosse tuile du centre de contrôle (Wi-Fi, Bluetooth, notifications…). Sortie de Pill.qml le 13/12/2026. */
Rectangle {
    id: tile
    /** L'île (Pill) : donnée par chaque utilisation (host: pill). */
    property var host: null
    property string glyph: ""
    /** Logo réel (chemin résolu, ex. Quickshell.iconPath("protonvpn-logo",
     *  true)) affiché à la place du glyphe vectoriel quand non vide —
     *  pour une marque (ProtonVPN...) qu'un tracé monochrome maison ne
     *  représenterait pas correctement. */
    property string iconSource: ""
    /** Tuile Wi-Fi : au lieu du glyphe statique GlyphIcon("wifi"), le même
     *  [[WifiGlyph]] animé par niveau de signal que [[wifiBubble]] — pour
     *  que la bulle et la tuile de la carte montrent exactement le même
     *  logo, cohérent des deux côtés plutôt que deux dessins différents. */
    property bool wifiIcon: false
    property real wifiLevel: 0
    property string title: ""
    property string subtitle: ""
    property bool on: false
    /** Icône crayon optionnelle en coin haut-droit : tuiles avec un
     *  réglage annexe (horaire programmé du filtre de nuit...) plutôt que
     *  le simple on/off couvert par activated(). editing teinte le crayon
     *  pour indiquer que son panneau est déjà ouvert. */
    property bool editable: false
    property bool editing: false
    /** Icône rafraîchir optionnelle, même coin que le crayon (mutuellement
     *  exclusives en pratique — aucune tuile n'a besoin des deux) : pour
     *  un réglage où l'utilisateur veut forcer une action ponctuelle
     *  (relancer un scan Wi-Fi...) sans ouvrir la sous-page. refreshing
     *  fait tourner l'icône pendant l'opération, même langage que le
     *  bouton recharger de WifiSurface. */
    property bool refreshable: false
    property bool refreshing: false
    signal activated()
    signal altActivated()
    /** Appui long (tuiles `holdable`) : en verre liquide la tuile grossit pendant l'appui, puis son panneau en sort. */
    signal held()
    property bool holdable: false
    signal editRequested()
    signal refreshRequested()

    /** 3 colonnes : tuile compacte (icône + titre), sous-titre masqué. */
    /** Posé par le Centre de contrôle : 0 = automatique (réglage Colonnes) ; 1 = rangée (badge + titre) ;
     *  2 = compact (icône au-dessus du titre) ; 3 = icône seule ; 4 = disque avec le nom discret dessous (Bubble). forceH > 0 impose la hauteur. */
    property int layoutMode: 0
    property real forceH: 0
    readonly property bool iconOnly: layoutMode === 3
    readonly property bool round: layoutMode === 4
    readonly property bool compact: layoutMode === 2 || layoutMode === 3 || (layoutMode === 0 && host.tileCols === 3)
    height: forceH > 0 ? forceH : (compact ? 62 : 54) * host.s
    // Material 3 : la forme dit l'état (ronde éteinte, carré arrondi allumée). Verre liquide : même forme pour toutes, la couleur suffit.
    // Material : coins 12 px (« medium » de M3) et transformation rond → carré sur la courbe M3, sans rebond (22/12/2026).
    radius: Ui.liquid ? 20 * host.s : on ? (Ui.material ? Ui.rM : 14) * host.s : Math.min(width, height) / 2
    Behavior on radius { NumberAnimation { duration: Motion.standard; easing.type: Ui.material ? Easing.BezierSpline : Easing.OutBack; easing.bezierCurve: Motion.curveEmphasized } }
    /** Tuile toujours neutre, active ou non : seul le rond du logo s'allume, à la couleur tirée du fond d'écran. */
    color: round ? "transparent"
        : on ? (Ui.material ? m3State(Ui.deepOn, Theme.vermLit) : (tileArea.containsMouse ? Qt.lighter(Ui.deepOn, 1.15) : Ui.deepOn))
        : Ui.material ? m3State(m3Off, Theme.cream)
        : host.ccV2 ? Qt.rgba(1, 1, 1, tileArea.containsMouse ? 0.10 : 0.065)
        : (tileArea.containsMouse ? Ui.tileOffHover : Ui.tileOff)
    /** Material 3 (22/12/2026) : tuile éteinte = rôle « surface_container_highest » ; survol et appui = couche d'état M3
     *  (8 / 12 % de la couleur du contenu) au lieu d'un éclaircissement. La tuile allumée garde son fond foncé (choix du 15/12). */
    readonly property color m3Off: Dyn.surfaceContainerHighest
    function m3State(base, content) { return Qt.tint(base, Ui.stateLayer(content, tileArea.containsMouse, tileArea.pressed)); }
    /** Logo posé sur le rond allumé : sombre, pour rester lisible sur l'accent. */
    readonly property color v2Dark: Qt.rgba(0.04, 0.07, 0.065, 0.95)
    /** Liseré : jusque-là seul élément "carte" de toute la carte wifi
     *  sans bordure (wifiCard/mediaCard/jellyCard en ont tous une) — les
     *  tuiles paraissaient plates, presque des blocs de couleur nus
     *  plutôt que des cartes à part entière. Teinté à l'accent quand
     *  activée, même langage que [[LongSliderTile]]. */
    border.width: (round || Ui.flat || host.ccV2) ? (0) : (1)
    /** Appui : la tuile s'enfonce (0,94), puis revient avec un petit
     *  rebond (OutBack) ; au survol elle se soulève ; à l'activation, `pop`
     *  lui donne un léger coup d'agrandissement. */
    property real pop: 1
    scale: (Ui.material ? (tileArea.containsMouse ? 1.02 : 1) : (tileArea.containsMouse ? 1.025 : 1))
           * (tileArea.pressed ? 0.94 : 1) * pop * grow
    property real grow: tileArea.pressed && holdable && Ui.liquid && !Flags.reduceMotion ? 1.17 : 1
    Behavior on grow { NumberAnimation { duration: tileArea.pressed ? Motion.ms(380) : Motion.ms(160); easing.type: Easing.OutCubic } }
    border.color: Ui.tileEdge
    clip: true

    Behavior on color { ColorAnimation { duration: Motion.fast } }
    Behavior on border.color { ColorAnimation { duration: Motion.fast } }
    Behavior on scale {
        NumberAnimation {
            duration: tileArea.pressed ? Math.round(Motion.fast * 0.6) : Motion.standard
            easing.type: tileArea.pressed ? Easing.OutQuad : Easing.OutBack
        }
    }

    onOnChanged: if (!Flags.reduceMotion) popAnim.restart()
    SequentialAnimation {
        id: popAnim
        NumberAnimation { target: tile; property: "pop"; to: 1.08; duration: Math.round(Motion.fast * 0.5); easing.type: Easing.OutQuad }
        NumberAnimation { target: tile; property: "pop"; to: 1; duration: Motion.standard; easing.type: Easing.OutBack }
    }

    /** Éclair de clic : voile clair qui s'efface sur toute la tuile. */
    Rectangle {
        id: clickFlash
        anchors.fill: parent
        radius: tile.radius
        color: Theme.cream
        visible: !tile.round
        opacity: 0
        NumberAnimation on opacity {
            id: flashAnim
            running: false
            from: 0.24
            to: 0
            duration: Motion.standard
            easing.type: Easing.OutQuad
        }
    }

    /** Même liseré haut façon verre que [[LongSliderTile]] : sans lui la
     *  tuile jurait, seule surface de la carte à ne pas porter ce reflet
     *  déjà sur wifiCard/mediaCard/jellyCard et le fader du dessous. */
    Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 1
        anchors.leftMargin: 14 * host.s
        anchors.rightMargin: 14 * host.s
        height: 1
        visible: !tile.round
        color: Ui.flat ? ("transparent") : (Theme.sheen)
    }

    // Compact (3 colonnes) : icône centrée au-dessus du titre.
    Column {
        visible: tile.compact
        anchors.centerIn: parent
        spacing: 5 * host.s
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: 18 * host.s
            height: 18 * host.s
            GlyphIcon {
                anchors.fill: parent
                visible: tile.iconSource.length === 0 && !(tile.wifiIcon && tile.on)
                name: tile.wifiIcon ? "wifi-off" : tile.glyph
                color: tile.on ? Theme.vermLit : Ui.liquid ? Ui.label2 : Ui.material ? Theme.subtle : Theme.faint
                stroke: 1.9
            }
            WifiGlyph {
                anchors.centerIn: parent
                visible: tile.wifiIcon && tile.on
                s: host.s
                level: tile.wifiLevel
                on: tile.on
                stroke: 1.9
            }
            Image {
                anchors.fill: parent
                visible: tile.iconSource.length > 0
                source: tile.iconSource
                sourceSize.width: 36
                sourceSize.height: 36
            }
        }
        Text {
            visible: !tile.iconOnly
            anchors.horizontalCenter: parent.horizontalCenter
            width: tile.width - 12 * host.s
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            // Un nom un peu long (SSID, appareil) rétrécit avant d'être coupé.
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 8.5 * host.s
            text: tile.title
            color: tile.on ? Theme.cream : (Ui.liquid ? Ui.label2 : Theme.subtle)
            font.family: Theme.font
            font.pixelSize: (Ui.material ? 11 : 10) * host.s
            font.weight: Ui.material ? Font.Medium : Font.DemiBold
        }
    }

    // Disque : même taille que les bulles autour de l'île, le nom (SSID, appareil…) en petit dessous.
    Column {
        visible: tile.round
        anchors.centerIn: parent
        spacing: 4 * host.s
        Rectangle {
            id: disc
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.max(26 * host.s, Math.min(38 * host.s, tile.height - 16 * host.s))
            height: width
            radius: width / 2
            color: Ui.material ? (tile.on ? tile.m3State(Ui.deepOn, Theme.vermLit) : tile.m3State(tile.m3Off, Theme.cream))
                : tile.on ? (tileArea.containsMouse ? Qt.lighter(Ui.deepOn, 1.15) : Ui.deepOn) : Qt.alpha(Theme.cream, tileArea.containsMouse ? 0.16 : 0.09)
            border.width: Ui.material ? 0 : 1
            border.color: Qt.alpha(Theme.cream, tile.on ? 0.18 : 0.08)
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            GlyphIcon {
                anchors.centerIn: parent
                visible: tile.iconSource.length === 0 && !(tile.wifiIcon && tile.on)
                width: 17 * host.s
                height: width
                name: tile.wifiIcon ? "wifi-off" : tile.glyph
                color: tile.on ? Theme.vermLit : Theme.subtle
                stroke: 1.9
            }
            WifiGlyph {
                anchors.centerIn: parent
                visible: tile.wifiIcon && tile.on
                s: host.s
                level: tile.wifiLevel
                on: tile.on
                stroke: 1.9
            }
            Image {
                anchors.centerIn: parent
                visible: tile.iconSource.length > 0
                width: 18 * host.s
                height: width
                source: tile.iconSource
                sourceSize.width: 36
                sourceSize.height: 36
            }
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            width: tile.width - 4 * host.s
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: tile.title
            color: Theme.subtle
            font.family: Theme.font
            font.pixelSize: (Ui.material ? 11 : 10) * host.s
            font.weight: Ui.material ? Font.Medium : Font.Normal
        }
    }

    Row {
        visible: !tile.compact && !tile.round
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        anchors.leftMargin: 10 * host.s
        spacing: 8 * host.s

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 30 * host.s
            height: 30 * host.s
            radius: tile.on ? (Ui.material ? Ui.rS : 10) * host.s : width / 2
            Behavior on radius { NumberAnimation { duration: Motion.standard; easing.type: Ui.material ? Easing.BezierSpline : Easing.OutBack; easing.bezierCurve: Motion.curveEmphasized } }
            /** Badge teinté à l'accent quand actif (même léger halo que le
             *  fond de la tuile), au lieu de rester neutre alors que tout
             *  autour d'elle s'allume — c'était la seule incohérence entre
             *  QuickTile et [[LongSliderTile]] (badge déjà bordé accent). */
            // Material : pastille éteinte un cran au-dessus de la tuile (même famille de surface), sans voile blanc.
            color: tile.on ? Theme.vermLit : (Ui.material ? Qt.tint(tile.m3Off, Qt.alpha(Theme.cream, 0.08)) : host.ccV2 ? Qt.rgba(1, 1, 1, 0.10) : Theme.frameBg)
            border.width: (Ui.flat || host.ccV2) ? (0) : (1)
            border.color: tile.on ? Theme.vermLit : Theme.frameBorder

            Behavior on color { ColorAnimation { duration: Motion.fast } }
            Behavior on border.color { ColorAnimation { duration: Motion.fast } }

            GlyphIcon {
                anchors.centerIn: parent
                visible: tile.iconSource.length === 0 && !(tile.wifiIcon && tile.on)
                width: 16 * host.s
                height: 16 * host.s
                name: tile.wifiIcon ? "wifi-off" : tile.glyph
                color: tile.on ? tile.v2Dark : (host.ccV2 ? Theme.cream : (Ui.material ? Theme.subtle : Theme.faint))
                stroke: 1.9
            }

            WifiGlyph {
                anchors.centerIn: parent
                visible: tile.wifiIcon && tile.on
                s: host.s
                level: tile.wifiLevel
                on: tile.on
                litColor: tile.on ? tile.v2Dark : Theme.vermLit
                stroke: 1.9
            }

            Image {
                anchors.centerIn: parent
                visible: tile.iconSource.length > 0
                width: 17 * host.s
                height: 17 * host.s
                source: tile.iconSource
                sourceSize.width: 34
                sourceSize.height: 34
                fillMode: Image.PreserveAspectFit
                smooth: true
                asynchronous: true
                opacity: tile.on ? 1 : 0.55
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2 * host.s

            Text {
                visible: text.length > 0
                text: tile.title
                color: Theme.cream
                font.family: Theme.font
                // Material : étiquette M3 (12 px, graisse moyenne, léger interlettrage).
                font.pixelSize: (Ui.material ? 12 : 11.5) * host.s
                font.weight: Ui.material ? Font.Medium : Font.DemiBold
                font.letterSpacing: Ui.material ? 0.1 * host.s : 0
                elide: Text.ElideRight
                // Jamais d'abréviation (« Ne pas dér… ») : le texte rétrécit un peu pour tenir en entier.
                fontSizeMode: Text.HorizontalFit
                minimumPixelSize: 8.5 * host.s
                width: Math.max(40 * host.s, tile.width - ((tile.editable || tile.refreshable) ? 80 : 58) * host.s)
            }
            Text {
                visible: text.length > 0
                text: tile.subtitle
                color: Ui.liquid ? Ui.label2 : Theme.subtle
                font.family: Theme.font
                font.pixelSize: (Ui.material ? 11 : 10) * host.s
                font.letterSpacing: Ui.material ? 0.25 * host.s : 0
                elide: Text.ElideRight
                width: Math.max(40 * host.s, tile.width - ((tile.editable || tile.refreshable) ? 80 : 58) * host.s)
            }
        }
    }

    MouseArea {
        id: tileArea
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        // Les tuiles sans appui long gardent leur clic même après un appui prolongé.
        pressAndHoldInterval: tile.holdable ? 380 : 600000
        onPressAndHold: tile.held()
        onPressed: if (!Flags.reduceMotion) flashAnim.restart()
        onClicked: (e) => {
            if (e.button === Qt.RightButton) {
                tile.altActivated();
                return;
            }
            tile.activated();
        }
    }

    /** Déclaré après tileArea : reçoit le clic en priorité sur sa petite
     *  zone, tileArea garde le reste de la tuile pour activated(). */
    Item {
        id: editBtn
        visible: tile.editable && !tile.round
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: 8 * host.s
        width: 24 * host.s
        height: 24 * host.s

        GlyphIcon {
            anchors.centerIn: parent
            width: 14 * host.s
            height: 14 * host.s
            name: "pencil"
            color: tile.editing ? Theme.vermLit : (editArea.containsMouse ? Theme.cream : Theme.iconDim)
            stroke: 1.8
        }

        MouseArea {
            id: editArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.editRequested()
        }
    }

    /** Même emplacement que editBtn, pour une tuile refreshable plutôt
     *  qu'editable (jamais les deux ensemble). */
    Item {
        id: refreshBtn
        visible: tile.refreshable && !tile.round
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        anchors.rightMargin: 8 * host.s
        width: 24 * host.s
        height: 24 * host.s

        GlyphIcon {
            id: refreshGlyph
            anchors.centerIn: parent
            width: 14 * host.s
            height: 14 * host.s
            name: "reboot"
            color: tile.refreshing ? Theme.flameGlow : (refreshArea.containsMouse ? Theme.cream : Theme.iconDim)
            stroke: 1.8

            RotationAnimator {
                target: refreshGlyph
                running: tile.refreshing
                from: 0
                to: 360
                duration: Motion.ms(1000)
                loops: Animation.Infinite
                onRunningChanged: if (!running) refreshGlyph.rotation = 0
            }
        }

        MouseArea {
            id: refreshArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: tile.refreshRequested()
        }
    }
}
