pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Apparence » de la fenêtre Réglages. Onglets : thème (palette,
 * pywal) et île (forme, affichage, heure, taille, comportement,
 * animations). Mêmes réglages que les
 * pages de l'île (Flags + ThemeControl), rangés en groupes.
 */
Column {
    id: page

    property string tab: ""
    /** « ile » : la page Île (même fichier, autres groupes) ; vide : la page Apparence. */
    property string only: ""
    /** Version d'affichage de l'île choisie : les réglages qui ne la concernent pas sont cachés. */
    readonly property string face: Flags.dynamicV2 ? "dynamicv2" : Flags.mainDisplay
    readonly property bool isStrip: face === "stripmin"
    // « Afficher les secondes » de l'écran verrouillé : rangé avec les autres secondes (lock-options.py).
    readonly property string lockHelper: Quickshell.env("HOME") + "/.config/Scripts/quickshell/lock-options.py"
    property bool lockSeconds: false
    function setLockSeconds(v) {
        page.lockSeconds = v;
        Quickshell.execDetached(["python3", page.lockHelper, "set", "seconds", v ? "1" : "0"]);
    }
    Process {
        running: true
        command: ["python3", page.lockHelper, "get"]
        stdout: StdioCollector { onStreamFinished: { try { page.lockSeconds = JSON.parse(this.text).seconds === true; } catch (e) {} } }
    }

    // ─── Curseur : thèmes installés (miniatures générées par cursor-list.py) ───
    property var cursors: []
    readonly property string styleCursor: Ui.material ? "material_dark_cursors" : "macOS"
    function cursorOf(name) {
        for (var i = 0; i < page.cursors.length; i++)
            if (page.cursors[i].name === name) return page.cursors[i];
        return null;
    }
    /** Chaque style garde son propre choix de pointeur ; vide = celui du style (Material / macOS). */
    readonly property string chosenCursor: Ui.material ? Flags.cursorTheme : Flags.cursorThemeGlass
    readonly property var cursorSizes: {
        var theme = page.cursorOf(page.chosenCursor || page.styleCursor);
        var voulues = [24, 32, 40, 48, 64];
        if (!theme) return voulues;
        var dispo = voulues.filter(function (n) { return theme.sizes.indexOf(n) >= 0; });
        return dispo.length > 0 ? dispo : theme.sizes;
    }
    /** Taille réellement affichée quand celle choisie n'existe pas dans le thème. */
    readonly property int cursorNearest: page.cursorSizes.reduce(function (best, n) {
        return Math.abs(n - Flags.cursorSize) < Math.abs(best - Flags.cursorSize) ? n : best;
    }, page.cursorSizes[0])
    function applyCursor(theme, size) {
        // Tout passe en argument : flags.json n'est peut-être pas encore écrit.
        Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/system/appareils/apply-current-cursor.sh",
                                 Ui.material ? "material" : "classic", String(size), theme || "auto"]);
    }
    Process {
        running: page.showTheme
        command: ["python3", Quickshell.env("HOME") + "/.config/Scripts/system/appareils/cursor-list.py"]
        stdout: StdioCollector { onStreamFinished: { try { page.cursors = JSON.parse(this.text); } catch (e) {} } }
    }

    readonly property bool showTheme: only !== "ile"
    readonly property bool showAspect: only === "ile" && tab !== "comportement"
    readonly property bool showComport: only === "ile" && (tab === "comportement" || tab === "ile")

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    // Moteurs réellement installés (testés : colorz, fast_colorthief, modern_colorthief
    // et okthief sont listés par wal mais leurs modules Python sont absents).
    readonly property var backends: [
        { label: "Haishoku", value: "haishoku" }, { label: "Wal", value: "wal" },
        { label: "Colorthief", value: "colorthief" }
    ]
    /** Moteurs du terminal et des applis : matugen d'abord, puis les extracteurs pywal installés. */
    readonly property var engines: [{ label: "Matugen", value: "matugen" }].concat(backends)
    // Styles de palette matugen (types de schéma Material).
    readonly property var matugenSchemes: [
        { label: "Ton sur ton (Android)", value: "scheme-tonal-spot" }, { label: "Vif", value: "scheme-vibrant" },
        { label: "Expressif", value: "scheme-expressive" }, { label: "Fidèle au fond", value: "scheme-fidelity" },
        { label: "Contenu", value: "scheme-content" }, { label: "Neutre", value: "scheme-neutral" },
        { label: "Arc-en-ciel", value: "scheme-rainbow" }, { label: "Salade de fruits", value: "scheme-fruit-salad" },
        { label: "Monochrome", value: "scheme-monochrome" }
    ]
    // Moteur choisi (écrit par wal-backend-selector.sh), relu à chaque changement.
    property string backend: (backendFile.text() || "").trim()
    FileView {
        id: backendFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/pywal/backend"
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
    }

    // ── THÈME ───────────────────────────────────────────────────────────
    ReglagesGroupe {
        visible: page.showTheme
        title: "Style de l'interface"

        SettingsRow {
            name: "Style"
            info: "Material : surfaces pleines et couleurs tonales. Verre liquide : cartes translucides avec flou. Les fichiers de style (GTK, kitty, mpv…) sont régénérés à chaque changement."
            status: Ui.material ? "Material actif" : "Verre liquide actif"
            icon: "palette"
            // Deux vignettes avec aperçu au lieu d'un bouton segmenté (22/12/2026).
            UiStyleTiles {
                value: Ui.material ? "material" : "classic"
                onPicked: (v) => Ui.setStyle(v)
            }
        }
        SettingsRow {
            info: "Activé : surfaces en noir pur (AMOLED). Désactivé : les surfaces Material d'Android, tirées du fond d'écran et de plus en plus claires selon leur niveau."
            flag: "deepBlack"
            visible: Ui.material
            name: "Noir profond"
            icon: "moon"
            LinkToggle {
                on: Flags.deepBlack
                onToggled: Flags.deepBlack = !Flags.deepBlack
            }
        }
        SettingsRow {
            info: "Chaque page des Réglages prend sa propre teinte, dérivée de l'accent. Désactivé : une seule couleur d'accent partout."
            flag: "categoryColors"
            visible: Ui.material
            name: "Couleurs par catégorie"
            icon: "palette"
            LinkToggle {
                on: Flags.categoryColors
                onToggled: Flags.categoryColors = !Flags.categoryColors
            }
        }
        SettingsRow {
            visible: !Ui.material
            name: "Clarté du verre"
            info: "Lisible : verre plus dense et flou assombri. Vitre : plus transparent. Agit sur l'île, kitty, Thunar et le flou."
            icon: "eye"
            SettingsSeg {
plain: true
                options: [{ label: "Lisible", value: "lisible" }, { label: "Équilibré", value: "equilibre" }, { label: "Vitre", value: "vitre" }]
                value: Flags.glassClarity
                onPicked: (v) => Ui.setClarity(v)
            }
        }
        SettingsRow {
            visible: !Ui.material
            name: "Réglages du verre liquide"
            info: "Rétablit les valeurs d'origine du verre liquide (île 45 %, applis 78 %, flou 14/3 lumineux)."
            icon: "undo"
            last: true
            ReglagesBouton {
                label: "Rétablir"
                icon: "undo"
                onClicked: Ui.resetGlass()
            }
        }
    }

    ReglagesGroupe {
        visible: page.showTheme && Ui.liquid
        title: "Transparence · Verre liquide"

        SettingsRow {
            info: "En verre liquide : l'île laisse voir le fond à travers elle, ou reste opaque."
            flag: "opaqueIsland"
            name: "Île dynamique"
            icon: "eye"
            SettingsSeg {
                plain: true
                options: [{ label: "Transparent", value: false }, { label: "Opaque", value: true }]
                value: Flags.opaqueIsland
                onPicked: (v) => Flags.opaqueIsland = v
            }
        }
        SettingsRow {
            info: "En verre liquide : le dock du bas laisse voir le fond, ou reste opaque."
            flag: "opaqueDock"
            name: "Dock central"
            icon: "eye"
            SettingsSeg {
                plain: true
                options: [{ label: "Transparent", value: false }, { label: "Opaque", value: true }]
                value: Flags.opaqueDock
                onPicked: (v) => Flags.opaqueDock = v
            }
        }
        SettingsRow {
            info: "En verre liquide : le coin bas gauche laisse voir le fond, ou reste opaque."
            flag: "opaqueLeft"
            name: "Dock gauche"
            icon: "eye"
            SettingsSeg {
                plain: true
                options: [{ label: "Transparent", value: false }, { label: "Opaque", value: true }]
                value: Flags.opaqueLeft
                onPicked: (v) => Flags.opaqueLeft = v
            }
        }
        SettingsRow {
            info: "En verre liquide : le coin son (bas droit) laisse voir le fond, ou reste opaque."
            flag: "opaqueRight"
            name: "Dock droit"
            icon: "eye"
            last: true
            SettingsSeg {
                plain: true
                options: [{ label: "Transparent", value: false }, { label: "Opaque", value: true }]
                value: Flags.opaqueRight
                onPicked: (v) => Flags.opaqueRight = v
            }
        }
    }

    ReglagesGroupe {
        visible: page.showTheme
        title: Ui.material ? "Curseur · Material" : "Curseur · Verre liquide"

        SettingsRow {
            flag: "cursorSize"
            name: "Taille du curseur"
            info: "Les applications déjà ouvertes la prennent à leur prochain lancement."
            icon: "cursor"
            SettingsSeg {
                plain: true
                options: page.cursorSizes.map(function (n) { return { label: String(n), value: n }; })
                value: page.cursorSizes.indexOf(Flags.cursorSize) >= 0 ? Flags.cursorSize : page.cursorNearest
                onPicked: (v) => { Flags.cursorSize = v; page.applyCursor(page.chosenCursor, v); }
            }
        }

        Item {
            width: parent ? parent.width : 0
            height: cursorFlow.height + 20

            Flow {
                id: cursorFlow
                x: 10
                y: 10
                width: parent.width - 20
                spacing: 10

                Repeater {
                    // Première vignette : le curseur suit le style d'interface.
                    model: [{ name: "", label: "Selon le style", preview: (page.cursorOf(page.styleCursor) || {}).preview || "" }].concat(page.cursors)

                    delegate: Rectangle {
                        id: cursorTile
                        required property var modelData
                        readonly property bool chosen: page.chosenCursor === modelData.name
                        width: 168
                        height: 84
                        radius: Ui.material ? 16 : 13
                        color: chosen ? Qt.alpha(Ui.accent, 0.22) : (tileArea.containsMouse ? Theme.frameBg : "transparent")
                        border.width: chosen ? 2 : 1
                        border.color: chosen ? Ui.accent : Qt.alpha(Theme.cream, 0.18)

                        Rectangle {
                            // Fond gris moyen : les curseurs noirs comme les blancs restent visibles.
                            x: 8
                            y: 8
                            width: parent.width - 16
                            height: 46
                            radius: Ui.shape(8)
                            color: "#7d7d85"
                            Image {
                                anchors.centerIn: parent
                                width: parent.width - 8
                                height: parent.height - 2
                                fillMode: Image.PreserveAspectFit
                                smooth: true
                                asynchronous: true
                                source: cursorTile.modelData.preview ? "file://" + cursorTile.modelData.preview : ""
                            }
                        }
                        Text {
                            x: 8
                            width: parent.width - 16
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 8
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: cursorTile.modelData.label
                            color: Theme.cream
                            font.family: Theme.fontUi
                            font.pixelSize: 12
                        }
                        MouseArea {
                            id: tileArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (Ui.material) Flags.cursorTheme = cursorTile.modelData.name;
                                else Flags.cursorThemeGlass = cursorTile.modelData.name;
                                page.applyCursor(cursorTile.modelData.name, Flags.cursorSize);
                            }
                        }
                    }
                }
            }
        }
    }

    ReglagesGroupe {
        visible: page.showTheme
        title: "Couleurs"

        SettingsRow {
            info: "Dynamique : les couleurs suivent le fond d'écran. Manuel : tu choisis toi-même la teinte."
            name: "Thème"
            icon: "palette"
            SettingsSeg {
plain: true
                options: [{ label: "Dynamique", value: "dark" }, { label: "Manuel", value: "manual" }]
                value: ThemeControl.mode
                onPicked: (v) => ThemeControl.applyMode(v)
            }
        }

        SettingsRow {
            info: "Teinte de base des couleurs, en mode manuel."
            visible: Flags.paletteMode === "manual"
            name: "Teinte"
            icon: "sparkles"
            Item {
                width: 260
                height: 22
                Rectangle {
                    id: hueStrip
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width
                    height: 10
                    radius: Ui.shape(4)
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.0; color: Qt.hsla(0, 0.75, 0.6, 1) }
                        GradientStop { position: 0.17; color: Qt.hsla(0.17, 0.75, 0.6, 1) }
                        GradientStop { position: 0.33; color: Qt.hsla(0.33, 0.75, 0.6, 1) }
                        GradientStop { position: 0.5; color: Qt.hsla(0.5, 0.75, 0.6, 1) }
                        GradientStop { position: 0.67; color: Qt.hsla(0.67, 0.75, 0.6, 1) }
                        GradientStop { position: 0.83; color: Qt.hsla(0.83, 0.75, 0.6, 1) }
                        GradientStop { position: 1.0; color: Qt.hsla(1, 0.75, 0.6, 1) }
                    }
                }
                Rectangle {
                    width: 16
                    height: 16
                    radius: Ui.shape(8)
                    anchors.verticalCenter: parent.verticalCenter
                    x: Flags.manualHue / 359 * (parent.width - width)
                    color: Qt.hsla(Flags.manualHue / 360, Math.max(0.35, Flags.manualSat), 0.6, 1)
                    border.width: 2
                    border.color: Theme.cream
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    function setHue(mx) {
                        if (Flags.manualSat < 0.05) Flags.manualSat = 0.5;
                        Flags.manualHue = Math.round(Math.max(0, Math.min(1, mx / width)) * 359);
                    }
                    onPressed: (m) => setHue(m.x)
                    onPositionChanged: (m) => { if (pressed) setHue(m.x); }
                }
            }
        }

        SettingsRow {
            info: "Façon de tirer les couleurs du fond d'écran. « Ton sur ton » est celle d'Android ; les autres sont plus vives, plus neutres ou plus variées."
            name: "Style de palette"
            icon: "sparkles"
            ReglagesSelect {
                options: page.matugenSchemes
                value: Flags.matugenScheme
                onPicked: (v) => ThemeControl.applyScheme(v)
            }
        }
        SettingsRow {
            name: "Moteur du terminal et des applis"
            info: "Matugen : même palette que l'interface. Haishoku, Wal, Colorthief : extraction depuis l'image (les couleurs peuvent se ressembler sur un fond froid)."
            status: page.backend === "matugen" ? "Terminal, Firefox, Spotify suivent matugen" : "Terminal, Firefox, Spotify : extraction pywal"
            icon: "terminal"
            ReglagesSelect {
                options: page.engines
                value: page.backend === "" ? "haishoku" : page.backend
                onPicked: (v) => Quickshell.execDetached([Quickshell.env("HOME") + "/.config/Scripts/pywal/wal-backend-selector.sh", v])
            }
        }
        SettingsRow {
            info: "Recalcule tout de suite les couleurs (île, applis, terminal) avec le style de palette choisi."
            name: "Générer les couleurs"
            icon: "refresh"
            ReglagesBouton {
                label: "Générer"
                icon: "refresh"
                primary: true
                busy: ThemeControl.busy
                onClicked: ThemeControl.applyScheme(Flags.matugenScheme)
            }
        }

        SettingsRow {
            flag: "islandMatugen"
            name: "Couleurs du fond d'écran pour l'île"
            info: "Coupé : l'île garde la palette actuelle et ne suit plus le fond d'écran."
            icon: "sparkles"
            LinkToggle {
                on: Flags.islandMatugen
                onToggled: { if (Flags.islandMatugen) { Dyn.freeze(); Flags.islandMatugen = false; } else { Flags.islandMatugen = true; } }
            }
        }
        SettingsRow {
            info: "Mélange un peu de la couleur d'accent dans les fonds de l'île et des cartes."
            flag: "tintSurfaces"
            last: !Flags.tintSurfaces
            name: "Teinter les surfaces"
            icon: "palette"
            LinkToggle {
                on: Flags.tintSurfaces
                onToggled: Flags.tintSurfaces = !Flags.tintSurfaces
            }
        }
        SettingsRow {
            info: "Force de ce mélange : plus haut, plus les fonds prennent la couleur d'accent."
            flag: "tintAmount"
            last: true
            visible: Flags.tintSurfaces
            name: "Intensité de la teinte"
            icon: "sparkles"
            ReglagesSlider {
                from: 20; to: 250; step: 10
                marks: [100]
                format: function (v) { return Math.round(v) + " %"; }
                value: Flags.tintAmount
                onCommitted: (v) => Flags.tintAmount = Math.round(v)
            }
        }
    }

    // ── ÎLE : onglet Aspect (version, taille, heure, couleurs, espaces de travail, animations) puis onglet Comportement ──
    ReglagesGroupe {
        visible: page.showAspect
        title: "Aperçu"

        IslandPreview {
            face: page.face
            width: parent ? parent.width - 24 : 400
            x: 12
        }
        Item { width: 1; height: 8 }
    }

    ReglagesGroupe {
        visible: page.showAspect
        title: "Version"

        SettingsRow {
            flag: "autoHide"
            last: Quickshell.screens.length <= 1
            name: "Affichage principal"
            info: "Complet : pilule avec l'heure ; au survol une petite carte (heure, date, lecture, espaces) ; au clic, l'île devient le centre de contrôle. Bubble : l'heure avec une bulle Wi-Fi (anneau de batterie) à droite et une bulle média à gauche quand un lecteur joue, sans carte au survol. Barre : même capsule, collée au bord de l'écran (coins du haut droits, sans marge), avec l'heure seule."
            icon: "app-window"
            IslandStyleTiles {
                value: page.face
                onPicked: (v) => { Flags.mainDisplay = v; if (v === "minimal" || v === "dynamicv2") Flags.autoHide = false; }
            }
        }
        SettingsRow {
            info: "Écran où s'affiche l'île : tous les écrans, ou un seul."
            flag: "islandScreen"
            last: true
            visible: Quickshell.screens.length > 1
            name: "Écran de l'île"
            icon: "monitor"
            ReglagesSelect {
                options: [{ label: "Tous les écrans", value: "" }].concat(Quickshell.screens.map(function (sc) { return { label: sc.name, value: sc.name }; }))
                value: Flags.islandScreen
                onPicked: (v) => Flags.islandScreen = v
            }
        }
    }

    ReglagesGroupe {
        visible: page.showAspect
        title: "Heure"

        SettingsRow {
            info: "Heure sur 24 h ou sur 12 h."
            flag: "time12h"
            name: "Format de l'heure"
            icon: "clock"
            SettingsSeg {
plain: true
                options: [{ label: "24 h", value: false }, { label: "12 h", value: true }]
                value: Flags.time12h
                onPicked: (v) => Flags.time12h = v
            }
        }
        SettingsRow {
            flag: "clockSeconds"
            name: "Secondes · île"
            info: "Portable et écran externe."
            icon: "stopwatch"
            LinkToggle {
                on: Flags.clockSeconds
                onToggled: Flags.clockSeconds = !Flags.clockSeconds
            }
        }
        SettingsRow {
            name: "Secondes · écran verrouillé"
            info: "Portable et écran externe."
            icon: "lock"
            last: true
            LinkToggle { on: page.lockSeconds; onToggled: page.setLockSeconds(!page.lockSeconds) }
        }
    }

    ReglagesGroupe {
        visible: page.showAspect
        title: "Espaces de travail"

        SettingsRow {
            info: "Forme des repères de bureaux dans l'île : chiffres, points ou kanji."
            flag: "wsStyle"
            name: "Style des espaces de travail"
            icon: "grid"
            ReglagesSelect {
                options: [{ label: "Chiffres", value: "numbers" }, { label: "Romains", value: "roman" },
                          { label: "Barres", value: "bars" }, { label: "Points", value: "dots" }]
                value: ["numbers", "roman", "bars", "dots"].indexOf(Flags.wsStyle) >= 0 ? Flags.wsStyle : "numbers"
                onPicked: (v) => Flags.wsStyle = v
            }
        }
        SettingsRow {
            info: "Chaque repère de bureau montre combien de fenêtres il contient."
            flag: "wsFill"
            name: "Anneau de fenêtres"
            icon: "layers"
            LinkToggle { on: Flags.wsFill; onToggled: Flags.wsFill = !Flags.wsFill }
        }
        SettingsRow {
            info: "Chaque bureau prend une teinte un peu différente."
            flag: "wsColorful"
            name: "Une nuance par espace"
            icon: "palette"
            LinkToggle { on: Flags.wsColorful; onToggled: Flags.wsColorful = !Flags.wsColorful }
        }
        SettingsRow {
            info: "Animation du repère quand tu changes de bureau."
            flag: "wsAnim"
            name: "Animation du changement"
            icon: "sparkles"
            ReglagesSelect{
                options: [{ label: "Aucune", value: "none" }, { label: "Glisse", value: "slide" }, { label: "Rebond", value: "bounce" },
                          { label: "Ninja", value: "ninja" }, { label: "Fondu", value: "fade" }, { label: "Pas", value: "walk" }]
                value: Flags.wsAnim
                onPicked: (v) => Flags.wsAnim = v
            }
        }
        SettingsRow {
            info: "Affiche aussi les bureaux qui n'ont aucune fenêtre."
            flag: "wsShowEmpty"
            last: true
            name: "Montrer les espaces vides"
            icon: "windows"
            LinkToggle { on: Flags.wsShowEmpty; onToggled: Flags.wsShowEmpty = !Flags.wsShowEmpty }
        }
    }

    ReglagesGroupe {
        visible: page.showComport
        title: "Comportement"

        SettingsRow {
            info: "L'île ne réserve plus de place en haut de l'écran : les fenêtres montent jusqu'en haut, sous elle."
            flag: "autoHide"
            name: "Masquage automatique"
            icon: "chevron-up"
            LinkToggle {
                on: Flags.autoHide
                onToggled: Flags.autoHide = !Flags.autoHide
            }
        }
        SettingsRow {
            flag: "xferHideWithIsland"
            visible: Flags.autoHide
            name: "Masquer aussi les transferts"
            info: "Torrents, Jellysync, copies : leurs bulles se replient avec l'île au lieu de rester affichées. Elles reviennent quand l'île sort."
            icon: "chevron-up"
            LinkToggle {
                on: Flags.xferHideWithIsland
                onToggled: Flags.xferHideWithIsland = !Flags.xferHideWithIsland
            }
        }
        SettingsRow {
            flag: "memorySaver"
            last: !Flags.memorySaver
            name: "Économie de mémoire"
            info: "Décharge de la mémoire les pages de l'île fermées après le délai choisi."
            icon: "gauge"
            LinkToggle {
                on: Flags.memorySaver
                onToggled: Flags.memorySaver = !Flags.memorySaver
            }
        }
        SettingsRow {
            info: "Avec l'économie de mémoire, une carte fermée est libérée après ce délai ; la rouvrir prend alors un instant de plus."
            flag: "unloadSec"
            last: true
            visible: Flags.memorySaver
            name: "Délai"
            icon: "stopwatch"
            ReglagesSelect{
                options: [{ label: "15 s", value: 15 }, { label: "30 s", value: 30 }, { label: "1 min", value: 60 }, { label: "2 min", value: 120 }]
                value: Flags.unloadSec
                onPicked: (v) => Flags.unloadSec = v
            }
        }
    }

    ReglagesGroupe {
        visible: page.showComport
        title: "Activité dans l'île"

        SettingsRow {
            flag: "xferIsland"
            name: "Transferts dans l'île"
            info: "Les transferts (téléchargements, torrents, copies, extractions) restent dans l'île : nom, pourcentage et minutes restantes, avec une fine ligne de progression. Aucune bulle flottante. Coupé : les anciennes bulles reviennent."
            icon: "clock"
            last: Ui.material
            LinkToggle {
                on: Flags.xferIsland
                onToggled: Flags.xferIsland = !Flags.xferIsland
            }
        }
        SettingsRow {
            info: "Montre dans l'île la progression des téléchargements des navigateurs."
            flag: "downloadsOn"
            name: "Suivre les téléchargements"
            icon: "download"
            LinkToggle {
                on: Flags.downloadsOn
                onToggled: Flags.downloadsOn = !Flags.downloadsOn
            }
        }
        SettingsRow {
            info: "Montre dans l'île la progression des torrents en cours."
            flag: "torrentsOn"
            name: "Suivre les torrents"
            icon: "download"
            LinkToggle {
                on: Flags.torrentsOn
                onToggled: Flags.torrentsOn = !Flags.torrentsOn
            }
        }
        SettingsRow {
            info: "Quand afficher le débit Internet près de l'île : toujours, avec l'île, au survol seulement, ou jamais."
            name: "Débit Internet"
            icon: "gauge"
            ReglagesSelect {
                options: [{ label: "Toujours", value: "always" }, { label: "Avec l'île", value: "island" }, { label: "Au survol", value: "hover" }, { label: "Jamais", value: "off" }]
                value: !Flags.netSpeedOn ? "off" : Flags.netHoverOnly ? "hover" : Flags.netAutoHide ? "island" : "always"
                onPicked: (v) => {
                    Flags.netSpeedOn = v !== "off";
                    Flags.netHoverOnly = v === "hover";
                    Flags.netAutoHide = v === "island";
                }
            }
        }
        SettingsRow {
            visible: page.isStrip
            name: "Débit dans l'encoche"
            info: "Affiche le débit ↓/↑ et le VPN, soudés au côté droit de l'encoche."
            icon: "gauge"
            LinkToggle {
                on: Flags.stripNetSpeed && Flags.netSpeedOn
                onToggled: {
                    var v = !(Flags.stripNetSpeed && Flags.netSpeedOn);
                    Flags.stripNetSpeed = v;
                    if (v) Flags.netSpeedOn = true;
                }
            }
        }
        SettingsRow {
            flag: "netAvoidWindows"
            name: "Débit : s'effacer sous une fenêtre"
            info: "Quand une fenêtre passe sous la bulle de débit (en haut à droite), elle disparaît et laisse passer les clics : plus de gêne sur les extensions et le menu du navigateur."
            icon: "eye"
            LinkToggle {
                on: Flags.netAvoidWindows
                onToggled: Flags.netAvoidWindows = !Flags.netAvoidWindows
            }
        }
        SettingsRow {
            info: "La bulle d'envoi vers Jellyfin ne s'affiche qu'au survol de l'île, au lieu d'être toujours visible."
            flag: "jellyHoverOnly"
            name: "Jellysync au survol seulement"
            icon: "eye"
            LinkToggle {
                on: Flags.jellyHoverOnly
                onToggled: Flags.jellyHoverOnly = !Flags.jellyHoverOnly
            }
        }
        SettingsRow {
            info: "Avec l'affichage Barre : survoler l'île montre le morceau en cours."
            flag: "stripHoverMedia"
            visible: page.isStrip
            name: "Lecture au survol (Barre)"
            icon: "play"
            LinkToggle {
                on: Flags.stripHoverMedia
                onToggled: Flags.stripHoverMedia = !Flags.stripHoverMedia
            }
        }
        SettingsRow {
            flag: "jellyWatch"
            last: true
            name: "Visionnage Jellyfin"
            info: "Interroge ton serveur Jellyfin toutes les 10 s. Coupé : aucune requête réseau."
            icon: "play"
            LinkToggle {
                on: Flags.jellyWatch
                onToggled: Flags.jellyWatch = !Flags.jellyWatch
            }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.showAspect
        title: "Taille et place"
        folded: true

        SettingsRow {
            info: "Taille de l'île et de ses cartes."
            flag: "uiScale"
            name: "Échelle"
            icon: "scaling"
            ReglagesSlider {
                from: 0.8; to: 1.4; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: Flags.uiScale
                onCommitted: (v) => Flags.uiScale = v
            }
        }
        SettingsRow {
            info: "Opacité du fond de l'île en verre liquide."
            flag: "pillOpacity"
            visible: !Ui.material
            name: "Opacité"
            icon: "eye"
            ReglagesSlider {
                from: 0.3; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: Flags.pillOpacity
                onCommitted: (v) => Flags.pillOpacity = v
            }
        }
        SettingsRow {
            info: "Bord de l'écran où se place l'île : en haut ou en bas."
            flag: "islandEdge"
            name: "Position de l'île"
            icon: "layers"
            SettingsSeg {
plain: true
                options: [{ label: "Haut", value: "top" }, { label: "Bas", value: "bottom" }]
                value: Flags.islandEdge
                onPicked: (v) => Flags.islandEdge = v
            }
        }
        SettingsRow {
            info: "Distance entre l'île et le bord de l'écran."
            flag: "topGap"
            visible: !page.isStrip
            name: "Marge"
            icon: "arrow-down"
            ReglagesSlider {
                from: 0; to: 2; step: 0.25
                format: function (v) { return "×" + v.toFixed(2).replace(".", ","); }
                value: Flags.topGap
                onCommitted: (v) => Flags.topGap = v
            }
        }
        SettingsRow {
            info: "Place laissée entre l'île et les fenêtres en dessous."
            flag: "appGap"
            last: true
            name: "Écart avec les fenêtres"
            icon: "app-window"
            ReglagesSlider {
                from: 0; to: 2; step: 0.25
                format: function (v) { return "×" + v.toFixed(2).replace(".", ","); }
                value: Flags.appGap
                onCommitted: (v) => Flags.appGap = v
            }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.showAspect
        title: "Animations de l'île"
        folded: true

        SettingsRow {
            info: "Vitesse des animations de l'île ; « Réduite » coupe la plupart des mouvements."
            name: "Vitesse de l'île"
            icon: "gauge"
            ReglagesSelect{
                options: [{ label: "Lente", value: "lente" }, { label: "Normale", value: "normale" }, { label: "Rapide", value: "rapide" }, { label: "Réduite", value: "reduite" }]
                value: Flags.reduceMotion ? "reduite" : Flags.islandMotion
                onPicked: (v) => {
                    if (v === "reduite") { Flags.reduceMotion = true; }
                    else { Flags.reduceMotion = false; Flags.islandMotion = v; }
                }
            }
        }
        SettingsRow {
            info: "Un petit personnage apparaît dans l'île quand tu ne touches plus à rien."
            flag: "mascot"
            name: "Mascotte quand je ne fais rien"
            status: "Sort après 2 min, dort après 3 min 30"
            icon: "sparkles"
            Row {
                spacing: 10
                ReglagesBouton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Flags.mascot
                    label: "Voir"
                    icon: "play"
                    onClicked: MascotWatch.demo("sleep")
                }
                LinkToggle {
                    anchors.verticalCenter: parent.verticalCenter
                    on: Flags.mascot
                    onToggled: Flags.mascot = !Flags.mascot
                }
            }
        }
        SettingsRow {
            visible: Flags.mascot
            info: "Chauve-souris noire pendue sous l'île, méduse translucide qui flotte, ou Kyubi orange et renfrogné à neuf queues. Le choix la montre aussitôt."
            flag: "mascotKind"
            name: "Personnage"
            icon: "moon"
            SettingsSeg {
                plain: true
                options: [{ label: "Chauve-souris", value: "bat" }, { label: "Méduse", value: "jelly" }, { label: "Kyubi", value: "fox" }]
                value: Flags.mascotKind
                onPicked: (v) => { Flags.mascotKind = v; MascotWatch.demo("peek"); }
            }
        }
        SettingsRow {
            visible: Flags.mascot
            info: "Bonnet de Noël en décembre, chapeau de fête au Nouvel an, chapeau de sorcière à Halloween."
            flag: "mascotHats"
            name: "Accessoires de saison"
            icon: "calendar"
            LinkToggle { on: Flags.mascotHats; onToggled: { Flags.mascotHats = !Flags.mascotHats; MascotWatch.demo("peek"); } }
        }
        SettingsRow {
            visible: Flags.mascot
            info: "Après 25 s dehors, elle quitte l'île et se promène sur le bord haut de la fenêtre active ; elle rentre dès que tu bouges."
            flag: "mascotWalk"
            name: "Promenade sur les fenêtres"
            icon: "windows"
            Row {
                spacing: 10
                ReglagesBouton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Flags.mascotWalk
                    label: "Voir"
                    icon: "play"
                    onClicked: MascotWatch.walkNow()
                }
                LinkToggle { anchors.verticalCenter: parent.verticalCenter; on: Flags.mascotWalk; onToggled: Flags.mascotWalk = !Flags.mascotWalk }
            }
        }
        SettingsRow {
            visible: Flags.mascot
            info: "Quand la mascotte s'est endormie, l'écran plonge dans les abysses (méduses Atolla, cténophores, et deux visiteurs des profondeurs) jusqu'à son extinction ; tout file vers le haut au premier mouvement."
            flag: "mascotAquarium"
            name: "Abysses avant la veille"
            icon: "waves"
            Row {
                spacing: 10
                ReglagesBouton {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Flags.mascotAquarium
                    label: "Voir"
                    icon: "play"
                    onClicked: MascotWatch.aquariumNow()
                }
                LinkToggle { anchors.verticalCenter: parent.verticalCenter; on: Flags.mascotAquarium; onToggled: Flags.mascotAquarium = !Flags.mascotAquarium }
            }
        }
        SettingsRow {
            info: "Petite plante à gauche de l'heure : elle pousse avec le temps passé en mode cours (en fleur à 10 h) et fane après 3 jours sans réviser."
            flag: "studyPlant"
            name: "Plante de révision"
            status: StudyPlant.summary
            icon: "leaf"
            LinkToggle { on: Flags.studyPlant; onToggled: Flags.studyPlant = !Flags.studyPlant }
        }
        SettingsRow {
            info: "Caractère des animations de l'île : douces, avec un rebond, ou vives."
            flag: "islandEasing"
            last: true
            name: "Mouvement de l'île"
            icon: "waves"
            SettingsSeg {
plain: true
                options: [{ label: "Doux", value: "doux" }, { label: "Rebond", value: "rebond" }, { label: "Vif", value: "vif" }]
                value: Flags.islandEasing
                onPicked: (v) => Flags.islandEasing = v
            }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.showComport
        title: "Fenêtres masquées"

        SettingsRow {
            info: "Prévient dans l'île quand des fenêtres sont masquées."
            flag: "hiddenNotify"
            name: "Témoin dans l'île"
            icon: "bell"
            LinkToggle { on: Flags.hiddenNotify; onToggled: Flags.hiddenNotify = !Flags.hiddenNotify }
        }
        SettingsRow {
            info: "Montre les fenêtres masquées dans l'île, pour les faire revenir d'un clic."
            flag: "hiddenTray"
            name: "Plateau dans l'île"
            icon: "app-window"
            LinkToggle { on: Flags.hiddenTray; onToggled: Flags.hiddenTray = !Flags.hiddenTray }
        }
        SettingsRow {
            info: "Rappelle une fenêtre masquée depuis plus de ce délai quand tu reviens sur son bureau."
            flag: "hiddenRemindMin"
            last: true
            name: "Rappeler après"
            status: Flags.hiddenNotify ? "Masquée depuis plus de " + Flags.hiddenRemindMin + " min" : "Rappel désactivé"
            icon: "clock"
            ReglagesSelect{
                options: [{ label: "5 min", value: 5 }, { label: "10 min", value: 10 }, { label: "30 min", value: 30 }, { label: "1 h", value: 60 }]
                value: Flags.hiddenRemindMin
                onPicked: (v) => Flags.hiddenRemindMin = v
            }
        }
    }
}
