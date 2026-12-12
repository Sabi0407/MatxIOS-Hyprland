pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Fenêtres » de la fenêtre Réglages : apparence des fenêtres Hyprland
 * (espacements, bordure, arrondi, flou, animations), écrite dans look.lua par
 * hypr-look-set.py (sauvegarde, rechargement, retour arrière si erreur), plus
 * disposition et bureaux (ReglagesDisposition.qml).
 */
Column {
    id: page

    property string tab: "forme"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string helper: Quickshell.env("HOME") + "/.config/Scripts/quickshell/hypr-look-set.py"
    property var look: ({})
    property string message: ""

    Process {
        id: getter
        running: true
        command: ["python3", page.helper, "get"]
        stdout: StdioCollector { onStreamFinished: { try { page.look = JSON.parse(this.text); } catch (e) {} } }
    }
    Process {
        id: setter
        stdout: StdioCollector {
            onStreamFinished: {
                var out = this.text.trim();
                page.message = out.indexOf("OK") === 0 ? "" : out.replace(/^ERREUR: /, "");
                getter.running = true;
            }
        }
    }
    /** Groupes d'opacité « active inactive » : le curseur règle l'active,
     *  l'inactive suit en gardant le même écart. */
    function opA(pair) { return parseFloat(String(pair || "1 1").split(" ")[0]); }
    function opPair(pair, a) {
        var p = String(pair || "1 1").split(" ").map(parseFloat);
        var b = Math.max(0.3, a - (p[0] - p[1]));
        return a.toFixed(2) + " " + b.toFixed(2);
    }

    function set(key, v) {
        if (setter.running) return;
        var o = Object.assign({}, page.look);
        o[key] = v;
        page.look = o;
        setter.command = ["python3", page.helper, "set", key, String(v)];
        setter.running = true;
    }

    Text {
        visible: page.message.length > 0
        width: parent.width
        text: page.message
        wrapMode: Text.WordWrap
        color: Theme.stateBad
        font.family: Theme.fontUi
        font.pixelSize: 11
    }

    ReglagesGroupe {
        visible: page.tab === "forme"
        title: "Forme des fenêtres"

        SettingsRow {
            name: "Espace entre les fenêtres"
            icon: "layers"
            ReglagesSlider {
                from: 0; to: 20; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.look.gaps_in === undefined ? 0 : page.look.gaps_in
                onCommitted: (v) => page.set("gaps_in", Math.round(v))
            }
        }
        SettingsRow {
            name: "Marge autour de l'écran"
            icon: "expand"
            ReglagesSlider {
                from: 0; to: 40; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.look.gaps_out === undefined ? 0 : page.look.gaps_out
                onCommitted: (v) => page.set("gaps_out", Math.round(v))
            }
        }
        SettingsRow {
            name: "Épaisseur de la bordure"
            icon: "app-window"
            ReglagesSlider {
                from: 0; to: 6; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.look.border_size === undefined ? 0 : page.look.border_size
                onCommitted: (v) => page.set("border_size", Math.round(v))
            }
        }
        SettingsRow {
            name: "Arrondi des coins"
            icon: "scaling"
            last: true
            ReglagesSlider {
                from: 0; to: 24; step: 1
                format: function (v) { return Math.round(v) + " px"; }
                value: page.look.rounding === undefined ? 0 : page.look.rounding
                onCommitted: (v) => page.set("rounding", Math.round(v))
            }
        }
    }

    // ═══ TRANSPARENCE ═════════════════════════════════════════════════
    ReglagesGroupe {
        visible: page.tab === "transparence" && !Ui.material
        title: "Fenêtres"

        SettingsRow {
            name: "Fenêtre active"
            icon: "app-window"
            ReglagesSlider {
                from: 0.5; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.look.active_opacity === undefined ? 0.5 : page.look.active_opacity
                onCommitted: (v) => page.set("active_opacity", v)
            }
        }
        SettingsRow {
            name: "Fenêtres inactives"
            icon: "layers"
            ReglagesSlider {
                from: 0.4; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.look.inactive_opacity === undefined ? 0.4 : page.look.inactive_opacity
                onCommitted: (v) => page.set("inactive_opacity", v)
            }
        }
        SettingsRow {
            name: "Applis hors île"
            info: "Opacité de Thunar, Obsidian, VSCodium et des scratchpads (style Glass seulement)."
            icon: "grid"
            visible: !Ui.material
            ReglagesSlider {
                from: 0.4; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.opA(page.look.op_apps)
                onCommitted: (v) => page.set("op_apps", page.opPair(page.look.op_apps, v))
            }
        }
        SettingsRow {
            name: "Assombrir les fenêtres inactives"
            icon: "moon"
            last: !page.look.dim_inactive
            LinkToggle {
                on: !!page.look.dim_inactive
                onToggled: page.set("dim_inactive", !page.look.dim_inactive)
            }
        }
        SettingsRow {
            visible: !!page.look.dim_inactive
            name: "Force de l'assombrissement"
            icon: "sun"
            last: true
            ReglagesSlider {
                from: 0.05; to: 0.6; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.look.dim_strength === undefined ? 0.05 : page.look.dim_strength
                onCommitted: (v) => page.set("dim_strength", v)
            }
        }
    }

    /** Ambiances : un clic règle d'un coup vitesse, mouvement, ouverture, fermeture,
     *  bureaux et scratchpads (hypr-look-set.py set-many : une écriture, un rechargement). */
    readonly property var moods: ({
        none:    ["animations=false"],
        minimal: ["animations=true", "anim_speed=rapide", "anim_curve=doux", "win_in=fondu", "win_out=fondu", "ws_style=fade", "sp_style=fade"],
        propre:  ["animations=true", "anim_speed=normal", "anim_curve=doux", "win_in=zoom", "win_out=zoom", "ws_style=slidefade", "sp_style=fade"],
        ninja:   ["animations=true", "anim_speed=rapide", "anim_curve=vif", "win_in=slide", "win_out=slide", "ws_style=slide", "sp_style=slidevert"],
        rebond:  ["animations=true", "anim_speed=normal", "anim_curve=rebond", "win_in=zoomfort", "win_out=zoomfort", "ws_style=slidefade", "sp_style=slidefadevert"],
        genie:   ["animations=true", "anim_speed=normal", "anim_curve=doux", "win_in=gnomed", "win_out=gnomed", "ws_style=slidefadevert", "sp_style=slidefadevert"]
    })
    function applyMood(name) {
        if (setter.running || !page.moods[name]) return;
        setter.command = ["python3", page.helper, "set-many"].concat(page.moods[name]);
        setter.running = true;
    }

    ReglagesGroupe {
        visible: page.tab === "animations"
        title: "Ambiance"

        SettingsRow {
            name: "Ambiance des animations"
            icon: "sparkles"
            last: true
            ReglagesSelect {
                placeholder: "Choisir"
                options: [{ label: "Propre", value: "propre" }, { label: "Minimal", value: "minimal" }, { label: "Ninja", value: "ninja" },
                          { label: "Rebond", value: "rebond" }, { label: "Génie", value: "genie" }, { label: "Aucune", value: "none" }]
                value: ""
                onPicked: (v) => page.applyMood(v)
            }
        }
    }

    ReglagesGroupe {
        folded: true
        visible: page.tab === "animations"
        title: "Fenêtres et bureaux (Hyprland)"

        SettingsRow {
            name: "Animations"
            icon: "sparkles"
            last: !page.look.animations
            LinkToggle {
                on: !!page.look.animations
                onToggled: page.set("animations", !page.look.animations)
            }
        }
        SettingsRow {
            visible: !!page.look.animations
            name: "Vitesse des fenêtres"
            icon: "gauge"
            SettingsSeg {
plain: true
                options: [{ label: "Rapide", value: "rapide" }, { label: "Normale", value: "normal" }, { label: "Lente", value: "lent" }]
                value: page.look.anim_speed
                onPicked: (v) => page.set("anim_speed", v)
            }
        }
        SettingsRow {
            visible: !!page.look.animations
            name: "Mouvement des fenêtres"
            icon: "waves"
            last: true
            SettingsSeg {
plain: true
                options: [{ label: "Doux", value: "doux" }, { label: "Rebond", value: "rebond" }, { label: "Vif", value: "vif" }]
                value: page.look.anim_curve
                onPicked: (v) => page.set("anim_curve", v)
            }
        }
    }

    // Retour aux réglages par défaut (= la config du 20/10/2026, look-defaults.json)
    ReglagesGroupe {
        visible: page.tab === "forme" || page.tab === "animations" || page.tab === "transparence"
        title: "Par défaut"
        folded: true

        SettingsRow {
            name: page.tab === "forme" ? "Rétablir la forme par défaut"
                : page.tab === "transparence" ? "Rétablir la transparence par défaut" : "Rétablir les animations par défaut"
            status: page.tab === "forme" ? "Espacements, bordure et arrondi d'origine"
                : page.tab === "transparence" ? "Opacités, flou et île d'origine"
                : "Animations d'Hyprland d'origine"
            icon: "undo"
            last: true
            ReglagesBouton {
                label: "Rétablir"
                enabled: !!page.look.has_defaults && !setter.running
                onClicked: {
                    if (page.tab === "transparence")
                        Flags.pillOpacity = 1.0;
                    if (page.tab === "animations") {
                        Flags.reduceMotion = false;
                        Flags.islandMotion = "normale";
                        Flags.islandEasing = "doux";
                    }
                    setter.command = ["python3", page.helper, "reset", page.tab];
                    setter.running = true;
                }
            }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.tab === "transparence" && !Ui.material
        title: "Par type d'appli"
        folded: true

        SettingsRow {
            name: "Terminal"
            icon: "terminal"
            ReglagesSlider {
                from: 0.5; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.opA(page.look.op_term)
                onCommitted: (v) => page.set("op_term", page.opPair(page.look.op_term, v))
            }
        }
        SettingsRow {
            name: "Navigateur et PDF"
            icon: "eye"
            last: true
            ReglagesSlider {
                from: 0.6; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.opA(page.look.op_web)
                onCommitted: (v) => page.set("op_web", page.opPair(page.look.op_web, v))
            }
        }
    }

    ReglagesGroupe {
        adv: true
        visible: page.tab === "transparence" && !Ui.material
        title: "Flou"
        folded: true

        SettingsRow {
            name: "Flou derrière les fenêtres"
            icon: "sparkles"
            last: !page.look.blur
            LinkToggle {
                on: !!page.look.blur
                onToggled: page.set("blur", !page.look.blur)
            }
        }
        SettingsRow {
            visible: !!page.look.blur
            name: "Force du flou"
            icon: "waves"
            ReglagesSlider {
                from: 1; to: 4; step: 1
                format: function (v) { return Math.round(v) + (v > 1 ? " passes" : " passe"); }
                value: page.look.blur_passes === undefined ? 1 : page.look.blur_passes
                onCommitted: (v) => page.set("blur_passes", Math.round(v))
            }
        }
        SettingsRow {
            visible: !!page.look.blur
            name: "Rayon"
            icon: "expand"
            ReglagesSlider {
                from: 1; to: 20; step: 1
                format: function (v) { return String(Math.round(v)); }
                value: page.look.blur_size === undefined ? 1 : page.look.blur_size
                onCommitted: (v) => page.set("blur_size", Math.round(v))
            }
        }
        SettingsRow {
            visible: !!page.look.blur
            name: "Couleurs"
            icon: "palette"
            ReglagesSlider {
                from: 0; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.look.blur_vibrancy === undefined ? 0 : page.look.blur_vibrancy
                onCommitted: (v) => page.set("blur_vibrancy", v)
            }
        }
        SettingsRow {
            visible: !!page.look.blur
            name: "Luminosité"
            icon: "sun"
            ReglagesSlider {
                from: 0.4; to: 1.3; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.look.blur_brightness === undefined ? 0.4 : page.look.blur_brightness
                onCommitted: (v) => page.set("blur_brightness", v)
            }
        }
        SettingsRow {
            visible: !!page.look.blur
            name: "Contraste"
            icon: "gauge"
            ReglagesSlider {
                from: 0.5; to: 1.5; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: page.look.blur_contrast === undefined ? 0.5 : page.look.blur_contrast
                onCommitted: (v) => page.set("blur_contrast", v)
            }
        }
        SettingsRow {
            visible: !!page.look.blur
            name: "Grain"
            icon: "sparkles"
            ReglagesSlider {
                from: 0; to: 0.15; step: 0.005
                format: function (v) { return v.toFixed(2).replace(".", ","); }
                value: page.look.blur_noise === undefined ? 0 : page.look.blur_noise
                onCommitted: (v) => page.set("blur_noise", v)
            }
        }
        SettingsRow {
            visible: !!page.look.blur
            name: "Voir directement le fond d'écran"
            info: "Le flou ignore les fenêtres derrière (plus léger)"
            icon: "wallpaper"
            last: true
            LinkToggle {
                on: !!page.look.blur_xray
                onToggled: page.set("blur_xray", !page.look.blur_xray)
            }
        }
    }

    // Onglets « Disposition » et « Bureaux » (hypr-layout-set.py).
    ReglagesDisposition {
        visible: page.tab === "disposition" || page.tab === "bureaux" || page.tab === "comportement"
        tab: page.tab
    }
}
