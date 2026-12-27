import QtQuick
import "../Singletons"

/** Case d'un disque : place libre et barre, en rouge sous 10 % de libre. `ok` faux : disque injoignable. Pages Système et Disques. */
CaseNiveau {
    property real freeGb: 0
    property real totalGb: 0
    property bool ok: true

    function size(gb) {
        const big = gb >= 1000, v = big ? gb / 1000 : gb;
        return v.toFixed(v < 10 ? 1 : 0).replace(".0", "").replace(".", ",") + (big ? " To" : " Go");
    }

    info: !ok ? "Hors ligne" : totalGb > 0 ? size(freeGb) + " libres sur " + size(totalGb) : ""
    infoInk: !ok || bad ? Theme.stateBad : Theme.subtle
    frac: ok && totalGb > 0 ? 1 - freeGb / totalGb : 0
    bad: ok && totalGb > 0 && freeGb < totalGb * 0.1
}
