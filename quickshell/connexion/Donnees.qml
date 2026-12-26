import QtQuick
import Quickshell
import Quickshell.Io

// Données de l'écran de connexion : tout vient du dossier CONNEXION_DONNEES (theme.json, fonds, photo, polices), recopié
// depuis ta session par outils/synchro.sh. L'écran tourne sous l'utilisateur « greeter », qui ne lit rien dans ton dossier
// personnel. Même interface que LockPalette + LockStyle du verrou (pal.* et sty.* dans Ecran.qml).
// Sans theme.json, l'écran marche quand même (fond sombre, couleurs du verrou par défaut) ; CONNEXION_STYLE=glass|material force
// un style (essais).
Scope {
    id: root
    readonly property string dossier: Quickshell.env("CONNEXION_DONNEES") || "/var/lib/connexion"
    property var t: ({})
    property bool loaded: false

    // ── Couleurs (palette du verrou, générée depuis celle de l'île) ──
    readonly property var p: t.palette || {}
    readonly property color bg: p.bg || "#0a0a0a"
    readonly property color text: p.text || "#e3e2e3"
    readonly property color subtle: p.subtle || "#a4a4a5"
    readonly property color surface: p.surface || "#1c1c1d"
    readonly property color accent: p.accent || "#b2c9df"
    readonly property color danger: "#ff4757"
    readonly property color warn: "#ffa502"

    // ── Qui se connecte ──
    readonly property string utilisateur: t.utilisateur || Quickshell.env("CONNEXION_UTILISATEUR") || ""
    readonly property string nom: t.nom || (utilisateur.length ? utilisateur.charAt(0).toUpperCase() + utilisateur.slice(1) : "")
    readonly property string avatar: t.avatar ? "file://" + dossier + "/" + t.avatar : ""
    function fondPour(name) {
        var f = (t.fonds && t.fonds[name]) || t.fond || "";
        return f.length ? "file://" + dossier + "/" + f : "";
    }

    // ── Style (Material ou verre liquide, celui de l'île) et secondes de l'horloge (réglage du verrou) ──
    readonly property string uiStyle: {
        var f = Quickshell.env("CONNEXION_STYLE");
        if (f === "glass") return "classic";
        if (f === "material") return "material";
        return t.style || "material";
    }
    readonly property bool material: uiStyle !== "classic"
    readonly property bool glass: !material
    readonly property bool showSeconds: (t.verrou || {}).secondes === true
    function showSecondsFor(name) { return showSeconds; }

    // ── Polices : copiées dans le dossier de données (celles de ton dossier personnel sont invisibles pour « greeter ») ──
    property int policesPretes: 0
    Instantiator {
        model: (root.t.polices && root.t.polices.fichiers) || []
        delegate: FontLoader {
            required property string modelData
            source: "file://" + root.dossier + "/polices/" + modelData
            onStatusChanged: if (status === FontLoader.Ready) root.policesPretes++
        }
    }
    function firstInstalled(want) {
        var fams = Qt.fontFamilies();
        for (var i = 0; i < want.length; i++) if (fams.indexOf(want[i]) >= 0) return want[i];
        return "";
    }
    readonly property string clockFont: {
        void root.policesPretes;
        var voulue = (t.polices && t.polices.horloge) || "";
        var f = firstInstalled(voulue.length ? [voulue] : []);
        if (f === "") f = firstInstalled(["SF Compact Rounded", "SF Compact Display", "SF Pro Rounded", "SF Pro Display", "Inter Display"]);
        return f !== "" ? f : "Adwaita Sans";
    }
    readonly property string androidFont: {
        void root.policesPretes;
        var voulue = (t.polices && t.polices.texte) || "";
        var f = firstInstalled((voulue.length ? [voulue] : []).concat(["Google Sans", "Google Sans Text", "Roboto Flex", "Roboto"]));
        return f !== "" ? f : "Adwaita Sans";
    }
    /** Police des textes : celle d'Android en Material, celle de l'horloge en verre liquide (comme le verrou en « auto »). */
    readonly property string uiFont: material ? androidFont : clockFont

    FileView {
        path: root.dossier + "/theme.json"
        blockLoading: true
        printErrors: false
        onLoaded: {
            try { root.t = JSON.parse(text()); } catch (e) { console.warn("[connexion] theme.json illisible :", e); }
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
