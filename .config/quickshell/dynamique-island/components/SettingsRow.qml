pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * One settings line: an optional leading kanji, a name and an optional faint sub
 * caption on the left, and a control slot on the right, capped by a single bottom
 * hairline. `control` is the default slot for the toggle, segmented control or
 * chevron. `surface` wires hover and activation back to the owning settings
 * surface so the soul seam tracks the focused row; scale derives from it.
 */
Item {
    id: srow

    property var surface: null
    property string glyph: ""
    property string icon: ""
    property string iconSource: ""
    property string name: ""
    property string sub: ""
    /** Infobulle « i » (fenêtre Réglages) : seulement pour l'essentiel (conséquence, risque, comportement peu évident). Sans `info`, pas d'icône. */
    property string info: ""
    /** Réglage de l'île (clé de Flags) modifié par cette ligne : un point d'accent s'affiche quand il diffère de sa valeur
     *  d'origine (SettingsHint.defaults) ; un clic sur le point la rétablit (22/12/2026). Posé par annoter-flags.py. */
    property string flag: ""
    readonly property var flagDefault: srow.flag.length > 0 ? SettingsHint.defaults[srow.flag] : undefined
    readonly property bool modified: {
        if (!srow.tiled || srow.flagDefault === undefined) return false;
        var v = Flags[srow.flag];
        if (v === undefined) return false;
        if (typeof v === "number" && typeof srow.flagDefault === "number") return Math.abs(v - srow.flagDefault) > 1e-6;
        return v !== srow.flagDefault;
    }
    function shownDefault() {
        var d = srow.flagDefault;
        if (d === true) return "activé";
        if (d === false) return "désactivé";
        if (d === "") return "vide";
        return String(d);
    }
    /** Fenêtre Réglages : état ou précision courte affichée sous le nom (ex. « Clé prête · 3 instantanés »). */
    property string status: ""
    property bool last: false
    property bool captionOnFocus: false
    /** Non disponible dans le style actuel : ligne grisée et inerte (l'infobulle dit pourquoi). */
    property bool disabled: false
    /** Surlignage bref après une recherche qui mène à cette ligne. */
    property bool flash: false
    property string disabledHint: ""
    default property alias control: controlSlot.data
    /** Clic droit sur la ligne (ex. épingler un raccourci). */
    signal rightClicked()

    readonly property real s: srow.surface ? srow.surface.s : 1
    readonly property bool focused: srow.surface ? srow.surface.focusRowItem === srow : false

    width: parent ? parent.width : 0
    opacity: srow.disabled ? 0.4 : 1
    // Fenêtre Réglages : hauteur minimale commune, pour que toutes les lignes aient le même rythme.
    height: srow.surface === null ? (srow.stacked ? Math.max(Ui.rowMin, textCol.implicitHeight + controlSlot.childrenRect.height + (Ui.material ? 30 : 24)) : Math.max(Ui.rowMin, Math.max(textCol.implicitHeight, controlSlot.childrenRect.height) + (Ui.material ? 20 : 14)))
        : Math.max(Math.max(textCol.implicitHeight, controlSlot.childrenRect.height) + 12 * srow.s, (Ui.bold && srow.icon.length > 0) ? 42 * srow.s : 0)

    // Ligne indisponible : capte les clics pour qu'aucun contrôle ne réagisse.
    MouseArea {
        anchors.fill: parent
        z: 50
        enabled: srow.disabled
        hoverEnabled: srow.disabled
        acceptedButtons: Qt.AllButtons
    }

    HoverHandler {
        id: srowHover
        onHoveredChanged: {
            if (srow.surface) srow.surface.reportRowHover(srow, hovered);
            // Fenêtre Réglages : l'explication de la ligne apparaît dans la bande d'aide du bas.
            else SettingsHint.set(srow, hovered ? srow.info : "");
        }
    }

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 3 * srow.s
        anchors.bottomMargin: 3 * srow.s
        radius: srow.tiled ? (Ui.material ? 16 : 13) : 9 * srow.s
        // Material (fenêtre Réglages) : couche d'état M3 (8 % de la couleur du texte) au survol, comme Android (22/12/2026).
        color: (srowHover.hovered || srow.focused) ? (srow.tiled && Ui.material ? Ui.stateLayer(Theme.cream, true, false) : Theme.frameBg) : "transparent"
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 3 * srow.s
        anchors.bottomMargin: 3 * srow.s
        radius: srow.tiled ? (Ui.material ? 16 : 13) : 9 * srow.s
        color: Theme.vermLit
        opacity: srow.flash ? 0.25 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(350) } }
    }
    Timer { running: srow.flash; interval: 1800; onTriggered: srow.flash = false }
    Component.onDestruction: SettingsHint.set(srow, "")

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (m) => {
            if (m.button === Qt.RightButton) srow.rightClicked();
            else if (srow.surface) srow.surface.activateRow(srow);
        }
    }


    /** Fenêtre Réglages (pas de surface de l'île) : l'icône est posée sur une pastille
     *  de la couleur de la catégorie ; sinon l'icône nue d'origine. */
    readonly property bool tiled: srow.surface === null
    /** Ligne étroite (fenêtre réduite) et contrôle large : le contrôle passe sous le libellé au lieu de l'écraser. */
    readonly property bool stacked: srow.tiled && srow.width < 500 && controlSlot.childrenRect.width > (srow.width - (Ui.material ? 56 : 48)) * 0.5
    Rectangle {
        id: riTile
        anchors.left: parent.left
        anchors.leftMargin: srow.tiled ? 10 : 10 * srow.s
        anchors.verticalCenter: parent.verticalCenter
        // Fenêtre Réglages : pastille d'icône ; île en Material : pastille ronde tonale (couleur générée) derrière l'icône.
        visible: (srow.tiled || Ui.bold) && ri.visible
        width: srow.tiled ? (Ui.material ? 34 : 26) : 32 * srow.s
        height: width
        radius: srow.tiled ? (Ui.material ? width / 2 : 10) : width / 2
        color: srow.tiled ? Qt.alpha(Ui.accent, srow.focused || srowHover.hovered ? 0.28 : (Ui.material ? 0.16 : 0.20)) : (srow.focused || srowHover.hovered ? Ui.badgeHover : Ui.badge)
        border.width: Ui.liquid ? 1 : 0
        border.color: srow.tiled ? Qt.rgba(1, 1, 1, 0.18) : Ui.tileEdge
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }
    GlyphIcon {
        id: ri
        anchors.horizontalCenter: riTile.visible ? riTile.horizontalCenter : undefined
        anchors.left: riTile.visible ? undefined : parent.left
        anchors.leftMargin: 14 * srow.s
        anchors.verticalCenter: parent.verticalCenter
        visible: srow.icon.length > 0 && srow.iconSource.length === 0
        width: (srow.tiled ? 17 : 17) * srow.s
        height: width
        name: srow.icon
        color: srow.tiled ? Ui.accent : (Ui.bold ? Theme.vermLit : (srow.focused ? Theme.cream : Theme.subtle))
        stroke: 1.8
    }

    Image {
        id: rimg
        anchors.left: parent.left
        anchors.leftMargin: srow.tiled ? 14 : 12 * srow.s
        anchors.verticalCenter: parent.verticalCenter
        visible: srow.iconSource.length > 0
        width: srow.tiled ? 22 : 21 * srow.s
        height: srow.tiled ? 22 : 21 * srow.s
        sourceSize: Qt.size(42, 42)
        source: srow.iconSource
        asynchronous: true
    }

    Column {
        id: textCol
        // Fenêtre Réglages : texte toujours à la même abscisse (pastille d'icône ou logo d'appli), alignée d'une ligne à l'autre.
        anchors.left: (srow.tiled && (rimg.visible || ri.visible)) ? parent.left : (rimg.visible ? rimg.right : ri.visible ? ri.right : parent.left)
        anchors.leftMargin: (srow.tiled && (rimg.visible || ri.visible)) ? (Ui.material ? 56 : 48) : ((rimg.visible || ri.visible) ? 13 * srow.s : 12 * srow.s)
        anchors.right: controlSlot.left
        anchors.rightMargin: 14 * srow.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: srow.tiled ? 6 : 5 * srow.s

        Row {
            width: parent.width
            spacing: 6
            Text {
                text: srow.name
                width: Math.min(implicitWidth, parent.width - (infoIcon.visible ? 22 : 0) - (modDot.visible ? 15 : 0))
                elide: Text.ElideRight
                color: Theme.cream
                font.family: srow.tiled ? Theme.fontUi : Theme.font
                font.pixelSize: 12.5 * srow.s
                font.weight: Font.DemiBold
                anchors.verticalCenter: parent.verticalCenter
            }
            /** Fenêtre Réglages : la phrase d'explication est dans une petite icône « i » (infobulle au survol). */
            GlyphIcon {
                id: infoIcon
                anchors.verticalCenter: parent.verticalCenter
                visible: srow.tiled && (srow.info.length > 0 || (srow.disabled && srow.disabledHint.length > 0))
                width: 14
                height: 14
                name: "info"
                color: infoHover.hovered ? Theme.cream : Theme.subtle
                stroke: 1.8
                HoverHandler { id: infoHover }
                InfoTip {
                    anchors.fill: parent
                    title: srow.disabled && srow.disabledHint.length > 0 ? srow.disabledHint : srow.name
                    desc: srow.info
                    show: infoHover.hovered
                }
            }
            // Réglage modifié : point d'accent ; survol = valeur d'origine dans la bande d'aide, clic = la rétablir.
            Rectangle {
                id: modDot
                anchors.verticalCenter: parent.verticalCenter
                visible: srow.modified
                width: 7
                height: 7
                radius: 3.5
                color: dotArea.containsMouse ? Theme.cream : Ui.accent
                Behavior on color { ColorAnimation { duration: Motion.fast } }
                MouseArea {
                    id: dotArea
                    anchors.fill: parent
                    anchors.margins: -6
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: SettingsHint.set(modDot, "Modifié · clic sur le point : revenir à la valeur d'origine (" + srow.shownDefault() + ")")
                    onExited: SettingsHint.set(modDot, "")
                    onClicked: { Flags[srow.flag] = srow.flagDefault; SettingsHint.set(modDot, ""); }
                }
            }
        }
        Text {
            width: parent.width
            visible: srow.tiled ? srow.status.length > 0 : (srow.sub.length > 0 && (!srow.captionOnFocus || srow.focused || srowHover.hovered))
            text: srow.tiled ? srow.status : srow.sub
            elide: srow.tiled ? Text.ElideRight : Text.ElideNone
            color: Theme.faint
            font.family: srow.tiled ? Theme.fontUi : Theme.font
            font.pixelSize: 10.5 * srow.s
            wrapMode: srow.tiled ? Text.NoWrap : Text.WordWrap
            lineHeight: 1.2
        }
    }

    Item {
        id: controlSlot
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: childrenRect.width
        height: implicitHeight
        implicitHeight: {
            var h = 0;
            for (var i = 0; i < children.length; i++) {
                var c = children[i];
                if (c.height > h) h = c.height;
            }
            return h;
        }
    }

    states: State {
        name: "stacked"
        when: srow.stacked
        AnchorChanges { target: textCol; anchors.verticalCenter: undefined; anchors.top: srow.top; anchors.right: srow.right }
        PropertyChanges { target: textCol; anchors.rightMargin: 12; anchors.topMargin: 11 }
        AnchorChanges { target: controlSlot; anchors.right: undefined; anchors.verticalCenter: undefined; anchors.left: textCol.left; anchors.top: textCol.bottom }
        PropertyChanges { target: controlSlot; anchors.topMargin: 8 }
    }

    Rectangle {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        height: 1
        color: Theme.hairSoft
        visible: !srow.last && !(srow.tiled && Ui.material)
    }
}
