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

    // ── Style de l'île (même calcul que LockStyle : la pilule se pose là où l'île apparaîtra après la connexion) ──
    readonly property var ile: t.ile || {}
    readonly property string uiStyle: {
        var f = Quickshell.env("CONNEXION_STYLE");
        if (f === "glass") return "classic";
        if (f === "material") return "material";
        return t.style || "material";
    }
    readonly property bool material: uiStyle !== "classic"
    readonly property bool glass: !material
    readonly property real uiScale: ile.echelle > 0 ? ile.echelle : 1
    readonly property real topGap: ile.marge >= 0 ? ile.marge : 1
    readonly property string islandEdge: ile.bord || "top"
    readonly property bool autoHide: ile.repli === true
    readonly property string mainDisplay: ile.face || "dynamicv2"
    readonly property bool strip: mainDisplay === "stripmin"
    readonly property bool clockSeconds: ile.secondesIle === true
    readonly property real extUiScale: ile.echelleExterne > 0 ? ile.echelleExterne : 0
    readonly property real extTopGap: ile.margeExterne >= 0 ? ile.margeExterne : -1
    readonly property bool showSeconds: (t.verrou || {}).secondes === true
    function isExternal(name) { return !!name && name !== "eDP-1" && name.indexOf("HEADLESS") !== 0; }
    function scaleFor(name) { return (isExternal(name) && extUiScale > 0) ? extUiScale : uiScale; }
    function gapFor(name) { return (isExternal(name) && extTopGap >= 0) ? extTopGap : topGap; }
    function clockSecondsFor(name) { return clockSeconds; }
    function showSecondsFor(name) { return showSeconds; }
    function restCenterY(h, name) {
        var isl = Math.max(0.5, h / 1080 * scaleFor(name || "")), ih = 38 * isl, gap = strip ? 0 : 8 * gapFor(name || "") * isl;
        var bottom = islandEdge === "bottom";
        if (autoHide) return bottom ? h - 6 * isl + ih / 4 : 6 * isl - ih / 4;
        return bottom ? h - gap - ih / 2 : gap + ih / 2;
    }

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
