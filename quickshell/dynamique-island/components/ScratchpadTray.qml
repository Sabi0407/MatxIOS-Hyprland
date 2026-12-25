pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "../Singletons"

/**
 * Icônes des apps scratchpad (qBittorrent, LocalSend, Proton Pass, Telegram,
 * Signal, Spotify) : chacune n'apparaît que si elle tourne déjà (fenêtre
 * Hyprland dont la classe matche), clic = même toggle que le raccourci
 * clavier dédié (scratchpad-comms.sh, cf. windowrules.lua/keybindings.lua).
 * Hyprland.dispatch() est cassé sur cette config Lua (voir Workspaces.qml) :
 * on passe donc par le script en execDetached comme partout ailleurs.
 */
Item {
    id: root

    property real s: 1

    readonly property var apps: [
        { toggle: "qbittorrent", icon: "qbittorrent",       trayRe: /qbittorrent/, classRe: /^(org\.qbittorrent\.qBittorrent|qBittorrent|qbittorrent)$/ },
        { toggle: "localsend",   icon: "localsend",         trayRe: /localsend/, classRe: /^(localsend|LocalSend|org\.localsend\.localsend_app)$/ },
        { toggle: "proton-pass", icon: "proton-pass",       trayRe: /proton/, classRe: /^(Proton Pass|proton-pass|protonpass|ProtonPass|me\.proton\.Pass)$/ },
        { toggle: "telegram",    icon: "org.telegram.desktop", trayRe: /telegram/, classRe: /^(telegram-desktop|telegramdesktop|TelegramDesktop|org\.telegram\.desktop|Telegram)$/ },
        { toggle: "signal",      icon: "signal-desktop",    trayRe: /signal/, classRe: /^(signal|Signal|org\.signal\.Signal)$/ },
        { toggle: "zapfast",     icon: "zapfast",           trayRe: /zapfast/, classRe: /^(zapfast|ZapFast)$/ },
        { toggle: "spotify",     icon: "spotify-client",    trayRe: /spotify/, classRe: /^(spotify|Spotify|com\.spotify\.Client)$/ },
    ]

    readonly property var runningClasses: {
        var tl = Hyprland.toplevels.values;
        var out = [];
        for (var i = 0; i < tl.length; i++) {
            var c = tl[i] && tl[i].lastIpcObject ? (tl[i].lastIpcObject.class || "") : "";
            if (c)
                out.push(c);
        }
        return out;
    }

    /** Identités (id + titre + infobulle) des icônes StatusNotifier déjà
     *  affichées par [[Tray]] : une app qui y figure est retirée d'ici pour
     *  ne pas avoir deux icônes identiques côte à côte. */
    readonly property var trayKeys: SystemTray.items.values.map(function (it) {
        return ((it.id || "") + " " + (it.title || "") + " " + (it.tooltipTitle || "")).toLowerCase();
    })

    readonly property var visibleApps: root.apps.filter(function (app) {
        if (root.trayKeys.some(function (k) { return app.trayRe.test(k); }))
            return false;
        return root.runningClasses.some(function (c) { return app.classRe.test(c); });
    })

    visible: visibleApps.length > 0
    implicitWidth: visible ? row.implicitWidth : 0
    implicitHeight: 24 * root.s

    function iconSourceFor(name) {
        if (!name || name.length === 0)
            return "";
        return Quickshell.hasThemeIcon(name) ? Quickshell.iconPath(name, "application-x-executable") : "";
    }

    /** Fenêtre Telegram/Signal au premier plan (raccourci clavier compris) :
     *  ses messages sont vus, le point non lu s'efface. */
    readonly property string activeClass: Hyprland.activeToplevel && Hyprland.activeToplevel.lastIpcObject
        ? (Hyprland.activeToplevel.lastIpcObject.class || "") : ""
    onActiveClassChanged: Notifs.markAppSeenLike(root.activeClass)

    function toggle(name) {
        Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/Scripts/hypr/scratchpad-comms.sh", "toggle", name]);
    }

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: 4 * root.s

        Repeater {
            model: root.visibleApps

            delegate: Item {
                id: slot
                required property var modelData

                Layout.preferredWidth: 20 * root.s
                Layout.preferredHeight: 20 * root.s

                Rectangle {
                    anchors.fill: parent
                    radius: 8 * root.s
                    color: Theme.frameBg
                    border.width: 1
                    border.color: Theme.frameBorder
                    opacity: area.containsMouse ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: Motion.fast } }
                }

                Rectangle {
                    readonly property string tint: Notifs.badgeFor(slot.modelData.toggle)
                    z: 2
                    visible: tint.length > 0
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 1 * root.s
                    width: 6 * root.s
                    height: width
                    radius: width / 2
                    color: tint.length ? tint : "transparent"
                    border.width: 1
                    border.color: Theme.cardBot
                }

                Image {
                    anchors.centerIn: parent
                    source: root.iconSourceFor(slot.modelData.icon)
                    sourceSize.width: 30
                    sourceSize.height: 30
                    width: 14 * root.s
                    height: 14 * root.s
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    cache: true
                    asynchronous: true
                }

                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggle(slot.modelData.toggle)
                }

                Tooltip {
                    s: root.s
                    placement: "below"
                    title: slot.modelData.toggle
                    show: area.containsMouse
                }
            }
        }
    }
}
