pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Widgets
import "../Singletons"
import "../components"

/**
 * Power surface: five tonal tiles in a row (icon + label), like a phone power menu. Lock and
 * suspend fire on tap; log out, restart and shut down are press-and-hold: holding a tile ramps a
 * bottom-up heat fill, releasing early drains it, so a stray click can never reboot the machine.
 * A tile lights up in the accent tint on hover or keyboard focus only.
 *
 * Arrow keys move a keyboard focus across the tiles; the focused tile lights and
 * docks the soul bead exactly like a hovered one. Enter fires a safe tile at
 * once; on a destructive tile a held Enter drives the same heat fill as a
 * pointer hold (release before it completes drains), so the keyboard path can
 * never reboot on a single keystroke either.
 */
PillSurface {
    id: root

    mTop: 15
    mLeft: 17
    mRight: 17
    mBottom: 14

    property string hovered: ""
    property int focusIndex: -1
    property bool keyHeld: false

    property int holdingIndex: -1
    property real holdProgress: 0

    readonly property real anchorX: tiles.x + tiles.width / 2
    readonly property real anchorY: tiles.y - 10 * root.s
    property real tileHeatX: 0
    property real tileHeatY: 0
    property string soulKey: ""
    property real hoverX: 0
    property real hoverY: 0
    readonly property real heatX: holdingIndex >= 0 ? tileHeatX : (soulKey.length ? hoverX : anchorX)
    readonly property real heatY: holdingIndex >= 0 ? tileHeatY : (soulKey.length ? hoverY : anchorY)

    ameForm: holdingIndex >= 0 ? "dock" : (soulKey.length ? "soul" : "off")
    amePoint: Qt.point(heatX, heatY)

    readonly property var actions: [
        { key: "lock",     glyph: "lock",     label: "Verrouiller", confirm: false, tint: false, dispatch: "",             argv: [Config.hyprPath("scripts", "lock.sh")] },
        { key: "suspend",  glyph: "suspend",  label: "Veille",      confirm: false, tint: false, dispatch: "",             argv: ["systemctl", "suspend"] },
        { key: "logout",   glyph: "logout",   label: "Déconnexion", confirm: true,  tint: true,  dispatch: "hl.dsp.exit()", argv: [] },
        // Avant d'éteindre : arrêter hyprsunset et les portails pendant que
        // Hyprland tourne encore ; sinon ils plantaient à la fermeture
        // (hyprsunset : core dump, portal-gtk : échec) → erreurs au shutdown.
        { key: "reboot",   glyph: "reboot",   label: "Redémarrer",  confirm: true,  tint: true,  dispatch: "",             argv: [Quickshell.env("HOME") + "/.config/Scripts/system/alimentation/clean-poweroff.sh", "reboot"] },
        { key: "shutdown", glyph: "shutdown", label: "Éteindre",    confirm: true,  tint: false, dispatch: "",             argv: [Quickshell.env("HOME") + "/.config/Scripts/system/alimentation/clean-poweroff.sh", "poweroff"] }
    ]

    function run(a) {
        if (a.dispatch && a.dispatch.length)
            Hyprland.dispatch(a.dispatch);
        else
            Quickshell.execDetached(a.argv);
        root.requestClose();
    }

    /**
     * Slide keyboard focus across the tiles; `dir` is +1 (right) or -1 (left).
     * Releases any held heat so focus never drags a half-filled tile with it.
     */
    function move(dir) {
        keyHeld = false;
        if (focusIndex < 0)
            focusIndex = dir > 0 ? 0 : actions.length - 1;
        else
            focusIndex = Math.max(0, Math.min(actions.length - 1, focusIndex + dir));
    }

    /**
     * Enter pressed on the focused tile. A safe tile fires at once; a destructive
     * tile latches keyHeld so its delegate ramps the heat fill, mirroring a
     * pointer hold. Returns true when a tile consumed the key.
     */
    function pressFocused() {
        if (focusIndex < 0 || focusIndex >= actions.length)
            return false;
        if (actions[focusIndex].confirm) {
            keyHeld = true;
            return true;
        }
        run(actions[focusIndex]);
        return true;
    }

    /**
     * Enter released: drop the destructive hold so an early release drains the
     * heat instead of confirming.
     */
    function releaseFocused() {
        keyHeld = false;
    }

    onActiveChanged: if (!active) {
        hovered = "";
        soulKey = "";
        focusIndex = -1;
        keyHeld = false;
        holdingIndex = -1;
        holdProgress = 0;
    }

    Row {
        id: tiles
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: 8 * root.s

        Repeater {
            model: root.actions

            delegate: Item {
                id: tile
                required property int index
                required property var modelData
                width: (tiles.width - 4 * tiles.spacing) / 5
                height: 64 * root.s
                scale: tile.isHover ? (Ui.material ? 1.02 : 1.025) : 1
                Behavior on scale { NumberAnimation { duration: Motion.fast; easing.type: Motion.easeStandard } }

                readonly property real hold: heat.hold
                readonly property bool kbFocus: root.focusIndex === tile.index
                readonly property bool isHover: root.hovered === tile.modelData.key || tile.kbFocus
                readonly property bool holding: heat.holding
                readonly property bool lit: isHover || tile.holding

                onKbFocusChanged: {
                    if (!tile.kbFocus)
                        return;
                    root.hovered = tile.modelData.key;
                    root.soulKey = tile.modelData.key;
                    const c = tile.mapToItem(root, tile.width / 2, 0);
                    root.hoverX = c.x;
                    root.hoverY = c.y - 9 * root.s;
                }

                /**
                 * A held Enter on the focused destructive tile drives the same
                 * heat fill as a pointer hold; dropping the key drains it.
                 */
                readonly property bool keyDriving: tile.kbFocus && root.keyHeld && tile.modelData.confirm
                onKeyDrivingChanged: {
                    if (tile.keyDriving)
                        heat.press();
                    else
                        heat.release();
                }

                onHoldChanged: {
                    if (tile.modelData.confirm && tile.hold > 0.001) {
                        root.holdingIndex = tile.index;
                        root.holdProgress = tile.hold;
                        const c = tile.mapToItem(root, tile.width / 2, tile.height / 2);
                        root.tileHeatX = c.x;
                        root.tileHeatY = c.y;
                    } else if (root.holdingIndex === tile.index) {
                        root.holdingIndex = -1;
                        root.holdProgress = 0;
                    }
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 16 * root.s
                    // Comme les tuiles de la carte Wi-Fi : au survol (ou au clavier), la tuile s'allume à la teinte d'accent ; au repos, toutes sont sombres.
                    color: tile.isHover ? Ui.tileOnHover : Ui.tileOff
                    border.width: Ui.flat ? 0 : 1
                    border.color: tile.isHover ? Ui.tileOnEdge : Ui.tileEdge
                    Behavior on color { ColorAnimation { duration: Motion.fast } }
                    Behavior on border.color { ColorAnimation { duration: Motion.fast } }
                }

                /**
                 * Heat fill lives in a ClippingRectangle that carries the
                 * tile's corner radius. A plain Rectangle with its own radius
                 * gets it clamped to height/2 while the fill is still flat,
                 * so corners poked outside the tile outline on the first beat
                 * of every hold.
                 */
                ClippingRectangle {
                    anchors.fill: parent
                    anchors.margins: 1
                    radius: 16 * root.s
                    color: "transparent"

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: tile.height * tile.hold
                        visible: tile.holding
                        gradient: Gradient {
                            GradientStop { position: 0.0; color: Ui.flat ? (Qt.alpha(Theme.verm, 0.45)) : (Qt.alpha(Theme.verm, 0.7)) }
                            GradientStop { position: 1.0; color: Ui.flat ? (Qt.alpha(Theme.verm, 0.45)) : (Qt.alpha(Theme.vermLit, 0.15)) }
                        }
                    }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: 7 * root.s
                    GlyphIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 21 * root.s
                        height: 21 * root.s
                        name: tile.modelData.glyph
                        color: tile.holding ? Theme.flameCore : (tile.isHover ? Theme.vermLit : Theme.cream)
                        stroke: 1.9
                    }
                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: tile.width - 6 * root.s
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: tile.modelData.label
                        color: tile.holding ? Theme.flameCore : Theme.cream
                        font.family: Theme.font
                        font.pixelSize: 10 * root.s
                        font.weight: Font.DemiBold
                    }
                }

                HeatHold {
                    id: heat
                    onConfirmed: root.run(tile.modelData)
                }

                transform: PressScale { item: tile; pressed: tileArea.pressed }
                MouseArea {
                    id: tileArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        root.hovered = tile.modelData.key;
                        root.soulKey = tile.modelData.key;
                        const c = tile.mapToItem(root, tile.width / 2, 0);
                        root.hoverX = c.x;
                        root.hoverY = c.y - 9 * root.s;
                    }
                    onExited: {
                        if (root.hovered === tile.modelData.key)
                            root.hovered = "";
                        if (tile.modelData.confirm)
                            heat.cancel();
                    }
                    onPressed: if (tile.modelData.confirm) heat.press()
                    onReleased: if (tile.modelData.confirm) heat.release()
                    onClicked: {
                        if (!tile.modelData.confirm)
                            root.run(tile.modelData);
                    }
                }
            }
        }
    }

    /** Rappel sous les tuiles : Déconnexion, Redémarrer et Éteindre demandent de maintenir. */
    Text {
        id: label
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: tiles.bottom
        anchors.topMargin: 10 * root.s
        readonly property string focusKey: root.holdingIndex >= 0
            ? root.actions[root.holdingIndex].key : root.hovered
        readonly property var act: {
            for (var i = 0; i < root.actions.length; i++)
                if (root.actions[i].key === label.focusKey)
                    return root.actions[i];
            return null;
        }
        text: act && act.confirm ? "Maintenir pour confirmer" : ""
        color: Theme.vermLit
        font.family: Theme.font
        font.pixelSize: 10.5 * root.s
        font.weight: Font.Medium
        font.letterSpacing: 0.4 * root.s
        opacity: text.length > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.fast } }
    }
}
