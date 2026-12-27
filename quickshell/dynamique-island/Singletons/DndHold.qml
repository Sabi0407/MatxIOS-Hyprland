pragma Singleton
import QtQuick
import Quickshell

/**
 * Ne pas déranger "emprunté" par plusieurs fonctions à la fois
 * (enregistrement d'écran, partage d'écran) : chacune prend le
 * DND sous son nom et le rend ; Flags.dnd ne revient à l'état choisi par
 * l'utilisateur qu'une fois TOUS les emprunts rendus. Sans ça, la première
 * fonction terminée coupait le DND d'une autre encore active.
 */
Singleton {
    id: root

    property var holders: []
    /** DND tel que l'utilisateur l'avait avant le premier emprunt. */
    property bool userDnd: false
    readonly property bool active: holders.length > 0

    function acquire(name) {
        if (holders.indexOf(name) >= 0)
            return;
        if (holders.length === 0)
            userDnd = Flags.dnd;
        holders = holders.concat([name]);
        Flags.dnd = true;
    }
    function release(name) {
        var i = holders.indexOf(name);
        if (i < 0)
            return;
        var h = holders.slice();
        h.splice(i, 1);
        holders = h;
        if (h.length === 0)
            Flags.dnd = userDnd;
    }
    function holds(name) { return holders.indexOf(name) >= 0; }

    // ── Ne pas déranger pour une durée (24/12/2026) : Flags.dndUntil = heure de fin (ms), 0 = sans limite. Pendant un
    //    emprunt (enregistrement, partage, cours), c'est le choix de l'utilisateur (userDnd) qui change, pas l'emprunt.
    /** Silence voulu par l'utilisateur jusqu'à `untilMs` (0 = sans limite). */
    function setUser(untilMs) {
        Flags.dndUntil = untilMs > 0 ? untilMs : 0;
        if (root.active) root.userDnd = true; else Flags.dnd = true;
        root.armUntil();
    }
    /** Prochain 8 h 00 (aujourd'hui avant 8 h, sinon demain), en ms. */
    function nextMorning() {
        var d = new Date();
        if (d.getHours() >= 8) d.setDate(d.getDate() + 1);
        return d.setHours(8, 0, 0, 0);
    }
    function stopUser() {
        Flags.dndUntil = 0;
        if (root.active) root.userDnd = false; else Flags.dnd = false;
    }
    function armUntil() {
        untilTimer.stop();
        if (Flags.dndUntil <= 0) return;
        var left = Flags.dndUntil - Date.now();
        if (left <= 0) { root.stopUser(); return; }
        untilTimer.interval = Math.min(left, 3600000);   // repris au moins toutes les heures, et au réveil (Veille)
        untilTimer.start();
    }
    Timer { id: untilTimer; onTriggered: root.armUntil() }
    Connections { target: Flags; function onDndChanged() { if (!Flags.dnd && !root.active) Flags.dndUntil = 0; } }
    Connections { target: Veille; function onResumed() { root.armUntil(); } }
    Component.onCompleted: armUntil()
}
