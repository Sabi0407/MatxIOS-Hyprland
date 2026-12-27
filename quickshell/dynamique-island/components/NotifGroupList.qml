pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Widgets
import "../Singletons"

/**
 * Liste de notifications groupées par application, partagée par le centre
 * (NotifCenter) et le bloc de notifications du centre de contrôle (Pill). Une carte par appli : en-tête (icône, nom,
 * nombre, sourdine en option, effacer, repli) puis ses notifications
 * dépliées par défaut (repliées dans la carte wifi), chacune avec un titre et un texte sur deux lignes.
 * Les critiques passent devant, marquées d'un liseré vermillon. Toute la
 * logique (groupes, coalescing, dismiss) vit dans Notifs.
 */
Item {
    id: list

    property real s: 1
    property real maxHeight: 340 * s
    property bool showMute: false
    /** Version « à plat » (carte wifi) : pas de carte dans la carte, juste un
     *  filet fin entre deux applis, pour se fondre dans la tuile qui l'entoure. */
    property bool flat: false
    /** Applis dépliées d'office ? (non dans la carte wifi : un clic les ouvre).
     *  L'état de la carte wifi est gardé à part de celui du centre. */
    property bool defaultExpanded: !flat && !Flags.notifFoldGroups
    readonly property string foldKey: flat ? "wifi:" : ""
    /** Filtre : "all" | "messages" | "systeme" | "medias". */
    property string category: "all"
    readonly property var shownGroups: Notifs.groups.filter(function (g) {
        return list.category === "all" || Notifs.categoryOf(g.app, g.newest ? g.newest.desktopEntry : "") === list.category;
    })

    /** Mise en page selon la largeur : étroit = pas de pastille d'icône ni d'heure, marges réduites ; large = aperçus plus longs. */
    readonly property bool narrow: width < 200 * s
    /** Très étroit (3 colonnes) : icône et nom de l'appli seulement, sans aperçu. */
    readonly property bool tiny: width < 150 * s
    readonly property bool bare: narrow && !tiny
    readonly property bool wide: width >= 300 * s
    /** Verre liquide : une carte par appli, les plus anciennes dépassent dessous (pile iOS) et un balayage écarte. */
    readonly property bool stacked: Ui.liquid && !tiny

    /** Conversation dont le choix de durée « Couper » est ouvert (clé du groupe) ; gardé ici car les cartes sont recréées à chaque message. */
    property string mutingKey: ""
    signal entryActivated()
    signal rowHovered(Item item, bool hovered)

    implicitHeight: Math.min(Math.max(flick.contentHeight, 26 * s), maxHeight)
    height: implicitHeight

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: col.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        onContentHeightChanged: returnToBounds()

        Column {
            id: col
            width: flick.width
            spacing: list.flat ? (list.stacked ? 8 : 6) * list.s : 8 * list.s

            Repeater {
                model: list.shownGroups

                delegate: Column {
                    id: cw
                    required property var modelData
                    required property int index
                    width: col.width
                    spacing: list.stacked ? 0 : 4 * list.s

                    Rectangle {
                        visible: list.flat && !list.stacked && cw.index > 0
                        x: 10 * list.s
                        width: cw.width - 20 * list.s
                        height: 1
                        color: Ui.flat ? "transparent" : Theme.hair
                    }

                Rectangle {
                    id: card
                    readonly property var modelData: cw.modelData
                    readonly property string app: modelData.app
                    /** Conversation (messageries, voir Notifs.groups) : « Signal · Maman » ; "" pour les autres applis. */
                    readonly property string conv: modelData.conv || ""
                    readonly property string gkey: modelData.key || modelData.app
                    readonly property bool expanded: Notifs.isExpanded(list.foldKey + gkey, list.defaultExpanded)

                    width: col.width
                    height: cardCol.implicitHeight + 6 * list.s
                    radius: 16 * list.s
                    color: list.stacked ? Ui.tileOff : (list.flat ? "transparent" : Ui.slab(0.4))
                    border.width: list.flat && !list.stacked ? 0 : 1
                    border.color: Ui.liquid ? Ui.tileEdge : Qt.alpha(Theme.border, 0.55)
                    clip: list.stacked
                    scale: list.stacked && headArea.pressed && headSwipe.dx === 0 ? 0.975 : 1
                    Behavior on scale { NumberAnimation { duration: Motion.ms(220); easing.type: Easing.OutBack } }

                    // Le rebond ne sert qu'au dépliage demandé : la liste recrée ses cartes à chaque notification.
                    property bool toggling: false
                    Behavior on height {
                        enabled: card.toggling
                        NumberAnimation { duration: Motion.ms(320); easing.type: Easing.OutBack; easing.overshoot: 0.9 }
                    }
                    Timer { id: toggleDone; interval: Motion.ms(360); onTriggered: card.toggling = false }
                    function toggle() {
                        card.toggling = list.stacked;
                        toggleDone.restart();
                        Notifs.toggleExpanded(list.foldKey + card.gkey, list.defaultExpanded);
                    }

                    Column {
                        id: cardCol
                        x: 0
                        y: 3 * list.s
                        width: card.width
                        spacing: 0

                        Item {
                            id: head
                            width: parent.width
                            // Panneau de contrôle : la ligne grandit avec l'aperçu (message sur deux lignes).
                            height: list.flat ? Math.max(44 * list.s, 34 * list.s + (preview.visible ? preview.implicitHeight : 0)) : (list.stacked ? 44 : 38) * list.s
                            transform: Translate { x: headSwipe.dx }

                            Rectangle {
                                anchors.fill: parent
                                anchors.leftMargin: 3 * list.s
                                anchors.rightMargin: 3 * list.s
                                radius: 12 * list.s
                                color: headHover.hovered ? Theme.frameBg : "transparent"
                            }

                            HoverHandler {
                                id: headHover
                                onHoveredChanged: list.rowHovered(head, hovered)
                            }

                            MouseArea {
                                id: headArea
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: card.toggle()
                            }

                            ClippingRectangle {
                                id: tile
                                visible: !list.bare
                                anchors.left: parent.left
                                anchors.leftMargin: 10 * list.s
                                anchors.verticalCenter: parent.verticalCenter
                                width: 24 * list.s
                                height: 24 * list.s
                                readonly property string glyph: Notifs.glyphFor(card.modelData.newest)
                                radius: width / 2
                                color: glyph.length ? Qt.alpha(Theme.vermLit, 0.16) : Ui.slab(1)
                                border.width: 1
                                border.color: glyph.length ? Qt.alpha(Theme.vermLit, 0.28) : Theme.border

                                Image {
                                    id: tileImg
                                    anchors.fill: parent
                                    readonly property bool avatar: Notifs.avatarOf(card.modelData.newest).length > 0
                                    anchors.margins: avatar ? 0 : 4 * list.s
                                    source: Notifs.iconFor(card.modelData.newest)
                                    sourceSize.width: 48
                                    sourceSize.height: 48
                                    fillMode: avatar ? Image.PreserveAspectCrop : Image.PreserveAspectFit
                                    smooth: true
                                    asynchronous: true
                                    visible: source.toString().length > 0 && status !== Image.Error   // photo d'une notification fermée : plus fournie, retour au pictogramme
                                }
                                GlyphIcon {
                                    forceMaterial: true
                                    anchors.centerIn: parent
                                    visible: !tileImg.visible
                                    width: 13 * list.s
                                    height: 13 * list.s
                                    name: tile.glyph.length ? tile.glyph : "bell"
                                    color: Theme.vermLit
                                    stroke: 1.8
                                }
                            }

                            Row {
                                id: nameRow
                                anchors.left: list.bare ? parent.left : tile.right
                                anchors.leftMargin: (list.bare ? 12 : 9) * list.s
                                anchors.right: list.tiny ? parent.right : headRight.left
                                anchors.rightMargin: (list.tiny ? 6 : 8) * list.s
                                anchors.top: parent.top
                                anchors.topMargin: (list.flat ? 8 : 6) * list.s
                                spacing: 6 * list.s

                                Text {
                                    width: Math.min(implicitWidth, nameRow.width)
                                    text: card.conv.length ? card.app + " · " + card.conv : card.app
                                    color: Theme.cream
                                    font.family: Theme.font
                                    font.pixelSize: (list.flat ? 12.5 : 11.5) * list.s
                                    font.weight: Font.DemiBold
                                    elide: Text.ElideRight
                                }
                            }

                            Text {
                                id: preview
                                visible: !list.tiny
                                anchors.left: list.bare ? parent.left : tile.right
                                anchors.leftMargin: (list.bare ? 12 : 9) * list.s
                                anchors.right: headRight.left
                                anchors.rightMargin: 8 * list.s
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: (list.flat ? 8 : 6) * list.s
                                // Déplié : l'âge est déjà sur chaque notification → rien ici.
                                // Replié : aperçu de la dernière.
                                text: card.expanded
                                    ? (card.modelData.count > 1 ? card.modelData.count + " notifications" : "")
                                    : (card.modelData.preview ? (Notifs.hiddenFor(card.app) ? "Contenu masqué"
                                        : (list.flat && card.modelData.preview.summary && card.modelData.preview.body
                                            ? card.modelData.preview.summary + " — " + card.modelData.preview.body
                                            : (card.modelData.preview.summary || card.modelData.preview.body || ""))) : "")
                                color: list.flat ? Theme.subtle : Theme.faint
                                font.family: Theme.font
                                font.pixelSize: (list.flat ? 11 : 10) * list.s
                                wrapMode: list.flat ? Text.Wrap : Text.NoWrap
                                elide: Text.ElideRight
                                maximumLineCount: list.flat ? ((list.narrow || list.wide) ? 3 : 2) : 1
                                textFormat: Text.PlainText
                            }

                            Row {
                                id: headRight
                                visible: !list.tiny
                                anchors.right: parent.right
                                anchors.rightMargin: 12 * list.s
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 9 * list.s

                                /** Mode réduit : le nombre de notifications de l'appli (déplié, il est écrit sous le nom). */
                                Rectangle {
                                    visible: !card.expanded && card.modelData.count > 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.max(height, countText.implicitWidth + 10 * list.s)
                                    height: 16 * list.s
                                    radius: height / 2
                                    color: Qt.alpha(Theme.vermLit, 0.18)
                                    Text {
                                        id: countText
                                        anchors.centerIn: parent
                                        text: card.modelData.count
                                        color: Theme.vermLit
                                        font.family: Theme.font
                                        font.pixelSize: 10 * list.s
                                        font.weight: Font.DemiBold
                                        font.features: { "tnum": 1 }
                                    }
                                }

                                GlyphIcon {
                                    visible: list.showMute
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12 * list.s
                                    height: 12 * list.s
                                    name: Notifs.isAppMuted(card.app) ? "speaker-off" : "speaker"
                                    color: Notifs.isAppMuted(card.app) ? Theme.vermLit
                                        : (muteArea.containsMouse ? Theme.cream : Theme.iconDim)
                                    stroke: 1.8

                                    Tooltip {
                                        s: list.s
                                        placement: "below"
                                        title: Notifs.isAppMuted(card.app) ? "Réactiver le son" : "Mettre en sourdine"
                                        show: muteArea.containsMouse
                                    }

                                    MouseArea {
                                        id: muteArea
                                        anchors.fill: parent
                                        anchors.margins: -6 * list.s
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Notifs.toggleMuteApp(card.app)
                                    }
                                }

                                // Conversation : couper (au survol) ; déjà coupée, le haut-parleur barré reste visible et un clic la rétablit.
                                GlyphIcon {
                                    id: convMute
                                    readonly property bool on: Notifs.isConvMuted(card.gkey)
                                    visible: card.conv.length > 0 && !list.narrow
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 12 * list.s
                                    height: 12 * list.s
                                    opacity: on || headHover.hovered || list.mutingKey === card.gkey ? 1 : 0
                                    name: "speaker-off"
                                    color: on ? Theme.vermLit : (convMuteArea.containsMouse ? Theme.cream : Theme.dim)
                                    stroke: 1.8
                                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                                    Tooltip {
                                        s: list.s
                                        placement: "below"
                                        title: convMute.on ? "Coupée " + Notifs.muteLabel(card.gkey) + " · rétablir" : "Couper la conversation"
                                        show: convMuteArea.containsMouse
                                    }

                                    MouseArea {
                                        id: convMuteArea
                                        anchors.fill: parent
                                        anchors.margins: -6 * list.s
                                        enabled: convMute.on || headHover.hovered
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            if (convMute.on) Notifs.setConvMute(card.gkey, -1);
                                            else list.mutingKey = list.mutingKey === card.gkey ? "" : card.gkey;
                                        }
                                    }
                                }

                                GlyphIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 11 * list.s
                                    height: 11 * list.s
                                    opacity: headHover.hovered ? 1 : 0
                                    name: "close"
                                    color: appXArea.containsMouse ? Theme.cream : Theme.dim
                                    stroke: 1.9
                                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }

                                    MouseArea {
                                        id: appXArea
                                        anchors.fill: parent
                                        anchors.margins: -6 * list.s
                                        enabled: headHover.hovered
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Notifs.dismissGroup(card.app, card.conv)
                                    }
                                }

                                GlyphIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: 11 * list.s
                                    height: 11 * list.s
                                    name: card.expanded ? "chevron-up" : "chevron-down"
                                    color: Theme.faint
                                    stroke: 2
                                }
                            }

                            // Pile repliée : écarter efface toutes les notifications de l'appli.
                            SwipeAway {
                                id: headSwipe
                                s: list.s
                                active: list.stacked && !card.expanded
                                label: card.modelData.count > 1 ? "Tout effacer" : "Effacer"
                                onDismissed: Notifs.dismissGroup(card.app, card.conv)
                            }
                        }

                        MuteChips {
                            visible: card.conv.length > 0 && list.mutingKey === card.gkey
                            x: 43 * list.s
                            width: cardCol.width - x - 12 * list.s
                            topPadding: 2 * list.s
                            bottomPadding: 6 * list.s
                            s: list.s
                            conv: card.gkey
                            onDone: list.mutingKey = ""
                        }

                        Repeater {
                            model: card.modelData.criticals

                            delegate: EntryRow {
                                required property var modelData
                                width: cardCol.width
                                s: list.s
                                entry: modelData
                                critical: true
                            }
                        }

                        Repeater {
                            model: card.expanded ? card.modelData.entries : []

                            delegate: EntryRow {
                                required property var modelData
                                width: cardCol.width
                                s: list.s
                                entry: modelData
                                critical: false
                            }
                        }
                    }
                }

                // Les plus anciennes dépassent sous la carte : un bord arrondi par notification cachée, deux au plus.
                Repeater {
                    model: list.stacked && !card.expanded
                        ? Math.max(0, Math.min(2, card.modelData.count - card.modelData.criticals.length - 1)) : 0

                    delegate: Item {
                        id: peek
                        required property int index
                        width: cw.width
                        height: 6 * list.s
                        clip: true

                        Rectangle {
                            x: (peek.index + 1) * 10 * list.s
                            y: peek.height - height
                            width: peek.width - 2 * x
                            height: 26 * list.s
                            radius: 13 * list.s
                            color: Qt.rgba(1, 1, 1, peek.index === 0 ? 0.08 : 0.045)
                            border.width: 1
                            border.color: Qt.rgba(1, 1, 1, peek.index === 0 ? 0.15 : 0.09)
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: card.toggle()
                        }
                    }
                }
                }
            }
        }
    }

    WheelScroller {
        anchors.fill: parent
        s: list.s
        flick: flick
        passHorizontal: list.stacked
    }

    /** Une notification : titre, texte sur deux lignes, vignette si la notif
     *  en porte une, âge qui laisse place à ✕ au survol.
     *  Clic = ouvrir l'appli, actions non-default en pastilles, réponse en
     *  ligne quand l'appli la propose. Un filet sépare deux notifs d'une
     *  même appli. */
    component EntryRow: Column {
        id: er
        property real s: 1
        property var entry
        property bool critical: false

        readonly property var extraActions: (entry && entry.n && entry.n.actions)
            ? entry.n.actions.filter(function(a) { return a.identifier !== "default" && a.text.length > 0; })
            : []
        readonly property bool canReply: !!(entry && entry.n && entry.n.hasInlineReply)
        readonly property bool hidden: Notifs.hiddenFor(entry && entry.n ? entry.n.appName : "")
        readonly property bool hasThumb: !!(entry && entry.n && entry.n.image && entry.n.image.length > 0
            && Notifs.iconFor(entry.n).length > 0 && entry.n.image.indexOf("image://icon/") !== 0)
        readonly property real inset: (list.narrow ? 14 : 43) * s

        spacing: 3 * s

        Item {
            id: main
            width: parent.width
            height: Math.max((list.flat ? 40 : 34) * er.s, textCol.implicitHeight + (list.flat ? 16 : 12) * er.s)
            transform: Translate { x: rowSwipe.dx }
            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 3 * er.s
                anchors.rightMargin: 3 * er.s
                radius: 12 * er.s
                color: rowHover.hovered ? Theme.frameBg : "transparent"
            }

            HoverHandler {
                id: rowHover
                onHoveredChanged: list.rowHovered(main, hovered)
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: (mouse) => {
                    // Clic droit : copie le texte (24/12/2026).
                    if (mouse.button === Qt.RightButton) { Notifs.copyText(er.entry ? er.entry.n : null); return; }
                    Notifs.activateEntry(er.entry);
                    list.entryActivated();
                }
            }


            Rectangle {
                visible: er.critical
                anchors.left: parent.left
                anchors.leftMargin: 6 * er.s
                anchors.verticalCenter: parent.verticalCenter
                width: 2.5 * er.s
                height: parent.height - 14 * er.s
                radius: 999
                color: Theme.vermLit
            }

            Image {
                id: thumb
                visible: er.hasThumb
                anchors.left: parent.left
                anchors.leftMargin: er.inset
                anchors.verticalCenter: parent.verticalCenter
                width: 26 * er.s
                height: 26 * er.s
                source: er.hasThumb ? Notifs.iconFor(er.entry.n) : ""
                sourceSize.width: 52
                sourceSize.height: 52
                fillMode: Image.PreserveAspectCrop
                smooth: true
                asynchronous: true
            }

            Column {
                id: textCol
                anchors.left: thumb.visible ? thumb.right : parent.left
                anchors.leftMargin: thumb.visible ? 8 * er.s : er.inset
                anchors.right: tail.left
                anchors.rightMargin: 8 * er.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: (list.flat ? 3 : 1) * er.s

                Text {
                    width: parent.width
                    visible: text.length > 0
                    text: er.hidden ? (Notifs.isMessenger(er.entry.n) ? "Nouveau message" : "Nouvelle notification")
                        : ((er.entry.resolved ? "Résolu · " : "") + (er.entry.n.summary || ""))
                    color: er.critical ? Theme.vermLit : Theme.cream
                    font.family: Theme.font
                    font.pixelSize: (list.flat ? 12 : 10.5) * er.s
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
                    maximumLineCount: 1
                    textFormat: Text.PlainText
                }

                Text {
                    width: parent.width
                    visible: text.length > 0
                    text: er.hidden ? "Contenu masqué" : ((er.entry.n.body || "")
                        + (er.entry.sources && er.entry.sources.length > 1 ? "\n" + er.entry.sources.join(" + ") : ""))
                    color: list.flat ? Qt.alpha(Theme.cream, 0.88) : Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: (list.flat ? 11 : 10) * er.s
                    lineHeight: list.flat ? 1.12 : 1.0
                    wrapMode: Text.Wrap
                    elide: Text.ElideRight
                    maximumLineCount: list.flat ? 3 : 2
                    textFormat: Text.PlainText
                }
            }

            Row {
                id: tail
                anchors.right: parent.right
                anchors.rightMargin: 12 * er.s
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6 * er.s

                /** Doublons fusionnés (même incident vu par plusieurs sources) : ×N, sources au survol dans le texte. */
                Rectangle {
                    visible: er.entry.count > 1 && !er.hidden
                    anchors.verticalCenter: parent.verticalCenter
                    height: 16 * er.s
                    width: dupLbl.implicitWidth + 12 * er.s
                    radius: height / 2
                    color: Qt.alpha(Theme.vermLit, 0.20)
                    Text {
                        id: dupLbl
                        anchors.centerIn: parent
                        text: "×" + er.entry.count
                        color: Theme.vermLit
                        font.family: Theme.font
                        font.pixelSize: 10 * er.s
                        font.weight: Font.DemiBold
                    }
                }

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: list.narrow ? 11 * er.s : Math.max(ageText.implicitWidth, 11 * er.s)
                    height: 14 * er.s

                    Text {
                        id: ageText
                        visible: !list.narrow
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        opacity: rowHover.hovered ? 0 : 1
                        text: Notifs.ageLabel(er.entry.n)
                        color: list.flat ? Theme.subtle : Theme.faint
                        font.family: Theme.font
                        font.pixelSize: (list.flat ? 10 : 10) * er.s
                        font.features: { "tnum": 1 }
                    }

                    GlyphIcon {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 11 * er.s
                        height: 11 * er.s
                        opacity: rowHover.hovered ? 1 : 0
                        name: "close"
                        color: xArea.containsMouse ? Theme.cream : Theme.dim
                        stroke: 1.9

                        MouseArea {
                            id: xArea
                            anchors.fill: parent
                            anchors.margins: -6 * er.s
                            enabled: rowHover.hovered
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Notifs.dismissEntry(er.entry)
                        }
                    }
                }
            }

            SwipeAway {
                id: rowSwipe
                s: er.s
                active: list.stacked
                onDismissed: Notifs.dismissEntry(er.entry)
            }
        }


        Row {
            visible: er.extraActions.length > 0
            leftPadding: er.inset
            bottomPadding: 3 * er.s
            spacing: 6 * er.s

            Repeater {
                model: er.extraActions

                delegate: Rectangle {
                    id: actPill
                    required property var modelData

                    height: 21 * er.s
                    width: actLabel.implicitWidth + 18 * er.s
                    radius: 999
                    color: actArea.containsMouse ? Ui.slab(1) : Ui.slab(0.6)
                    border.width: 1
                    border.color: Theme.border

                    Text {
                        id: actLabel
                        anchors.centerIn: parent
                        text: actPill.modelData.text
                        color: Theme.subtle
                        font.family: Theme.font
                        font.pixelSize: 10 * er.s
                        font.weight: Font.DemiBold
                    }

                    transform: PressScale { item: actPill; pressed: actArea.pressed }
                    MouseArea {
                        id: actArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: actPill.modelData.invoke()
                    }
                }
            }
        }

        HomelabActions {
            s: er.s
            notif: er.entry.n
            leftPadding: er.inset
            bottomPadding: 3 * er.s
            onUsed: list.entryActivated()
        }

        Item {
            visible: er.canReply
            x: er.inset
            width: parent.width - er.inset - 12 * er.s
            height: visible ? 30 * er.s : 0

            TextField {
                id: replyField
                anchors.left: parent.left
                anchors.right: sendBtn.left
                anchors.rightMargin: 6 * er.s
                anchors.verticalCenter: parent.verticalCenter
                height: 26 * er.s
                placeholderText: er.entry.n.inlineReplyPlaceholder || "Répondre…"
                color: Theme.cream
                font.family: Theme.font
                font.pixelSize: 10 * er.s
                background: Rectangle {
                    radius: height / 2
                    color: Theme.tileBg
                    border.width: 1
                    border.color: replyField.activeFocus ? Theme.vermDim : Theme.border
                }
                leftPadding: 8 * er.s
                rightPadding: 8 * er.s
                onAccepted: {
                    if (text.length === 0) return;
                    er.entry.n.sendInlineReply(text);
                    text = "";
                }
            }

            GlyphIcon {
                id: sendBtn
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: 16 * er.s
                height: 16 * er.s
                name: "return"
                color: sendArea.containsMouse ? Theme.cream : Theme.vermLit
                stroke: 1.8

                MouseArea {
                    id: sendArea
                    anchors.fill: parent
                    anchors.margins: -6 * er.s
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (replyField.text.length === 0) return;
                        er.entry.n.sendInlineReply(replyField.text);
                        replyField.text = "";
                    }
                }
            }
        }
    }
}
