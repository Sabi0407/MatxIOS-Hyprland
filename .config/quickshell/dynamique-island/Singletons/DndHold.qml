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
}
