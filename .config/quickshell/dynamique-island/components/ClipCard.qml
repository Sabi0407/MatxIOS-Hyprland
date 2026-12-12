import QtQuick
import QtQuick.Shapes
import Quickshell
import "../Singletons"

/**
 * Carte "presse-papier intelligent" (ClipSmart) sous l'île, même famille
 * que l'aperçu de capture :
 *   couleur → pastille, hex / rgb / hsl, copier en rgb ou hsl ;
 *   lien    → domaine + chemin, copier, ouvrir dans Firefox ou Brave ;
 *   IP      → ping (résultat dans la carte), SSH ;
 *   magnet  → Films / Séries / Autre vers qBittorrent ;
 *   commande → lancer dans kitty (confirmation si dangereuse), expliquer ;
 *   date    → ajout à l'agenda de l'île ;
 *   secret  → anneau de décompte avant effacement du presse-papier ;
 *   image   → extraction du texte (OCR).
 * Se referme seule après 6 s, gelée tant qu'elle est survolée.
 */
CardFrame {
    id: cc

    width: 300 * s
    height: col.implicitHeight + 24 * s

    HoverHandler { onHoveredChanged: ClipSmart.hovered = hovered }

    readonly property string ocrText: {
        var st = ClipSmart.ocrState;
        if (st === "…") return "Lecture de l'image…";
        if (st === "0") return "Aucun texte détecté";
        if (st.length) return st + (st === "1" ? " mot extrait" : " mots extraits") + " · copiés";
        return "";
    }

    Column {
        id: col
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 12 * cc.s
        spacing: 10 * cc.s

        // ── En-tête : légende + valeur
        Row {
            width: parent.width
            spacing: 12 * cc.s
            Rectangle {
                visible: ClipSmart.kind === "color"
                width: 40 * cc.s
                height: 40 * cc.s
                radius: 12 * cc.s
                color: ClipSmart.col
                border.width: 1
                border.color: Theme.frameBorder
            }
            // Secret : anneau qui se vide pendant les 30 s avant l'effacement.
            Item {
                visible: ClipSmart.kind === "secret"
                width: 40 * cc.s
                height: 40 * cc.s
                Shape {
                    anchors.fill: parent
                    layer.enabled: true
                    layer.samples: 4
                    ShapePath {
                        strokeWidth: 3 * cc.s
                        strokeColor: Theme.frameBorder
                        fillColor: "transparent"
                        PathAngleArc { centerX: 20 * cc.s; centerY: 20 * cc.s; radiusX: 17 * cc.s; radiusY: 17 * cc.s; startAngle: 0; sweepAngle: 360 }
                    }
                    ShapePath {
                        strokeWidth: 3 * cc.s
                        strokeColor: ClipSmart.secretDone ? Theme.stateGood : ClipSmart.secretProgress < 0.25 ? Theme.stateBad : Theme.vermLit
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        PathAngleArc {
                            centerX: 20 * cc.s; centerY: 20 * cc.s; radiusX: 17 * cc.s; radiusY: 17 * cc.s
                            startAngle: -90
                            sweepAngle: ClipSmart.secretDone ? 360 : 360 * ClipSmart.secretProgress
                        }
                    }
                }
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 15 * cc.s
                    height: 15 * cc.s
                    name: ClipSmart.secretDone ? "check" : "lock"
                    color: Theme.iconDim
                    stroke: 1.8
                }
            }
            Rectangle {
                visible: ClipSmart.kind !== "color" && ClipSmart.kind !== "secret"
                width: 40 * cc.s
                height: 40 * cc.s
                radius: 12 * cc.s
                color: Theme.frameBg
                border.width: 1
                border.color: Theme.frameBorder
                GlyphIcon {
                    anchors.centerIn: parent
                    width: 16 * cc.s
                    height: 16 * cc.s
                    name: ClipSmart.kind === "url" ? "link" : ClipSmart.kind === "text" ? "note"
                        : ClipSmart.kind === "command" ? (ClipSmart.dangerous ? "alert" : "terminal")
                        : ClipSmart.kind === "address" ? "map-pin" : ClipSmart.kind === "magnet" ? "download"
                        : ClipSmart.kind === "date" ? "calendar" : ClipSmart.kind === "image" ? "image" : "computer"
                    color: Theme.iconDim
                    stroke: 1.8
                }
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 52 * cc.s
                spacing: 3 * cc.s
                Text {
                    text: ClipSmart.kind === "color" ? "COULEUR COPIÉE" : ClipSmart.kind === "url" ? (ClipSmart.cleaned ? "LIEN COPIÉ · TRAQUEURS RETIRÉS" : "LIEN COPIÉ")
                        : ClipSmart.kind === "text" ? "TEXTE COPIÉ"
                        : ClipSmart.kind === "command" ? (ClipSmart.dangerous ? "COMMANDE DANGEREUSE" : "COMMANDE COPIÉE")
                        : ClipSmart.kind === "address" ? "ADRESSE COPIÉE"
                        : ClipSmart.kind === "magnet" ? (ClipSmart.value.indexOf("magnet:") === 0 ? "MAGNET COPIÉ" : "TORRENT COPIÉ")
                        : ClipSmart.kind === "date" ? "DATE COPIÉE"
                        : ClipSmart.kind === "image" ? "IMAGE COPIÉE"
                        : ClipSmart.kind === "secret" ? (ClipSmart.secretDone ? "EFFACÉ DU PRESSE-PAPIER"
                            : ClipSmart.secretWhat.toUpperCase() + " COPIÉ · S'EFFACE DANS " + Math.ceil(ClipSmart.secretProgress * ClipSmart.secretTtl / 1000) + " S")
                        : "ADRESSE IP COPIÉE"
                    width: parent.width
                    elide: Text.ElideRight
                    color: ClipSmart.kind === "command" && ClipSmart.dangerous ? Theme.stateBad : Theme.faint
                    font.family: Theme.font
                    font.pixelSize: 8.5 * cc.s
                    font.weight: Font.DemiBold
                    font.letterSpacing: 0.6 * cc.s
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    // Commande : jusqu'à 2 lignes pour la lire en entier avant de la lancer.
                    wrapMode: ClipSmart.kind === "command" ? Text.WrapAnywhere : Text.NoWrap
                    maximumLineCount: ClipSmart.kind === "command" ? 2 : 1
                    text: ClipSmart.kind === "url" ? ClipSmart.urlHost
                        : ClipSmart.kind === "magnet" ? ClipSmart.magnetName
                        : ClipSmart.kind === "date" ? ClipSmart.dateLabel
                        : ClipSmart.kind === "image" ? (ClipSmart.imgDims || "Image") + " · " + Math.max(1, Math.round(ClipSmart.imgBytes / 1024)) + " Ko"
                        : ClipSmart.kind === "secret" ? (ClipSmart.secretDone ? "Presse-papier vidé" : "••••••••")
                        : ClipSmart.kind === "text" ? ClipSmart.words + (ClipSmart.words > 1 ? " mots" : " mot") + " · " + ClipSmart.chars + " caractères"
                        : ClipSmart.kind === "command" ? ClipSmart.command
                        : ClipSmart.value
                    color: Theme.cream
                    font.family: Theme.font
                    font.pixelSize: 13 * cc.s
                    font.weight: Font.DemiBold
                    font.features: { "tnum": 1 }
                }
                Text {
                    width: parent.width
                    elide: Text.ElideRight
                    visible: text.length > 0
                    text: ClipSmart.kind === "color" ? ClipSmart.rgbText + " · " + ClipSmart.hslText
                        : ClipSmart.kind === "url" ? ClipSmart.urlRest
                        : ClipSmart.kind === "magnet" ? ClipSmart.qbText
                        : ClipSmart.kind === "date" ? (ClipSmart.dateAdded ? "Ajouté à l'agenda ✓" : (ClipSmart.dateInfo && ClipSmart.dateInfo.title) || "Sans titre → « Rappel »")
                        : ClipSmart.kind === "image" ? cc.ocrText
                        : ClipSmart.kind === "command" ? (ClipSmart.armed ? "Clique encore pour lancer" : "")
                        : ClipSmart.kind === "secret" ? (ClipSmart.secretDone ? "" : "« Garder » pour annuler")
                        : ClipSmart.kind === "text" ? ClipSmart.value
                        : (ClipSmart.pingResult === "…" ? "Ping en cours…"
                           : ClipSmart.pingResult ? "Ping : " + ClipSmart.pingResult : "")
                    color: (ClipSmart.kind === "magnet" && ClipSmart.qbBad) || (ClipSmart.kind === "command" && ClipSmart.armed) ? Theme.stateBad
                        : (ClipSmart.kind === "magnet" && ClipSmart.qbState === "ok") || (ClipSmart.kind === "date" && ClipSmart.dateAdded)
                          || (ClipSmart.kind === "image" && /^[1-9]/.test(ClipSmart.ocrState)) ? Theme.stateGood
                        : ClipSmart.kind === "ip" && ClipSmart.pingResult === "injoignable" ? Theme.stateBad
                        : ClipSmart.kind === "ip" && ClipSmart.pingResult.indexOf("ms") > 0 ? Theme.stateGood
                        : Theme.subtle
                    font.family: Theme.font
                    font.pixelSize: 10 * cc.s
                    font.features: { "tnum": 1 }
                }
            }
        }

        // ── Actions (Flow : passe à la ligne plutôt que de déborder de la carte)
        Flow {
            width: parent.width
            spacing: 6 * cc.s
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "color"
                label: "Copier RGB"; icon: "clipboard"
                onClicked: ClipSmart.copyText(ClipSmart.rgbText)
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "color"
                label: "Copier HSL"; icon: "clipboard"
                onClicked: ClipSmart.copyText(ClipSmart.hslText)
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "url"
                label: "Copier"; icon: "clipboard"
                onClicked: ClipSmart.copyText(ClipSmart.value)
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "url"
                label: "Firefox"; appIcon: "firefox"
                onClicked: ClipSmart.openUrl("firefox")
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "url"
                label: "Brave"; appIcon: "brave-origin"
                onClicked: ClipSmart.openUrl("brave")
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "command"
                armed: ClipSmart.armed
                label: ClipSmart.armed ? "Confirmer : lancer" : ClipSmart.dangerous ? "Lancer…" : "Lancer dans kitty"
                icon: ClipSmart.dangerous ? "alert" : "terminal"
                onClicked: ClipSmart.runCommand()
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "command" && ClipSmart.hasPrompt
                label: "Copier sans le $"; icon: "clipboard"
                onClicked: ClipSmart.copyText(ClipSmart.command)
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "magnet"
                label: "Films"; icon: "video"
                onClicked: ClipSmart.addTorrent("Films")
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "magnet"
                label: "Séries"; icon: "tv"
                onClicked: ClipSmart.addTorrent("Series")
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "magnet"
                label: "Autre"; icon: "download"
                onClicked: ClipSmart.addTorrent("")
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "date" && !ClipSmart.dateAdded
                label: "Ajouter au calendrier"; icon: "calendar"
                onClicked: ClipSmart.addToAgenda()
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                // L'OCR n'est proposé que pour les captures d'écran (aperçu de capture, historique) : pas pour une image copiée ailleurs.
                visible: false
                label: ClipSmart.ocrState === "…" ? "Lecture…" : "Extraire le texte"; icon: "type"
                onClicked: ClipSmart.extractText()
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "secret" && !ClipSmart.secretDone
                label: "Effacer maintenant"; icon: "trash"
                onClicked: { ClipSmart.wipeSecret(); }
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "secret" && !ClipSmart.secretDone
                label: "Garder"; icon: "check"
                onClicked: ClipSmart.keepSecret()
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "address"
                label: "Voir sur la carte"; icon: "map-pin"
                onClicked: ClipSmart.openMap()
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "ip"
                label: "Ping"; icon: "refresh"
                onClicked: ClipSmart.ping()
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind === "ip"
                label: "SSH"; icon: "computer"
                onClicked: ClipSmart.ssh()
            }
            CardButton {
                s: cc.s
                maxWidth: col.width
                visible: ClipSmart.kind !== "url" && ClipSmart.kind !== "secret"
                label: "Fermer"; icon: "close"
                onClicked: ClipSmart.close()
            }
        }
    }
}
