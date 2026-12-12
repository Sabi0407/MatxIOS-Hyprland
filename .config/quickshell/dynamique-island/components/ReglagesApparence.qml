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
        { label: "Tonal spot", value: "scheme-tonal-spot" }, { label: "Vibrant", value: "scheme-vibrant" },
        { label: "Expressive", value: "scheme-expressive" }, { label: "Fidelity ★", value: "scheme-fidelity" },
        { label: "Content", value: "scheme-content" }, { label: "Neutral", value: "scheme-neutral" },
        { label: "Rainbow", value: "scheme-rainbow" }, { label: "Fruit salad", value: "scheme-fruit-salad" },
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
            SettingsSeg {
plain: true
                options: [{ label: "Material", value: "material" }, { label: "Verre liquide", value: "classic" }]
                value: Ui.material ? "material" : "classic"
                onPicked: (v) => Ui.setStyle(v)
            }
        }
        SettingsRow {
            visible: Ui.material
            name: "Intensité du fond"
            icon: "layers"
            SettingsSeg {
                plain: true
                options: [{ label: "Léger", value: 0 }, { label: "Normal", value: 1 }, { label: "Marqué", value: 2 }]
                value: Flags.materialDepth
                onPicked: (v) => Flags.materialDepth = v
            }
        }
        SettingsRow {
            visible: Ui.material
            name: "Noir profond"
            icon: "moon"
            LinkToggle {
                on: Flags.deepBlack
                onToggled: Flags.deepBlack = !Flags.deepBlack
            }
        }
        SettingsRow {
            visible: Ui.material
            name: "Couleurs par catégorie"
            icon: "palette"
            LinkToggle {
                on: Flags.categoryColors
                onToggled: Flags.categoryColors = !Flags.categoryColors
            }
        }
        SettingsRow {
            name: "Densité des Réglages"
            icon: "grid"
            SettingsSeg {
                plain: true
                options: [{ label: "Confortable", value: false }, { label: "Compacte", value: true }]
                value: Flags.settingsDense
                onPicked: (v) => Flags.settingsDense = v
            }
        }
        SettingsRow {
            visible: Ui.material
            name: "Progression ondulée"
            icon: "waves"
            LinkToggle {
                on: Flags.waveShape
                onToggled: Flags.waveShape = !Flags.waveShape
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
        visible: page.showTheme
        title: "Couleurs"

        SettingsRow {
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
                    radius: 4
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
                    radius: 8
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
            name: "Matugen pour l'île"
            info: "Coupé : l'île garde la palette actuelle et ne suit plus le fond d'écran."
            icon: "sparkles"
            LinkToggle {
                on: Flags.islandMatugen
                onToggled: { if (Flags.islandMatugen) { Dyn.freeze(); Flags.islandMatugen = false; } else { Flags.islandMatugen = true; } }
            }
        }
        SettingsRow {
            last: !Flags.tintSurfaces
            name: "Teinter les surfaces"
            icon: "palette"
            LinkToggle {
                on: Flags.tintSurfaces
                onToggled: Flags.tintSurfaces = !Flags.tintSurfaces
            }
        }
        SettingsRow {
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
            name: "Secondes · île du portable"
            icon: "stopwatch"
            LinkToggle {
                on: Flags.clockSeconds
                onToggled: Flags.clockSeconds = !Flags.clockSeconds
            }
        }
        SettingsRow {
            name: "Secondes · île de l'écran externe"
            icon: "stopwatch"
            LinkToggle { on: Flags.extClockSeconds; onToggled: Flags.extClockSeconds = !Flags.extClockSeconds }
        }
        SettingsRow {
            name: "Secondes · écran verrouillé"
            icon: "lock"
            LinkToggle { on: page.lockSeconds; onToggled: page.setLockSeconds(!page.lockSeconds) }
        }
        SettingsRow {
            name: "Secondes · écran verrouillé externe"
            icon: "lock"
            last: true
            SettingsSeg {
                plain: true
                options: [{ label: "Comme le portable", value: "auto" }, { label: "Oui", value: "on" }, { label: "Non", value: "off" }]
                value: Flags.extLockSeconds
                onPicked: (v) => Flags.extLockSeconds = v
            }
        }
    }

    ReglagesGroupe {
        visible: page.showAspect
        title: "Espaces de travail"

        SettingsRow {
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
            name: "Anneau de fenêtres"
            icon: "layers"
            LinkToggle { on: Flags.wsFill; onToggled: Flags.wsFill = !Flags.wsFill }
        }
        SettingsRow {
            name: "Une nuance par espace"
            icon: "palette"
            LinkToggle { on: Flags.wsColorful; onToggled: Flags.wsColorful = !Flags.wsColorful }
        }
        SettingsRow {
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
            name: "Masquage automatique"
            icon: "chevron-up"
            LinkToggle {
                on: Flags.autoHide
                onToggled: Flags.autoHide = !Flags.autoHide
            }
        }
        SettingsRow {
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
            name: "Suivre les téléchargements"
            icon: "download"
            LinkToggle {
                on: Flags.downloadsOn
                onToggled: Flags.downloadsOn = !Flags.downloadsOn
            }
        }
        SettingsRow {
            name: "Suivre les torrents"
            icon: "download"
            LinkToggle {
                on: Flags.torrentsOn
                onToggled: Flags.torrentsOn = !Flags.torrentsOn
            }
        }
        SettingsRow {
            name: "Débit Internet"
            icon: "gauge"
            SettingsSeg {
                plain: true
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
            name: "Débit : s'effacer sous une fenêtre"
            info: "Quand une fenêtre passe sous la bulle de débit (en haut à droite), elle disparaît et laisse passer les clics : plus de gêne sur les extensions et le menu du navigateur."
            icon: "eye"
            LinkToggle {
                on: Flags.netAvoidWindows
                onToggled: Flags.netAvoidWindows = !Flags.netAvoidWindows
            }
        }
        SettingsRow {
            name: "Jellysync au survol seulement"
            icon: "eye"
            LinkToggle {
                on: Flags.jellyHoverOnly
                onToggled: Flags.jellyHoverOnly = !Flags.jellyHoverOnly
            }
        }
        SettingsRow {
            visible: page.isStrip
            name: "Lecture au survol (Barre)"
            icon: "play"
            LinkToggle {
                on: Flags.stripHoverMedia
                onToggled: Flags.stripHoverMedia = !Flags.stripHoverMedia
            }
        }
        SettingsRow {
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
            visible: !Ui.material
            name: "Opacité"
            icon: "eye"
            ReglagesSlider {
                from: 0.4; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: Flags.pillOpacity
                onCommitted: (v) => Flags.pillOpacity = v
            }
        }
        SettingsRow {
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
            name: "Témoin dans l'île"
            icon: "bell"
            LinkToggle { on: Flags.hiddenNotify; onToggled: Flags.hiddenNotify = !Flags.hiddenNotify }
        }
        SettingsRow {
            name: "Plateau dans l'île"
            icon: "app-window"
            LinkToggle { on: Flags.hiddenTray; onToggled: Flags.hiddenTray = !Flags.hiddenTray }
        }
        SettingsRow {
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
