pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "../Singletons"
import "../surfaces"

/**
 * Centre de contrôle de l'île (sorti de Pill.qml, ex-« carte Wi-Fi ») : grille des contrôles, en-tête Dynamic V2,
 * sous-pages (Wi-Fi, Bluetooth, Mises à jour, Capture…). Instancié dans Pill avec `id: wifiCard` et `host: pill` ;
 * `pill` = l'île. Les quelques objets internes lus par Pill sont relayés en `xxxRef`.
 */
Rectangle {
    id: wifiCard
    required property var host
    readonly property var pill: host
    // Relais lus par Pill.qml (curseurs en cours de glissement, sous-pages, survol, écran étendu)
    readonly property var brightnessSliderTileRef: brightnessSliderTile
    readonly property var volumeSliderTileRef: volumeSliderTile
    readonly property var subLoaderRef: subLoader
    readonly property var wifiCardHoverRef: wifiCardHover
    readonly property var extendDisplayProcRef: extendDisplayProc
    /** Une sous-vue peut demander plus large que la carte (moniteur
     *  système, alimentation) : la carte s'élargit alors vers la droite,
     *  jamais moins que sa largeur de base. */
    readonly property real subViewW: pill.wifiCardView === "sysmon" ? pill.sysmonW
        : (pill.wifiCardView === "power" ? pill.powerW
        : (pill.subSettingsLike ? pill.settingsW : 0))
    width: Math.max(320 * pill.s, subViewW)
    height: (pill.wifiCardView === "" ? cardContent.implicitHeight : subHost.implicitHeight) + 24 * pill.s
    Behavior on width { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    /** Duration à 0 pendant Notifs.clearing (voir le bloc "Tout effacer"
     *  plus bas) : sans ça, la carte suivait chaque rétrécissement de sa
     *  tuile notifications en rejouant l'animation à chaque notification
     *  fermée, au lieu de disparaître d'un coup avec la carte elle-même. */
    Behavior on height { NumberAnimation { duration: Notifs.clearing ? 0 : Motion.fast; easing.type: Motion.easeStandard } }
    radius: Ui.shape(26) * pill.s
    /** Ancrée par son coin gauche sur la bulle plutôt que par son coin
     *  droit : elle s'étend maintenant vers la droite depuis la bulle, au
     *  lieu de s'étaler vers la gauche sous tout le pill (ce qui la
     *  faisait paraître centrée sous l'île plutôt que rattachée à la
     *  bulle). */
    // Positions entières : la carte est rendue dans une texture (ombre,
    // layer ci-dessous) ; posée entre deux pixels, son texte s'adoucit.
    z: pill.v2 ? 20 : 0
    x: pill.v2 ? 0 : Math.round(pill.wifiBubbleItem.x)
    y: pill.v2 ? 0 : Math.round(pill.height + 10 * pill.s)
    visible: opacity > 0.01
    // Luminosité en cours de réglage : la carte s'efface (6 %, pas 0 pour
    // ne pas interrompre le glisser) et seule une copie du curseur reste
    // (brightGhost) → on voit vraiment l'écran changer.
    opacity: pill.v2 ? (pill.mode === "dcc" ? ((brightnessSliderTile.dragging || pill.ccBrightDrag) ? 0.06 : Math.pow(pill.morphCloseness, 2)) : 0)
        : ((pill.wifiCardOpen && pill.wifiBubbleItem.shown) ? ((brightnessSliderTile.dragging || pill.ccBrightDrag) ? 0.06 : 1) : 0)
    /** Jaillit de la bulle plutôt qu'un simple fondu : mise à l'échelle
     *  réduite, ancrée par son coin haut-gauche (juste sous la bulle) pour
     *  que l'apparition se lise comme une croissance depuis la bulle,
     *  notifications comprises puisqu'elles vivent dans la même carte. */
    scale: (pill.v2 || (pill.wifiCardOpen && pill.wifiBubbleItem.shown)) ? 1 : 0.9
    transformOrigin: Item.TopLeft
    Behavior on opacity { NumberAnimation { duration: Motion.ms(90) } }
    Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
    border.width: pill.v2 ? 0 : 1.5
    border.color: Ui.liquid ? "transparent" : Ui.edge
    GlassRim { visible: !pill.v2 }
    gradient: Gradient {
        GradientStop { position: 0.0; color: pill.v2 ? "transparent" : Ui.liquid ? Ui.cardGlassTop : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha))) }
        GradientStop { position: 1.0; color: pill.v2 ? "transparent" : Ui.liquid ? Ui.cardGlassBot : (Ui.flat ? (Qt.alpha(Theme.cardTop, Ui.material ? 1 : Ui.fillAlpha)) : (Qt.alpha(Theme.cardBot, Ui.material ? 1 : Ui.fillAlpha))) }
    }

    /** Teinte de la carte tirée du fond d'écran via matugen (couleur
     *  principale de la palette, Dyn.primary / Theme.vermLit), en
     *  dégradé très léger — même intensité que l'ancienne pochette. */
    Rectangle {
        id: cardTint
        // Noir profond : pas de voile d'accent (il bleuissait la carte au survol).
        visible: !Theme.deep && !pill.v2
        anchors.fill: parent
        radius: wifiCard.radius
        readonly property color base: Theme.vermLit
        // Voile léger et harmonieux : ~12 % en haut, presque rien en bas,
        // saturation adoucie pour se fondre dans le verre de la carte.
        readonly property color tone: Qt.hsla(base.hslHue, Math.min(0.55, Math.max(0.3, base.hslSaturation * 0.8)), 0.5, 0.12)
        gradient: Gradient {
            GradientStop { position: 0.0; color: cardTint.tone }
            GradientStop { position: 0.55; color: Qt.rgba(cardTint.tone.r, cardTint.tone.g, cardTint.tone.b, 0.05) }
            GradientStop { position: 1.0; color: Qt.rgba(cardTint.tone.r, cardTint.tone.g, cardTint.tone.b, 0.02) }
        }
    }

    /** Ombre portée — seule carte détachée de l'île qui n'en avait aucune
     *  ([[body]] est la seule à en porter une jusque-là) : sans elle, la
     *  carte se lit comme collée au fond plutôt que flottant par-dessus,
     *  même sans le flou de fenêtre (retiré, cf. windowrules.lua). */
    // (ombre : RectangularShadow juste au-dessus, pas de calque ici)

    /** Voile d'accent très léger en haut-gauche : une touche "surface
     *  tonale" Material You liée à la couleur dynamique matugen (Theme.
     *  vermLit), pour que la carte ne soit pas un simple rectangle gris
     *  neutre — juste un murmure de teinte, jamais assez fort pour nuire
     *  à la lisibilité du texte par-dessus. */
    Rectangle {
        visible: !pill.v2
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
            orientation: Gradient.Vertical
            GradientStop { position: 0.0; color: Qt.alpha(Theme.vermLit, 0.07) }
            GradientStop { position: 0.35; color: Qt.alpha(Theme.vermLit, 0.0) }
        }
    }

    HoverHandler { id: wifiCardHover }

    /**
     * Sous-vue (voir pill.wifiCardView) : une ligne de retour puis la
     * surface elle-même (WifiSurface, BtSurface, SysmonSurface,
     * BatterySurface ou Power), la même que celle qui morphait le pill au
     * centre avant — chargée ici seulement tant que la sous-vue est
     * active, `open` figé à vrai et morphCloseness à 1 puisqu'il n'y a plus
     * de morph : la carte grandit juste à sa hauteur.
     */
    /** Panneau sorti d'une tuile, façon centre de contrôle iOS (verre liquide) : il grandit depuis elle pendant que
     *  le reste de la carte se floute et s'efface. 1 = terminé (ou pas d'effet). */
    property real expandT: 1
    readonly property bool expanding: expandT < 1 && pill.wifiCardView !== ""
    NumberAnimation {
        id: expandAnim
        target: wifiCard
        property: "expandT"
        from: 0
        to: 1
        duration: Motion.ms(460)
        easing.type: Easing.OutBack
        easing.overshoot: 0.9
    }
    Connections {
        target: wifiCard.pill
        function onWifiCardViewChanged() {
            if (wifiCard.pill.wifiCardView !== "" && wifiCard.pill.expandOrigin.x >= 0 && Ui.liquid && !Flags.reduceMotion) {
                expandAnim.restart();
            } else {
                expandAnim.stop();
                wifiCard.expandT = 1;
            }
        }
    }

    Item {
        id: subHost
        z: wifiCard.expanding ? 2 : 0
        opacity: wifiCard.expanding ? Math.min(1, wifiCard.expandT * 1.5) : 1
        transform: Scale {
            origin.x: wifiCard.pill.expandOrigin.x - subHost.x
            origin.y: wifiCard.pill.expandOrigin.y - subHost.y
            xScale: wifiCard.expanding ? 0.3 + 0.7 * wifiCard.expandT : 1
            yScale: xScale
        }
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12 * pill.s
        visible: pill.wifiCardView !== ""
        implicitHeight: (subBack.visible ? subBack.height + 6 * pill.s : 0) + subLoader.height

        /** Ligne de retour maison pour les vues d'état (wifi, bluetooth,
         *  système, batterie, alimentation) qui n'ont pas d'en-tête de
         *  navigation ; les surfaces de réglages ont déjà le leur
         *  (SettingsHeader + bande cliquable ci-dessous), on le masque. */
        Item {
            id: subBack
            width: parent.width
            height: 22 * pill.s
            visible: !(subLoader.item !== null && typeof subLoader.item.backSurface === "string")
            transform: PressScale { item: subBack; depth: 0.04; pressed: subBackArea.pressed }

            Row {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6 * pill.s

                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 12 * pill.s
                    height: 12 * pill.s
                    name: "chevron-left"
                    color: subBackArea.containsMouse ? Theme.cream : Theme.subtle
                    stroke: 1.9
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: {
                        switch (pill.wifiCardView) {
                        case "wifi": return "Wi-Fi";
                        case "bt": return "Bluetooth";
                        case "sysmon": return "Système";
                        case "battery": return "Batterie";
                        case "power": return "Alimentation";
                        case "hyprsunset": return "Filtre de nuit";
                        case "dnd": return "Ne pas déranger";
                        default: return "Réglages";
                        }
                    }
                    color: subBackArea.containsMouse ? Theme.cream : Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10.5 * pill.s
                    font.weight: Font.DemiBold
                }
            }

            MouseArea {
                id: subBackArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pill.subViewBack()
            }
        }

        Loader {
            id: subLoader
            // Changement de page : la nouvelle arrive en fondu + léger zoom (« fade through » M3 ; verre liquide : même entrée avec un petit ressort).
            property real enterP: 1
            opacity: enterP
            scale: 0.94 + 0.06 * enterP
            transformOrigin: Item.Top
            onItemChanged: if (item) enterAnim.restart()
            NumberAnimation {
                id: enterAnim
                target: subLoader
                property: "enterP"
                from: 0
                to: 1
                duration: Ui.material ? Motion.medium2 : Motion.medium1
                easing.type: Ui.material ? Easing.BezierSpline : (Ui.liquid && Motion.springs ? Easing.OutBack : Easing.OutCubic)
                easing.bezierCurve: Motion.curveEmphasized
                easing.overshoot: 0.8
            }
            anchors.top: parent.top
            anchors.topMargin: subBack.visible ? subBack.height + 6 * pill.s : 0
            width: parent.width
            /** Les surfaces remplissent leur parent avec leurs propres
             *  marges (mTop/mBottom) et exposent implicitHeight depuis leur
             *  contenu : même calcul que la taille des surfaces du pill.
             *  Power n'expose pas d'implicitHeight (hauteur fixe powerH
             *  côté pill) : sans ce cas, la carte s'arrêtait à 29px et les
             *  tuiles d'alimentation débordaient sous le fond. */
            height: !item ? 0
                : (pill.wifiCardView === "power" ? pill.powerH
                : item.implicitHeight + (item.mTop + item.mBottom) * item.s)
            active: pill.wifiCardView !== ""
            sourceComponent: {
                switch (pill.wifiCardView) {
                case "wifi": return subWifi;
                case "bt": return subBt;
                case "sysmon": return subSysmon;
                case "battery": return subBattery;
                case "wifiinfo": return subWifiInfo;
                case "power": return subPower;
                case "hyprsunset": return subHyprsunset;
                case "dnd": return subDnd;
                case "update": return subUpdate;
                case "nettest": return subNetTest;
                case "homepage": return subHomepage;
                default: return null;
                }
            }
        }

        /** Bande d'en-tête d'une surface de réglages : un clic n'importe
         *  où dessus revient en arrière, exactement comme la bande haute
         *  du pill pour ces mêmes surfaces au centre (SettingsHeader est
         *  purement visuel, le clic se gère à ce niveau). */
        MouseArea {
            anchors.left: subLoader.left
            anchors.right: subLoader.right
            anchors.top: subLoader.top
            height: subLoader.item ? (subLoader.item.mTop + 22) * subLoader.item.s : 0
            visible: subLoader.item !== null && typeof subLoader.item.backSurface === "string"
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.subViewBack()
        }

        /**
         * `open` part à faux puis passe à vrai une fois l'objet construit :
         * les surfaces font leur travail d'ouverture dans onActiveChanged
         * (scan wifi, sondes Sysmon, focus du champ de recherche...) qui ne
         * tirerait jamais avec un `open: true` figé à la création. La
         * fermeture symétrique est faite par setWifiCardView avant la
         * destruction. Même échelle que les surfaces au centre.
         */
        Component { id: subWifi; WifiSurface { s: pill.s; open: false; morphCloseness: 1; barWindow: pill.barWindow; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView("") } }
        Component { id: subBt; BtSurface { s: pill.s; open: false; morphCloseness: 1; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView("") } }
        Component { id: subSysmon; SysmonSurface { s: pill.s; open: false; morphCloseness: 1; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView("") } }
        Component { id: subBattery; BatterySurface { s: pill.s; open: false; morphCloseness: 1; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView("") } }
        Component { id: subWifiInfo; WifiInfo { s: pill.s; open: false; morphCloseness: 1; wifiOn: pill.wifiOn; wifiActive: pill.wifiActive; wifiLevel: pill.wifiLevel; wifiIface: pill.wifiIface; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView("") } }
        Component { id: subHyprsunset; HyprsunsetSurface { s: pill.s; open: false; morphCloseness: 1; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView("") } }
        Component { id: subDnd; DndSurface { s: pill.s; open: false; morphCloseness: 1; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView("") } }
        Component { id: subPower; Power { s: pill.s; open: false; morphCloseness: 1; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView("") } }
        Component { id: subUpdate; UpdateSurface { s: pill.s * pill.settingsScale; open: false; morphCloseness: 1; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView(""); onRequestSurface: (name) => pill.subNavigate(name) } }
        Component { id: subHomepage; HomepageSurface { s: pill.s * pill.settingsScale; open: false; morphCloseness: 1; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView(""); onRequestSurface: (name) => pill.subNavigate(name) } }
        Component { id: subNetTest; NetTest { s: pill.s * pill.settingsScale; open: false; morphCloseness: 1; Component.onCompleted: open = true; onRequestClose: pill.setWifiCardView(""); onRequestSurface: (name) => pill.subNavigate(name) } }
    }

    Column {
        id: cardContent
        visible: pill.wifiCardView === "" || wifiCard.expanding
        // Pendant la sortie d'un panneau : derrière lui (le panneau passe au-dessus), flouté, sans clics.
        enabled: pill.wifiCardView === ""
        opacity: wifiCard.expanding ? Math.max(0, 1 - wifiCard.expandT) : 1
        // Ouverture du centre de contrôle : même passage du flou au net que les surfaces de l'île.
        readonly property bool arriving: Motion.island && pill.v2 && pill.mode === "dcc" && pill.morphCloseness < 0.97
        layer.enabled: wifiCard.expanding || arriving
        layer.effect: MultiEffect {
            blurEnabled: true
            blurMax: 40
            blur: wifiCard.expanding ? Math.max(0, Math.min(1, wifiCard.expandT * 1.4)) : Math.max(0, Math.min(1, 1 - wifiCard.pill.morphCloseness))
        }
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12 * pill.s
        spacing: 10 * pill.s

        CardHeader { host: pill
            width: parent.width
            visible: !pill.ccOn
        }

        /** Dynamic V2 : en-tête du centre de contrôle. L'heure à gauche est dessinée par v2Clock (elle glisse depuis la carte de survol) ;
         *  à droite, état de la batterie. */
        Item {
            id: v2Head
            visible: pill.ccV2
            width: parent.width
            height: pill.ccV2 ? 28 * pill.s : 0
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8 * pill.s
                Item {
                    visible: Battery.present
                    anchors.verticalCenter: parent.verticalCenter
                    width: v2Batt.width + 8 * pill.s
                    height: 24 * pill.s
                    BatteryGlyph { id: v2Batt; anchors.centerIn: parent; s: pill.s * 1.15 }
                    MouseArea {
                        anchors.fill: parent
                        enabled: pill.ccV2
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pill.setWifiCardView("battery")
                    }
                }
                HeaderIconBtn { host: pill
                    anchors.verticalCenter: parent.verticalCenter
                    glyph: "shutdown"
                    tip: "Alimentation"
                    onActivated: pill.setWifiCardView("power")
                }
            }
        }

        /** Centre de contrôle : quand pill.ccOn est actif, les contrôles sont posés librement sur une grille
         *  (CcLayout, éditée dans Réglages › Centre de contrôle) ; les blocs ci-dessous (en-tête, tuiles, curseurs,
         *  notifications) sont alors masqués et remplacés par ceux de la disposition. */
        Item {
            id: ccView
            visible: pill.ccOn
            width: parent.width
            readonly property real gap: 8 * pill.s
            readonly property int cols: CcLayout.liveCols
            readonly property real cellW: (width - (cols - 1) * gap) / cols
            readonly property real cellH: CcLayout.liveCellH * pill.s
            readonly property real unitH: cellH + gap
            /** Curseurs horizontaux (1 rangée) : un peu plus épais et entourés d'air, façon Material 3. Chaque rangée de
             *  curseurs ajoute `sliderExtra` de hauteur ; `sliderTop` d'air au-dessus du curseur, le reste en dessous.
             *  Curseurs de 36 px (30 + 6), piste de 26 px = rond de l'icône un peu plus grand que le badge des tuiles, écarts de 8 px comme les tuiles. */
            readonly property real sliderGrow: (Ui.liquid ? 12 : 6) * pill.s
            readonly property real sliderTop: 0
            readonly property real sliderExtra: (Ui.liquid ? 12 : 6) * pill.s
            function isSlider1(it) { return CcLayout.typeOf(it.id) === "slider" && it.h === 1; }
            /** Décalage cumulé dû aux rangées de curseurs situées strictement au-dessus de `row`. */
            function padShift(row) {
                var rows = {}, n = 0, it = CcLayout.liveItems;
                for (var i = 0; i < it.length; i++)
                    if (isSlider1(it[i]) && it[i].y < row && !rows[it[i].y]) { rows[it[i].y] = true; n++; }
                return n * sliderExtra;
            }
            /** Hauteur d'une case en pixels ; le bloc notifications se réduit à son contenu. */
            function itemPx(it) {
                var full = it.h * cellH + (it.h - 1) * gap;
                if (CcLayout.typeOf(it.id) === "fold") return foldOn ? foldRowH : full;
                if (isSlider1(it)) return full + sliderGrow;
                if (CcLayout.typeOf(it.id) === "notif" && pill.ccNotifNatural > 0)
                    return Math.min(full, pill.ccNotifNatural);
                return full;
            }
            /** Bas de la grille : le plus bas des contrôles visibles (média masqué et notifications réduites compris). */
            readonly property real baseH: {
                var r = 0, it = CcLayout.liveItems;
                for (var i = 0; i < it.length; i++) {
                    var t = CcLayout.typeOf(it[i].id);
                    if (t === "notif" && Notifs.groups.length === 0) continue;
                    r = Math.max(r, it[i].y * unitH + padShift(it[i].y) + (isSlider1(it[i]) ? sliderExtra : 0) + (t === "fold" ? cellH : itemPx(it[i])) - (isSlider1(it[i]) ? sliderGrow : 0));
                }
                return r;
            }
            /** Pli « Plus de réglages » : un contrôle de la grille comme les autres (flèche). Les tuiles non posées
             *  se déplient juste en dessous et repoussent les rangées suivantes ; sans tuile à montrer, la rangée
             *  du pli disparaît et les suivantes remontent. */
            readonly property var foldItem: CcLayout.liveFind("fold")
            readonly property bool foldOn: pill.ccOn && !!foldItem && pill.ccSpare.length > 0
            readonly property real openH: foldOn && pill.moreSettingsOpen ? ccSpareGrid.height + gap : 0
            /** Rangée du pli (flèche seule) : 22 px au lieu d'une case de 30, les rangées du dessous remontent d'autant. */
            readonly property real foldRowH: 22 * pill.s
            readonly property real foldSave: foldOn ? cellH - foldRowH : 0
            readonly property real closedH: foldItem && !foldOn ? unitH : 0
            /** Volume des applis : la flèche de Son déplie la liste juste sous le curseur et repousse les rangées suivantes. */
            readonly property var volItem: CcLayout.liveFind("volume")
            readonly property bool appsOn: pill.ccOn && !!volItem && pill.audioSink !== null && AudioApps.apps.length > 0 && Flags.appVolOpen
            readonly property real appsH: appsOn ? ccApps.implicitHeight + gap : 0
            height: pill.ccOn ? Math.max(0, baseH + openH - closedH - foldSave + appsH) : 0
            /** Décalage dû au pli pour les contrôles situés sous sa rangée. */
            function foldShift(row) { return (foldItem && row > foldItem.y) ? openH - closedH - foldSave : 0; }
            /** Décalage dû à la liste des applis pour les contrôles situés sous le curseur Son. */
            function appsShift(row) { return (volItem && row >= volItem.y + volItem.h) ? appsH : 0; }
            function shiftFor(row) { return foldShift(row) + appsShift(row) + padShift(row); }
            Column {
                id: ccApps
                visible: ccView.appsOn
                x: 0
                y: ccView.volItem ? (ccView.volItem.y + ccView.volItem.h) * ccView.unitH + ccView.foldShift(ccView.volItem.y) + ccView.padShift(ccView.volItem.y + ccView.volItem.h) - 2 * pill.s : 0
                width: parent.width
                spacing: 6 * pill.s
                Behavior on y { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                Repeater {
                    model: AudioApps.apps
                    delegate: AppVolumeRow { host: pill
                        required property var modelData
                        width: ccApps.width
                        node: modelData
                    }
                }
            }
            Grid {
                id: ccSpareGrid
                visible: ccView.openH > 0
                x: 0
                y: ccView.foldItem ? (ccView.foldItem.y + 1) * ccView.unitH - ccView.foldSave + ccView.appsShift(ccView.foldItem.y + 1) + ccView.padShift(ccView.foldItem.y + 1) : 0
                width: parent.width
                columns: ccView.width >= 250 * pill.s ? 2 : 1
                spacing: 10 * pill.s
                Behavior on y { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                Repeater {
                    model: pill.ccSpare
                    delegate: Loader {
                        required property string modelData
                        width: (ccSpareGrid.width - (ccSpareGrid.columns - 1) * ccSpareGrid.spacing) / ccSpareGrid.columns
                        height: item ? item.height : 54 * pill.s
                        sourceComponent: pill.tileComp(modelData)
                    }
                }
            }
            Repeater {
                model: pill.ccOn ? CcLayout.liveItems : []
                delegate: Item {
                    id: cc
                    required property var modelData
                    readonly property string cid: modelData.id
                    readonly property string ctype: CcLayout.typeOf(modelData.id)
                    visible: !(ctype === "notif" && Notifs.groups.length === 0) && !(ctype === "fold" && !ccView.foldOn)
                    // Apparition en cascade à l'ouverture du centre de contrôle : de haut en bas, puis de gauche à droite.
                    property real appear: 1
                    opacity: appear
                    transform: Translate { y: (1 - cc.appear) * 14 * pill.s }
                    Component.onCompleted: if (pill.mode === "dcc") popIn.restart()
                    Connections {
                        target: pill
                        function onModeChanged() { if (pill.mode === "dcc") popIn.restart(); }
                    }
                    SequentialAnimation {
                        id: popIn
                        PropertyAction { target: cc; property: "appear"; value: 0 }
                        PauseAnimation { duration: Motion.ms(60 + cc.modelData.y * 45 + cc.modelData.x * 30) }
                        NumberAnimation { target: cc; property: "appear"; to: 1; duration: Motion.ms(320); easing.type: Easing.OutCubic }
                    }
                    x: modelData.x * (ccView.cellW + ccView.gap)
                    y: modelData.y * ccView.unitH + ccView.shiftFor(modelData.y) + (ccView.isSlider1(modelData) ? ccView.sliderTop : 0)
                    Behavior on y { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                    width: modelData.w * ccView.cellW + (modelData.w - 1) * ccView.gap
                    height: ccView.itemPx(modelData)
                    // Bloc notifications : sa hauteur naturelle et sa hauteur max sont communiquées à Pill (voir ccNotifC).
                    Binding { target: pill; property: "ccNotifNatural"; value: (ccLoader.item && ccLoader.item.naturalH !== undefined) ? ccLoader.item.naturalH : 0; when: cc.ctype === "notif" }
                    Binding { target: pill; property: "ccNotifMaxPx"; value: cc.modelData.h * ccView.cellH + (cc.modelData.h - 1) * ccView.gap; when: cc.ctype === "notif" }
                    Loader {
                        id: ccLoader
                        width: parent.width
                        // Une tuile de 2 rangées garde la hauteur naturelle des tuiles (Énergie, Silence…), centrée dans sa case
                        // (le Loader impose sa taille à son contenu : c'est lui qu'il faut réduire).
                        height: (cc.ctype === "tile" && cc.modelData.h === 2 && parent.height > 54 * pill.s && pill.face !== "minimal") ? 54 * pill.s : parent.height
                        y: (parent.height - height) / 2
                        sourceComponent: pill.ccComp(cc.cid)
                        onLoaded: if (cc.ctype === "tile" && item) {
                            item.forceH = Qt.binding(function () { return ccLoader.height; });
                            // Bubble : les tuiles de 2 rangées deviennent des disques avec leur nom dessous.
                            item.layoutMode = Qt.binding(function () { return pill.face === "minimal" && cc.modelData.h >= 2 ? 4 : cc.width < 110 * pill.s ? (cc.modelData.h >= 2 ? 2 : 3) : (cc.modelData.h >= 3 ? 2 : 1); });
                        }
                    }
                }
            }
        }

        /** Tuiles principales : la première rangée de la liste
         *  configurable (Flags.tileOrder / tileHidden / tileCols). En mode
         *  « Modifier », toutes les tuiles s'affichent ici : glisser pour
         *  les réordonner, œil pour masquer / afficher. */
        Grid {
            id: mainTiles
            visible: !pill.ccOn
            width: parent.width
            columns: pill.tileCols
            spacing: 10 * pill.s
            Repeater {
                model: pill.tileEdit ? pill.tileAll : pill.tileMain
                delegate: TileSlot { host: pill; grid: mainTiles }
            }
        }

        /** Repli/dépli des réglages secondaires : juste la flèche, fixe
         *  en haut ; la section se déplie juste dessous et repousse les
         *  curseurs luminosité/volume vers le bas (jusqu'aux notifications) ;
         *  repliée, les curseurs reviennent juste sous la flèche. */
        Item {
            visible: !pill.ccOn
            width: parent.width
            height: 16 * pill.s

            GlyphIcon {
                anchors.centerIn: parent
                width: 10 * pill.s
                height: 10 * pill.s
                name: pill.moreSettingsOpen ? "chevron-up" : "chevron-down"
                color: Theme.subtle
                stroke: 1.8
            }

            MouseArea {
                anchors.horizontalCenter: parent.horizontalCenter
                width: 60 * pill.s
                height: parent.height
                cursorShape: Qt.PointingHandCursor
                onClicked: pill.moreSettingsOpen = !pill.moreSettingsOpen
            }

            /** Mode Modifier : réordonner / masquer les tuiles, 2 ou 3 colonnes. */
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8 * pill.s
                Repeater {
                    model: pill.tileEdit ? [[2, "2 col"], [3, "3 col"]] : []
                    delegate: Text {
                        required property var modelData
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData[1]
                        color: pill.tileCols === modelData[0] ? Theme.vermLit : (colArea.containsMouse ? Theme.cream : Theme.faint)
                        font.family: Theme.font
                        font.pixelSize: 10 * pill.s
                        font.weight: pill.tileCols === modelData[0] ? Font.DemiBold : Font.Normal
                        MouseArea {
                            id: colArea
                            anchors.fill: parent
                            anchors.margins: -4 * pill.s
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Flags.tileCols = parent.modelData[0]
                        }
                    }
                }
            }
        }

        Column {
            id: moreSettingsCol
            width: parent.width
            spacing: 10 * pill.s
            visible: opacity > 0.01 && !pill.ccOn
            opacity: pill.moreSettingsOpen && !pill.tileEdit ? 1 : 0
            height: pill.moreSettingsOpen && !pill.tileEdit ? implicitHeight : 0
            clip: true
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

            /** Tuiles secondaires : la suite de la liste configurable. */
            Grid {
                id: moreTiles
                width: parent.width
                columns: pill.tileCols
                spacing: 10 * pill.s
                Repeater {
                    model: pill.tileEdit ? [] : pill.tileMore
                    delegate: TileSlot { host: pill; grid: moreTiles }
                }
            }

            Process {
                id: extendDisplayProc
                command: ["env", "LID_OPEN_MODE=etendu", "CAPOT_LOCK_WAIT_SECS=15", "LOCK_SANS_EXTERNE=0", "SUSPEND_SANS_EXTERNE=0",
                    Quickshell.env("HOME") + "/.config/Scripts/hypr/gestion-capot-ecrans.sh", "forcer-ouvrir"]
            }
        }

        /** Luminosité écran interne : lue depuis Backlight (watcher
         *  toujours actif, contrairement à Devices.backlightPresent qui
         *  n'est peuplé qu'après l'ouverture du Mixer), pilotée via
         *  Devices.setBacklight (brightnessctl). Masquée si absente.
         *  Juste sous Wi-Fi/Bluetooth, toujours au même endroit (hors "Plus de réglages") : c'est
         *  un réglage courant, pas secondaire. */
        /** Écran et Son dans un seul encadré. */
        Rectangle {
            id: slidersFrame
            width: parent.width
            visible: (Backlight.present || pill.audioSink !== null) && !pill.ccOn
            height: (Backlight.present || pill.audioSink !== null) ? slidersCol.implicitHeight : 0
            radius: Ui.shape(20) * pill.s
            color: "transparent"
            border.width: 0
            Column {
                id: slidersCol
                width: parent.width
                spacing: 8 * pill.s
            LongSliderTile { host: pill
                id: brightnessSliderTile
                width: parent.width
                visible: Backlight.present
                glyph: "sun"
                title: "Écran"
                chevron: true
                onChevronClicked: { IleBus.call("settingsPage", ["ecrans"]); pill.setWifiCardView(""); }
                value: Backlight.brightness
                onMoved: (v) => Devices.setBacklight(Math.round(v * 100))
            }
                Rectangle {
                    visible: false
                    x: 16 * pill.s
                    width: parent.width - 32 * pill.s
                    height: 1
                    color: Ui.flat ? "transparent" : Theme.hairSoft
                }
            LongSliderTile { host: pill
                id: volumeSliderTile
                width: parent.width
                visible: pill.audioSink !== null
                title: "Son"
                chevron: AudioApps.apps.length > 0
                chevronOpen: Flags.appVolOpen
                onChevronClicked: Flags.appVolOpen = !Flags.appVolOpen
                glyph: pill.audioMuted ? "speaker-off" : "speaker"
                on: !pill.audioMuted && pill.audioVolume >= 0.005
                value: pill.audioVolume
                // Même bascule que la touche muet (volume 0 / volume d'avant) : un second clic rétablit le son.
                onIconClicked: Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/appareils/toggle_output_mute.sh"])
                onMoved: (v) => { if (pill.audioSink && pill.audioSink.audio) { pill.audioSink.audio.muted = false; pill.audioSink.audio.volume = v; } }
            }
                Rectangle {
                    visible: false
                    x: 16 * pill.s
                    width: parent.width - 32 * pill.s
                    height: 1
                    color: Ui.flat ? "transparent" : Theme.hairSoft
                }
            /** Volume des applis : dans le même encadré que l'écran et le son. */
            Column {
                x: 14 * pill.s
                width: parent.width - 28 * pill.s
                visible: pill.audioSink !== null && AudioApps.apps.length > 0
                spacing: 6 * pill.s

                Item {
                    width: parent.width
                    height: 22 * pill.s
                    visible: false

                    Text {
                        id: appVolTitle
                        anchors.left: parent.left
                        anchors.leftMargin: 6 * pill.s
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Volume des applis"
                        color: appVolHead.containsMouse ? Theme.cream : Theme.faint
                        font.family: Theme.font
                        font.pixelSize: 10 * pill.s
                        font.weight: Font.DemiBold
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                    }
                    Text {
                        anchors.left: appVolTitle.right
                        anchors.leftMargin: 6 * pill.s
                        anchors.verticalCenter: parent.verticalCenter
                        text: AudioApps.apps.length
                        color: Theme.vermLit
                        font.family: Theme.font
                        font.pixelSize: 10 * pill.s
                        font.weight: Font.DemiBold
                        font.features: ({ "tnum": 1 })
                    }
                    // Replié : les icônes des applis, en pile, rappellent qui joue.
                    Row {
                        anchors.right: appVolChevron.left
                        anchors.rightMargin: 8 * pill.s
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: -4 * pill.s
                        opacity: Flags.appVolOpen ? 0 : 1
                        visible: opacity > 0.01
                        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                        Repeater {
                            model: AudioApps.apps.slice(0, 5)
                            delegate: Rectangle {
                                id: stackIc
                                required property var modelData
                                readonly property string src: AudioApps.icon(stackIc.modelData)
                                width: 18 * pill.s
                                height: 18 * pill.s
                                radius: width / 2
                                color: Theme.frameBg
                                border.width: 1
                                border.color: Theme.frameBorder
                                opacity: stackIc.modelData.audio && stackIc.modelData.audio.muted ? 0.45 : 1
                                Image {
                                    anchors.centerIn: parent
                                    width: 13 * pill.s
                                    height: 13 * pill.s
                                    visible: stackIc.src !== ""
                                    source: stackIc.src
                                    sourceSize: Qt.size(32, 32)
                                    asynchronous: true
                                }
                                GlyphIcon {
                                    anchors.centerIn: parent
                                    width: 10 * pill.s
                                    height: 10 * pill.s
                                    visible: stackIc.src === ""
                                    name: "music"
                                    color: Theme.iconDim
                                }
                            }
                        }
                    }
                    GlyphIcon {
                        id: appVolChevron
                        anchors.right: parent.right
                        anchors.rightMargin: 8 * pill.s
                        anchors.verticalCenter: parent.verticalCenter
                        width: 12 * pill.s
                        height: 12 * pill.s
                        name: "chevron-down"
                        color: appVolHead.containsMouse ? Theme.cream : Theme.faint
                        stroke: 2
                        rotation: Flags.appVolOpen ? 180 : 0
                        Behavior on rotation { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                    }
                    MouseArea {
                        id: appVolHead
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Flags.appVolOpen = !Flags.appVolOpen
                    }
                }

                Column {
                    width: parent.width
                    spacing: 6 * pill.s
                    clip: true
                    opacity: Flags.appVolOpen ? 1 : 0
                    height: Flags.appVolOpen ? implicitHeight : 0
                    visible: opacity > 0.01
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                    Behavior on height { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }
                    Repeater {
                        model: AudioApps.apps
                        delegate: AppVolumeRow { host: pill
                            required property var modelData
                            width: parent.width
                            node: modelData
                        }
                    }
                }
            }
                Item { width: 1; height: 0 }

            }
        }

        /** Volume du sink par défaut (Pipewire), même réglage que le
         *  fader du mixer. Même raison : toujours visible. */


        /** Sauvegarde USB en cours (voir BackupUsb) : lancement toujours
         *  manuel (terminal/alias, backup-usb.sh garde son propre flux
         *  Zenity/CLI) — l'île se contente d'afficher la progression,
         *  aucun déclencheur ici. Même carte passive que le rappel
         *  Jellyfin ci-dessus, mais barre indéterminée plutôt qu'un
         *  pourcentage — backup-usb.sh (rsync) ne rapporte pas
         *  d'avancement chiffré, juste l'étape en cours (label). */
        Rectangle {
            width: parent.width
            visible: BackupUsb.running
            height: visible ? (backupBody.implicitHeight + 20 * pill.s) : 0
            radius: Ui.shape(16) * pill.s
            color: Ui.slab(0.55)
            clip: true

            Column {
                id: backupBody
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10 * pill.s
                spacing: 6 * pill.s

                Text {
                    width: parent.width
                    text: "Sauvegarde USB"
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * pill.s
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: BackupUsb.label || "En cours…"
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * pill.s
                    elide: Text.ElideRight
                }

                Rectangle {
                    id: backupTrack
                    width: parent.width
                    height: 5 * pill.s
                    radius: height / 2
                    color: Theme.threadBg
                    clip: true

                    BarFill {
                        id: backupIndet
                        width: backupTrack.width * 0.35
                        height: parent.height
                        radius: parent.radius

                        SequentialAnimation on x {
                            loops: Animation.Infinite
                            running: BackupUsb.running
                            NumberAnimation { from: -backupIndet.width; to: backupTrack.width; duration: Motion.ms(1100); easing.type: Easing.InOutQuad }
                        }
                    }
                }
            }
        }

        /** Sauvegarde Obsidian → SanDisk en cours (voir ObsidianBackup) :
         *  même carte passive et même barre indéterminée que la sauvegarde
         *  USB ci-dessus, lancée à la main ou par le timer automatique. */
        Rectangle {
            width: parent.width
            visible: ObsidianBackup.running
            height: visible ? (obsBackupBody.implicitHeight + 20 * pill.s) : 0
            radius: Ui.shape(16) * pill.s
            color: Ui.slab(0.55)
            clip: true

            Column {
                id: obsBackupBody
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10 * pill.s
                spacing: 6 * pill.s

                Text {
                    width: parent.width
                    text: "Sauvegarde Obsidian"
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * pill.s
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                }
                Text {
                    width: parent.width
                    text: ObsidianBackup.label || "En cours…"
                    color: Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * pill.s
                    elide: Text.ElideRight
                }

                Rectangle {
                    id: obsBackupTrack
                    width: parent.width
                    height: 5 * pill.s
                    radius: height / 2
                    color: Theme.threadBg
                    clip: true

                    BarFill {
                        id: obsBackupIndet
                        width: obsBackupTrack.width * 0.35
                        height: parent.height
                        radius: parent.radius

                        SequentialAnimation on x {
                            loops: Animation.Infinite
                            running: ObsidianBackup.running
                            NumberAnimation { from: -obsBackupIndet.width; to: obsBackupTrack.width; duration: Motion.ms(1100); easing.type: Easing.InOutQuad }
                        }
                    }
                }
            }
        }

        /** Batterie : barre de charge, pourcentage et temps restant ; un clic
         *  ouvre le détail ([[BatterySurface]]). */
        Rectangle {
            id: ccBatt
            width: parent.width
            visible: false
            height: Battery.present ? 66 * pill.s : 0
            radius: Ui.shape(16) * pill.s
            color: Ui.slab(ccBattArea.containsMouse ? 0.75 : 0.55)
            border.width: 1
            border.color: Theme.frameBorder
            Behavior on color { ColorAnimation { duration: Motion.fast } }
            readonly property color battColor: Battery.pct >= 50 ? Theme.stateGood
                : (Battery.pct >= 30 ? Theme.stateMid : Theme.stateBad)

            MouseArea {
                id: ccBattArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: pill.setWifiCardView("battery")
            }
            Text {
                anchors.left: parent.left
                anchors.leftMargin: 16 * pill.s
                anchors.top: parent.top
                anchors.topMargin: 9 * pill.s
                text: "Batterie"
                color: Theme.subtle
                font.family: Theme.font
                font.pixelSize: 10 * pill.s
                font.weight: Font.DemiBold
            }
            Text {
                anchors.right: parent.right
                anchors.rightMargin: 16 * pill.s
                anchors.top: parent.top
                anchors.topMargin: 9 * pill.s
                text: Battery.charging ? ("En charge" + (Battery.hasTime ? " · " + Battery.timeStr : ""))
                    : (Battery.full ? "Pleine" : (Battery.hasTime ? Battery.timeStr + " restant" : ""))
                color: Theme.faint
                font.family: Theme.font
                font.pixelSize: 10 * pill.s
            }
            Row {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.leftMargin: 16 * pill.s
                anchors.rightMargin: 16 * pill.s
                anchors.bottomMargin: 12 * pill.s
                spacing: 10 * pill.s
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Battery.charging
                    width: 13 * pill.s
                    height: 13 * pill.s
                    name: "bolt"
                    color: ccBatt.battColor
                    stroke: 1.9
                }
                Rectangle {
                    id: ccBattTrack
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - (Battery.charging ? 23 : 0) * pill.s - ccBattPct.implicitWidth - 10 * pill.s
                    height: 10 * pill.s
                    radius: height / 2
                    color: Qt.alpha(Theme.cream, 0.1)
                    Rectangle {
                        width: Math.max(parent.height, parent.width * Math.max(0, Math.min(1, Battery.pct / 100)))
                        height: parent.height
                        radius: height / 2
                        color: ccBatt.battColor
                        Behavior on width { NumberAnimation { duration: Motion.standard; easing.type: Easing.OutCubic } }
                    }
                }
                Text {
                    id: ccBattPct
                    anchors.verticalCenter: parent.verticalCenter
                    text: Battery.pct + " %"
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 11.5 * pill.s
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
            }
        }

        NotifPanel { host: pill
            width: parent.width
            visible: !pill.ccOn && Notifs.groups.length > 0
        }

        /** Trays (icônes StatusNotifier + apps scratchpad en cours) : pied
         *  de carte, tout petit et très estompé, plein au survol.
         *  Hauteur nulle tant qu'il n'y a rien à montrer. */
        Row {
            id: footTrays
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6 * pill.s
            visible: trayFoot.trayItems.length > 0 || scratchFoot.visibleApps.length > 0
            opacity: trayHover.hovered ? 1 : 0.4
            Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            HoverHandler { id: trayHover }

            Tray {
                id: trayFoot
                anchors.verticalCenter: parent.verticalCenter
                s: pill.s * 0.85
                barWindow: pill.barWindow
                width: implicitWidth
                height: implicitHeight
            }
            ScratchpadTray {
                id: scratchFoot
                anchors.verticalCenter: parent.verticalCenter
                s: pill.s * 0.85
                width: implicitWidth
                height: implicitHeight
            }
        }
    }
}
