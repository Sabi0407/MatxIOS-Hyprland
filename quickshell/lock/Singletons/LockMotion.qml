pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Vitesse des animations de l'écran de verrouillage : mêmes réglages que l'île
 * (Réglages › Fenêtres › Animations → flags.json : reduceMotion, islandMotion),
 * lus une fois au verrouillage. Même formule que Motion.mult de l'île.
 *   ms(n)   : durée ou délai qui suit le réglage (rapide 0,7 · lente 1,35 · réduit 0,4) ;
 *   loop(n) : période d'une pulsation ou d'une rotation continue : suit le réglage,
 *             mais n'accélère jamais en « mouvement réduit » (sinon ça clignote plus vite).
 */
Singleton {
    id: root

    FileView {
        id: flagsFile
        path: Quickshell.env("HOME") + "/.local/state/dynamique-island/flags.json"
        blockLoading: true
        printErrors: false
    }

    readonly property var cfg: {
        try { return JSON.parse(flagsFile.text() || "{}"); } catch (e) { return {}; }
    }
    readonly property bool reduce: cfg.reduceMotion === true
    // QS_LOCK_MOTION=4 : ralentit tout par 4 (pour filmer / photographier les animations en test)
    readonly property real mult: parseFloat(Quickshell.env("QS_LOCK_MOTION")) > 0 ? parseFloat(Quickshell.env("QS_LOCK_MOTION"))
        : reduce ? 0.4
        : cfg.islandMotion === "rapide" ? 0.7
        : cfg.islandMotion === "lente" ? 1.35 : 1

    function ms(n) { return n <= 0 ? 0 : Math.max(1, Math.round(n * mult)); }
    function loop(n) { return reduce ? n : ms(n); }
}
