pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../Singletons"

/**
 * Plateau des fenêtres masquées (Mod+D) dans l'île : de petites icônes d'applis, discrètes, visibles
 * seulement quand des fenêtres sont masquées. Clic sur une icône = la fenêtre revient sur l'espace
 * actif ; au survol, la liste (titre · depuis quand). `compact` (Épuré, Barre fine) : une seule icône
 * avec le nombre ; un clic restaure la plus récente. Même fonctionnement et même style dans toutes les
 * faces et en Material comme en Glass (voile Theme.cream au survol, comme la cloche au repos).
 */
Row {
    id: root

    property real s: 1
    property bool compact: false
    spacing: 4 * s

    /** Fenêtres masquées, les plus récentes d'abord : { addr, cls, title, since }. */
    readonly property var list: {
        var o = [];
        var h = HiddenWindows.hidden;
        for (var a in h)
            o.push({ addr: a, cls: h[a].cls || "", title: h[a].title || "", since: h[a].since || 0 });
        o.sort(function (x, y) { return y.since - x.since; });
        return o;
    }
    readonly property int count: list.length
    readonly property int maxIcons: compact ? 1 : 3

    function restoreWorkspace() {
        return Hyprland.focusedWorkspace ? Hyprland.focusedWorkspace.id : 1;
    }
    function restore(addr) {
        Hyprland.dispatch('hl.dsp.window.move({ workspace = "' + root.restoreWorkspace() + '", window = "address:0x' + addr + '" })');
    }
    function iconFor(cls) {
        if (!cls)
            return "";
        var apps = DesktopEntries.applications.values;
        for (var i = 0; i < apps.length; i++) {
            var e = apps[i];
            if (e && e.id && e.id.toLowerCase() === cls.toLowerCase() && e.icon)
                return root.themed(e.icon);
        }
        return root.themed(cls);
    }
    /** Seuls les noms que le thème d'icônes connaît se chargent sans avertissement. */
    function themed(name) {
        if (!name || name.length === 0)
            return "";
        return Quickshell.hasThemeIcon(name) ? Quickshell.iconPath(name, "application-x-executable") : "";
    }

    Repeater {
        model: root.list.slice(0, root.maxIcons)
        delegate: Item {
            id: chip
            required property var modelData
            required property int index
            width: 16 * root.s
            height: 16 * root.s

            Rectangle {
                anchors.centerIn: parent
                width: parent.width + 8 * root.s
                height: parent.height + 6 * root.s
                radius: height / 2
                color: Theme.cream
                // Pastille toujours visible mais très discrète ; plus marquée au survol.
                opacity: hov.hovered ? 0.2 : 0.09
                Behavior on opacity { NumberAnimation { duration: Motion.fast } }
            }
            Image {
                id: icon
                anchors.fill: parent
                source: root.iconFor(chip.modelData.cls)
                visible: source !== ""
                sourceSize: Qt.size(32, 32)
                asynchronous: true
                opacity: hov.hovered ? 1 : 0.92
                scale: hov.hovered ? 1.1 : 1
                Behavior on scale { NumberAnimation { duration: Motion.fast } }
            }
            GlyphIcon {
                anchors.fill: parent
                visible: !icon.visible
                name: "app-window"
                color: hov.hovered ? Theme.cream : Theme.subtle
                stroke: 1.7
            }
            // Compact : pastille du nombre de fenêtres masquées.
            Rectangle {
                visible: root.compact && root.count > 1
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.topMargin: -3 * root.s
                anchors.rightMargin: -4 * root.s
                width: Math.max(8 * root.s, cnt.implicitWidth + 4 * root.s)
                height: 8 * root.s
                radius: height / 2
                color: Theme.vermLit
                Text {
                    id: cnt
                    anchors.centerIn: parent
                    text: root.count
                    color: Ui.activeText
                    font.family: Theme.font
                    font.pixelSize: 6.5 * root.s
                    font.weight: Font.Bold
                }
            }
            Tooltip {
                s: root.s
                placement: "below"
                title: root.compact ? "Fenêtres masquées (" + root.count + ")" : chip.modelData.title || chip.modelData.cls
                desc: root.compact
                    ? root.list.map(function (w) { return (w.title || w.cls) + " · " + HiddenWindows.ago(Date.now() - w.since); }).join("\n")
                    : "Masquée " + HiddenWindows.ago(Date.now() - chip.modelData.since) + " · clic pour la restaurer"
                show: hov.hovered
            }
            HoverHandler { id: hov; cursorShape: Qt.PointingHandCursor }
            TapHandler { onTapped: root.restore(chip.modelData.addr) }
        }
    }
    Text {
        visible: !root.compact && root.count > root.maxIcons
        anchors.verticalCenter: parent.verticalCenter
        text: "+" + (root.count - root.maxIcons)
        color: Theme.dim
        font.family: Theme.font
        font.pixelSize: 10 * root.s
        font.weight: Font.DemiBold
    }
}
