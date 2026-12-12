pragma Singleton
import QtQuick
import Quickshell

/**
 * Mode présentation (Réglages › Profils) : pendant un partage d'écran
 * (ScreenShare.active) ou à la main, ne pas déranger + pas de veille ; les
 * notifications sont déjà masquées pendant un partage (Notifs.hideContent).
 * À la fin, les deux réglages reviennent à leur état d'avant.
 *  - Flags.presentationAuto : s'active tout seul au début d'un partage.
 *  - on : actif en ce moment (auto ou à la main).
 */
Singleton {
    id: root

    property bool on: false
    property bool manual: false
    property bool prevDnd: false
    property bool prevAwake: false

    function start(byHand) {
        if (root.on) { if (byHand) root.manual = true; return; }
        root.prevDnd = Flags.dnd;
        root.prevAwake = Flags.keepAwake;
        Flags.dnd = true;
        Flags.keepAwake = true;
        root.manual = byHand;
        root.on = true;
    }
    function stop() {
        if (!root.on) return;
        Flags.dnd = root.prevDnd;
        Flags.keepAwake = root.prevAwake;
        root.on = false;
        root.manual = false;
    }
    function toggle() { if (root.on) root.stop(); else root.start(true); }

    Connections {
        target: ScreenShare
        function onActiveChanged() {
            if (ScreenShare.active && Flags.presentationAuto) root.start(false);
            else if (!ScreenShare.active && root.on && !root.manual) root.stop();
        }
    }
}
