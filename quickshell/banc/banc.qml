// Fenêtre du banc d'essai de l'île : affiche UN élément (composant, surface ou scène d'exemple) sur un fond au choix, à
// l'échelle voulue, en Material ou en verre liquide. Copiée à la racine d'une copie de l'île par banc.sh : toute retouche
// d'un fichier de la copie recharge le banc tout seul, sans toucher à l'île réelle. Ne pas lancer à la main : banc.sh.
// Modèle : banc.sh remplace __CIBLE__ par le type de l'élément testé dans la copie (ce fichier seul n'est donc pas du QML
// valide). Les dossiers sont importés ICI, explicitement : Quickshell ne surveille que les fichiers qu'il trouve en suivant
// les `import` depuis ce fichier (un type cité sans import, ou un dossier importé ailleurs, ne rechargeait pas le banc).
//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "Singletons"
import "components"
import "surfaces"
import "banc-scenes"

ShellRoot {
    id: banc

    /** Fichier affiché, relatif à la copie (components/X.qml, surfaces/X.qml ou banc-scenes/x.qml). */
    readonly property string cible: Quickshell.env("BANC_CIBLE") || ""
    readonly property string etat: Quickshell.env("XDG_STATE_HOME") || ""

    // Réglages du banc gardés d'un rechargement à l'autre (sinon chaque retouche remettrait le fond et l'échelle).
    PersistentProperties {
        id: pp
        reloadableId: "banc"
        property string fond: "image"
        property real echelle: 1
    }

    // Rechargement à l'enregistrement, par notre propre surveillance : celle de Quickshell ne voit pas les composants au
    // premier chargement et décroche après une erreur (la correction suivante n'était plus vue). Après un échec, la version
    // précédente du banc reste en place avec ce processus : la correction recharge donc toujours.
    Component.onCompleted: Quickshell.watchFiles = false
    Process {
        running: true
        // setpriv --pdeathsig : la surveillance meurt avec le banc, même tué sans passer par banc.sh (ile-deploy.sh…).
        command: ["setpriv", "--pdeathsig", "TERM", "inotifywait", "-m", "-r", "-q", "-e", "close_write", "-e", "moved_to", "-e", "create",
            "--format", "%w%f", "--include", "\\.(qml|js)$", Quickshell.shellPath(".")]
        stdout: SplitParser { onRead: rechargement.restart() }
    }
    Timer { id: rechargement; interval: 250; onTriggered: Quickshell.reload(false) }

    FileView {
        id: fondFichier
        path: banc.etat + "/dynamique-island-wallpaper"
        printErrors: false
    }

    FloatingWindow {
        id: win
        title: "Banc d'essai — " + banc.cible
        implicitWidth: 960
        implicitHeight: 680
        color: "#101014"

        // ── Fond
        Image {
            anchors.fill: parent
            visible: pp.fond === "image"
            source: fondFichier.loaded && fondFichier.text().trim().length > 0 ? "file://" + fondFichier.text().trim() : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Rectangle { anchors.fill: parent; visible: pp.fond === "sombre"; color: "#16161a" }
        Rectangle { anchors.fill: parent; visible: pp.fond === "clair"; color: "#ecebe6" }
        Grid {
            anchors.fill: parent
            visible: pp.fond === "damier"
            columns: Math.ceil(width / 24)
            clip: true
            Repeater {
                model: Math.ceil(win.width / 24) * Math.ceil(win.height / 24)
                Rectangle {
                    required property int index
                    readonly property int cols: Math.ceil(win.width / 24)
                    width: 24; height: 24
                    color: ((index % cols) + Math.floor(index / cols)) % 2 === 0 ? "#2a2a30" : "#3a3a42"
                }
            }
        }

        // ── Scène : l'élément testé, centré, à l'échelle choisie. Cité directement (pas de Loader : Quickshell ne surveille
        // pas les fichiers chargés par un Loader). Une retouche qui casse l'élément : Quickshell garde la version d'avant,
        // l'erreur est dans le journal (banc.sh journal).
        Item {
            id: scene
            anchors { left: parent.left; right: parent.right; top: barre.bottom; bottom: parent.bottom }
            clip: true
            Item {
                anchors.centerIn: parent
                scale: pp.echelle
                width: cible.width
                height: cible.height
                __CIBLE__ {
                    id: cible
                    width: implicitWidth > 0 ? implicitWidth : 640
                    height: implicitHeight > 0 ? implicitHeight : 420
                }
            }
        }

        // ── Barre d'outils (dessinée ici, sans composant de l'île : elle reste utilisable même si l'élément testé est cassé)
        Rectangle {
            id: barre
            anchors { left: parent.left; right: parent.right; top: parent.top }
            height: 44
            color: "#d9101014"
            Row {
                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                spacing: 6
                Text { text: "Fond"; color: "#bbbbc4"; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                Repeater {
                    model: [{ v: "image", l: "Fond d'écran" }, { v: "sombre", l: "Sombre" }, { v: "clair", l: "Clair" }, { v: "damier", l: "Damier" }]
                    Bouton { required property var modelData; label: modelData.l; actif: pp.fond === modelData.v; onClic: pp.fond = modelData.v }
                }
                Item { width: 14; height: 1 }
                Text { text: "Échelle"; color: "#bbbbc4"; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                Bouton { label: "−"; onClic: pp.echelle = Math.max(0.5, Math.round((pp.echelle - 0.25) * 100) / 100) }
                Text { text: Math.round(pp.echelle * 100) + " %"; color: "#ffffff"; font.pixelSize: 13; width: 46; horizontalAlignment: Text.AlignHCenter; anchors.verticalCenter: parent.verticalCenter }
                Bouton { label: "+"; onClic: pp.echelle = Math.min(3, Math.round((pp.echelle + 0.25) * 100) / 100) }
                Item { width: 14; height: 1 }
                Text { text: "Style"; color: "#bbbbc4"; font.pixelSize: 13; anchors.verticalCenter: parent.verticalCenter }
                // Écrit dans la COPIE de flags.json (XDG_STATE_HOME du banc) ; surtout pas Ui.setStyle (il réécrit kitty, mpv, hyprlock…).
                Bouton { label: "Material"; actif: Flags.uiStyle !== "classic"; onClic: Flags.uiStyle = "material" }
                Bouton { label: "Verre liquide"; actif: Flags.uiStyle === "classic"; onClic: Flags.uiStyle = "classic" }
            }
        }
    }

    component Bouton: Rectangle {
        id: b
        property string label: ""
        property bool actif: false
        signal clic()
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
        width: t.implicitWidth + 20
        height: 28
        radius: 14
        color: b.actif ? "#ffffff" : (zone.containsMouse ? "#3a3a44" : "#26262e")
        Text { id: t; anchors.centerIn: parent; text: b.label; font.pixelSize: 13; color: b.actif ? "#101014" : "#e6e6ea" }
        MouseArea { id: zone; anchors.fill: parent; hoverEnabled: true; onClicked: b.clic() }
    }
}
