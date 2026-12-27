pragma ComponentBehavior: Bound

import QtQuick
import "../Singletons"

/**
 * One settings line: an optional leading kanji, a name and an optional faint sub
 * caption on the left, and a control slot on the right, capped by a single bottom
 * hairline. `control` is the default slot for the toggle, segmented control or
 * chevron. `surface` wires hover and activation back to the owning settings
 * surface so the soul seam tracks the focused row; scale derives from it.
 *
 * Fenêtre Réglages (sans `surface`, façon GNOME depuis le 26/12/2026) : ni icône, ni « i », ni point « modifié » ; le nom,
 * un sous-titre gris seulement s'il dit un état (`status`), le contrôle à droite, et un clic n'importe où sur la ligne
 * actionne le contrôle principal quand il le permet (`rowActivate()` : interrupteur, menu déroulant).
 */
Item {
    id: srow

    property var surface: null
    property string glyph: ""
    property string icon: ""
    property string iconSource: ""
    property string name: ""
    property string sub: ""
    /** Explication du réglage : plus affichée dans la fenêtre Réglages, mais lue par la recherche (reglages-index.py). */
    property string info: ""
    /** Fenêtre Réglages : état ou précision courte affichée sous le nom (ex. « Clé prête · 3 instantanés »). */
    property string status: ""
    property bool last: false
    property bool captionOnFocus: false
    /** Non disponible dans le style actuel : ligne grisée et inerte (`disabledHint`, sous le nom, dit pourquoi). */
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
        onHoveredChanged: if (srow.surface) srow.surface.reportRowHover(srow, hovered)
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

    /** Contrôle actionné par un clic sur la ligne (fenêtre Réglages) : le premier qui sait le faire. */
    readonly property var activator: {
        if (!srow.tiled) return null;
        var k = controlSlot.children;
        for (var i = 0; i < k.length; i++)
            if (k[i].visible && typeof k[i].rowActivate === "function") return k[i];
        return null;
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: srow.surface || srow.activator ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (m) => {
            if (m.button === Qt.RightButton) srow.rightClicked();
            else if (srow.surface) srow.surface.activateRow(srow);
            else if (srow.activator) srow.activator.rowActivate();
        }
    }

    /** Fenêtre Réglages : pas de surface de l'île. */
    readonly property bool tiled: srow.surface === null
    /** Ligne étroite (fenêtre réduite) et contrôle large : le contrôle passe sous le libellé au lieu de l'écraser. */
    readonly property bool stacked: srow.tiled && srow.width < 500 && controlSlot.childrenRect.width > (srow.width - 48) * 0.5
    // Île en Material : pastille ronde tonale (couleur générée) derrière l'icône.
    Rectangle {
        id: riTile
        anchors.left: parent.left
        anchors.leftMargin: 10 * srow.s
        anchors.verticalCenter: parent.verticalCenter
        visible: Ui.bold && ri.visible
        width: 32 * srow.s
        height: width
        radius: width / 2
        color: srow.focused || srowHover.hovered ? Ui.badgeHover : Ui.badge
        border.width: Ui.liquid ? 1 : 0
        border.color: Ui.tileEdge
        Behavior on color { ColorAnimation { duration: Motion.fast } }
    }
    GlyphIcon {
        id: ri
        anchors.horizontalCenter: riTile.visible ? riTile.horizontalCenter : undefined
        anchors.left: riTile.visible ? undefined : parent.left
        anchors.leftMargin: 14 * srow.s
        anchors.verticalCenter: parent.verticalCenter
        visible: !srow.tiled && srow.icon.length > 0 && srow.iconSource.length === 0
        width: 17 * srow.s
        height: width
        name: srow.icon
        color: Ui.bold ? Theme.vermLit : (srow.focused ? Theme.cream : Theme.subtle)
        stroke: 1.8
    }

    // Logo d'une appli (lignes de liste d'applis) : contenu, pas décor, donc gardé partout.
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
        anchors.left: rimg.visible ? rimg.right : ri.visible ? ri.right : parent.left
        anchors.leftMargin: (rimg.visible || ri.visible) ? 13 * srow.s : (srow.tiled ? 14 : 12 * srow.s)
        anchors.right: controlSlot.left
        anchors.rightMargin: 14 * srow.s
        anchors.verticalCenter: parent.verticalCenter
        spacing: srow.tiled ? 4 : 5 * srow.s

        Text {
            width: parent.width
            text: srow.name
            elide: Text.ElideRight
            color: Theme.cream
            font.family: srow.tiled ? Theme.fontUi : Theme.font
            font.pixelSize: (srow.tiled ? 13 : 12.5) * srow.s
            font.weight: srow.tiled ? Font.Medium : Font.DemiBold
        }
        Text {
            width: parent.width
            text: srow.tiled ? (srow.disabled && srow.disabledHint.length > 0 ? srow.disabledHint : srow.status) : srow.sub
            visible: text.length > 0 && (srow.tiled || !srow.captionOnFocus || srow.focused || srowHover.hovered)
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
        anchors.rightMargin: srow.tiled ? 6 : 0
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
