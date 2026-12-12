import QtQuick
import Quickshell
import Quickshell.Io

// Style de l'île (Réglages › Apparence) : « material » (défaut) ou « classic » = verre liquide.
// Lu une seule fois au verrouillage depuis flags.json ; QS_LOCK_STYLE=glass|material force un style (tests).
Scope {
    id: root
    property string uiStyle: "material"
    // Réglages de l'île qui fixent où elle se trouve (la pilule du verrou doit se poser exactement au même endroit).
    property real uiScale: 1.0
    property real topGap: 1.0
    property string islandEdge: "top"
    property bool autoHide: false          // l'île se replie en petite capsule collée au bord (Flags.autoHide)
    // Face de l'île (Réglages › Apparence) : « dynamicv2 » (pilule → survol → centre de contrôle), « minimal » (pilule),
    // « stripmin » (Bande minimale : encoche collée au bord, coins hauts droits, sans marge).
    property string mainDisplay: "dynamicv2"
    readonly property bool strip: mainDisplay === "stripmin"

    /** Centre vertical de l'île AU REPOS pour un écran de hauteur h : visible (marge `8·topGap·échelle` du bord) ou, avec le
     *  repli automatique, réduite de moitié et dépassant de 6·échelle px du bord (même calcul que Translate/Scale de l'île). */
    function restCenterY(h, name) {
        var isl = Math.max(0.5, h / 1080 * scaleFor(name || "")), ih = 38 * isl, gap = strip ? 0 : 8 * gapFor(name || "") * isl;
        var bottom = islandEdge === "bottom";
        if (autoHide) return bottom ? h - 6 * isl + ih / 4 : 6 * isl - ih / 4;
        return bottom ? h - gap - ih / 2 : gap + ih / 2;
    }
    /** Police choisie (Réglages › Verrouillage › Police) : « auto » (SF Compact Rounded, sinon Inter Display ; en Material la v1 prend la police
     *  Android), « sf », « roboto » (Roboto Flex / Google Sans), « inter » (Inter Display) ou « ile » (Adwaita Sans, la police de l'île). */
    property string fontChoice: "auto"
    function firstInstalled(want) {
        var fams = Qt.fontFamilies();
        for (var i = 0; i < want.length; i++) if (fams.indexOf(want[i]) >= 0) return want[i];
        return "";
    }
    readonly property string sfFamily: firstInstalled(["SF Compact Rounded", "SF Compact Display", "SF Pro Rounded", "SF Pro Display", "SF Compact", "SF Pro"])
    /** Police des chiffres : la même pour les deux dispositions. */
    readonly property string clockFont: {
        var c = fontChoice, f = "";
        if (c === "roboto") f = androidFont !== "Adwaita Sans" ? androidFont : "";
        else if (c === "inter") f = firstInstalled(["Inter Display"]);
        else if (c === "ile") f = "Adwaita Sans";
        else if (c === "sf") f = sfFamily;
        else f = sfFamily !== "" ? sfFamily : firstInstalled(["Inter Display"]);
        return f !== "" ? f : "Adwaita Sans";
    }
    /** Police de la v1 : en « auto », Android en Material et la police des chiffres en verre liquide ; sinon le choix fait. */
    readonly property string uiFont: fontChoice === "auto" ? (material ? androidFont : clockFont) : clockFont
    property bool reduceMotion: false
    /** L'île affiche les secondes (Flags.clockSeconds) : sa largeur de repos passe de 88 à 160 px. */
    property bool clockSeconds: false
    // Profil de l'écran externe (Réglages › Bureau) : mêmes clés que Flags.ext… de l'île ; 0 / -1 = comme le portable.
    property real extUiScale: 0
    property real extTopGap: -1
    property bool extClockSeconds: true
    property string extLockSeconds: "auto"
    function isExternal(name) { return !!name && name !== "eDP-1" && name.indexOf("HEADLESS") !== 0; }
    function scaleFor(name) { return (isExternal(name) && extUiScale > 0) ? extUiScale : uiScale; }
    function gapFor(name) { return (isExternal(name) && extTopGap >= 0) ? extTopGap : topGap; }
    function clockSecondsFor(name) { return isExternal(name) ? extClockSeconds : clockSeconds; }
    function showSecondsFor(name) { return (isExternal(name) && extLockSeconds !== "auto") ? extLockSeconds === "on" : showSeconds; }
    /** Police « Android » du style Material : Google Sans si installée, sinon Roboto Flex, sinon Roboto. */
    readonly property string androidFont: {
        var fams = Qt.fontFamilies();
        var want = ["Google Sans", "Google Sans Text", "Roboto Flex", "Roboto"];
        for (var i = 0; i < want.length; i++) if (fams.indexOf(want[i]) >= 0) return want[i];
        return "Adwaita Sans";
    }
    readonly property bool material: uiStyle !== "classic"
    readonly property bool glass: !material
    property bool showSeconds: false     // Réglages › Verrouillage › Afficher les secondes
    // Options de l'Encoche (Réglages › Verrouillage › Encoche) : date, batterie, barre de vérification, compteur d'essais, aperçu du dernier
    // caractère (désactivé par défaut) et reflet à l'arrivée (verre liquide seulement).
    property bool notchDate: true
    property bool notchBattery: true
    property bool notchProgress: true
    property bool notchTries: true
    property bool notchPeek: false
    property bool notchShine: true
    /** Disposition : « pilule » (grosse horloge en verre + pilule de points, défaut), « encoche » (v3 : l'heure et le mot de passe dans l'île, rien d'autre)
     *  ou « classique » (barre d'état, carte de connexion, média). */
    property string layout: "pilule"
    readonly property bool notch: layout === "encoche"
    readonly property bool pill: layout !== "classique" && layout !== "encoche"
    /** Vrai une fois les réglages lus (évite d'instancier une disposition puis de la remplacer). */
    property bool loaded: false

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/flags.json"
        blockLoading: true
        Component.onCompleted: {
            try {
                var j = JSON.parse(text());
                if (j.uiStyle) root.uiStyle = j.uiStyle;
                if (j.uiScale > 0) root.uiScale = j.uiScale;
                if (j.topGap >= 0) root.topGap = j.topGap;
                if (j.islandEdge) root.islandEdge = j.islandEdge;
                root.autoHide = j.autoHide === true;
                root.reduceMotion = j.reduceMotion === true;
                root.clockSeconds = j.clockSeconds === true;
                if (j.extUiScale !== undefined) root.extUiScale = j.extUiScale;
                if (j.extTopGap !== undefined) root.extTopGap = j.extTopGap;
                if (j.extClockSeconds !== undefined) root.extClockSeconds = j.extClockSeconds === true;
                if (j.extLockSeconds) root.extLockSeconds = j.extLockSeconds;
                if (j.mainDisplay) root.mainDisplay = j.mainDisplay;
            } catch (e) {}
            if ((Quickshell.env("QS_LOCK_FACE") || "") !== "") root.mainDisplay = Quickshell.env("QS_LOCK_FACE");   // essais : stripmin | minimal | dynamicv2
            if ((Quickshell.env("QS_LOCK_AUTOHIDE") || "") !== "") root.autoHide = Quickshell.env("QS_LOCK_AUTOHIDE") === "1";
            if ((Quickshell.env("QS_LOCK_FONT") || "") !== "") root.fontChoice = Quickshell.env("QS_LOCK_FONT");
            var f = Quickshell.env("QS_LOCK_STYLE");
            if (f === "glass") root.uiStyle = "classic";
            else if (f === "material") root.uiStyle = "material";
        }
    }

    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island/hyprlock.json"
        blockLoading: true
        printErrors: false
        Component.onCompleted: {
            try {
                var j = JSON.parse(text());
                root.showSeconds = j.seconds === true;
                if (j.layout) root.layout = j.layout;
                if (j.font) root.fontChoice = j.font;
                root.notchDate = j.notch_date !== false;
                root.notchBattery = j.notch_battery !== false;
                root.notchProgress = j.notch_progress !== false;
                root.notchTries = j.notch_tries !== false;
                root.notchPeek = j.notch_peek === true;
                root.notchShine = j.notch_shine !== false;
            } catch (e) {}
            var l = Quickshell.env("QS_LOCK_LAYOUT");
            if (l === "classique" || l === "pilule" || l === "encoche") root.layout = l;
            root.loaded = true;
            if ((Quickshell.env("QS_LOCK_SECONDS") || "") !== "") root.showSeconds = true;
        }
    }
}
