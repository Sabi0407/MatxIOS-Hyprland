pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Vitesse des animations de l'écran de connexion : mêmes réglages que l'île et le verrou (reduceMotion, islandMotion de
 * flags.json, recopiés dans theme.json par outils/synchro.sh). Même formule que LockMotion du verrou.
 *   ms(n)   : durée ou délai qui suit le réglage (rapide 0,7 · lente 1,35 · réduit 0,4) ;
 *   loop(n) : période d'une pulsation : suit le réglage, sans accélérer en « mouvement réduit ».
 */
Singleton {
    id: root

    FileView {
        id: themeFile
        path: (Quickshell.env("CONNEXION_DONNEES") || "/var/lib/connexion") + "/theme.json"
        blockLoading: true
        printErrors: false
    }

    readonly property var cfg: {
        try { return (JSON.parse(themeFile.text() || "{}").mouvement) || {}; } catch (e) { return {}; }
    }
    readonly property bool reduce: cfg.reduit === true
    readonly property real mult: parseFloat(Quickshell.env("CONNEXION_MOTION")) > 0 ? parseFloat(Quickshell.env("CONNEXION_MOTION"))
        : reduce ? 0.4
        : cfg.vitesse === "rapide" ? 0.7
        : cfg.vitesse === "lente" ? 1.35 : 1

    function ms(n) { return n <= 0 ? 0 : Math.max(1, Math.round(n * mult)); }
    function loop(n) { return reduce ? n : ms(n); }
}
