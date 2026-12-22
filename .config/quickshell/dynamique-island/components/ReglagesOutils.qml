pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../Singletons"

/**
 * Page « Outils » de la fenêtre Réglages : réglages de l'enregistreur d'écran
 * (ScreenRec / Flags.record*), presse-papiers (cliphist) et accès aux grandes
 * fenêtres de l'île (archiver, Git).
 */
Column {
    id: page

    property string tab: "enregistreur"

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property string island: Quickshell.env("HOME") + "/.config/quickshell/dynamique-island"
    function ipc(fn) { Quickshell.execDetached(["qs", "-p", page.island, "ipc", "call", "dynamique-island", fn]); }
    /** Ouvre une page de l'île dans sa carte (sous-vue de la carte Wi-Fi). */
    function card(view) { Quickshell.execDetached(["qs", "-p", page.island, "ipc", "call", "dynamique-island", "wifiCardView", "", view]); }

    Component.onCompleted: Cliphist.refresh()

    // ═══ ENREGISTREUR ══════════════════════════════════════════════════
    ReglagesGroupe {
        visible: page.tab === "enregistreur"
        title: "Enregistreur d'écran"

        SettingsRow {
            info: "Qualité de la vidéo : plus haute, plus le fichier est lourd."
            name: "Qualité"
            icon: "video"
            ReglagesSelect{
                options: [{ label: "Moyenne", value: "medium" }, { label: "Haute", value: "high" }, { label: "Ultra", value: "ultra" }, { label: "Sans perte", value: "lossless" }]
                value: ScreenRec.quality
                onPicked: (v) => ScreenRec.quality = v
            }
        }
        SettingsRow {
            info: "Fluidité de la vidéo."
            name: "Images par seconde"
            icon: "gauge"
            SettingsSeg {
plain: true
                options: [{ label: "30", value: 30 }, { label: "60", value: 60 }]
                value: ScreenRec.fps
                onPicked: (v) => ScreenRec.fps = v
            }
        }
        SettingsRow {
            info: "Délai avant le début de l'enregistrement."
            flag: "recordCountdown"
            name: "Compte à rebours"
            icon: "stopwatch"
            ReglagesSelect{
                options: [{ label: "Aucun", value: 0 }, { label: "3 s", value: 3 }, { label: "5 s", value: 5 }, { label: "10 s", value: 10 }]
                value: Flags.recordCountdown
                onPicked: (v) => Flags.recordCountdown = v
            }
        }
        SettingsRow {
            info: "Le curseur apparaît dans la vidéo."
            flag: "recordCursor"
            name: "Curseur visible"
            icon: "cursor"
            LinkToggle {
                on: Flags.recordCursor
                onToggled: Flags.recordCursor = !Flags.recordCursor
            }
        }
        SettingsRow {
            info: "Enregistre aussi ta voix."
            flag: "recordMic"
            name: "Micro"
            icon: "mic"
            LinkToggle {
                on: Flags.recordMic
                onToggled: Flags.recordMic = !Flags.recordMic
            }
        }
        SettingsRow {
            info: "Enregistre le son des applis."
            flag: "recordDesktop"
            name: "Son du bureau"
            icon: "speaker"
            LinkToggle {
                on: Flags.recordDesktop
                onToggled: Flags.recordDesktop = !Flags.recordDesktop
            }
        }
        SettingsRow {
            info: "Dossier où sont rangées les vidéos."
            name: "Dossier"
            status: Flags.recordDir.replace(Quickshell.env("HOME"), "~")
            icon: "folder"
            last: true
            ReglagesBouton {
                label: "Ouvrir"
                onClicked: Quickshell.execDetached(["thunar", Flags.recordDir])
            }
        }
    }

    // ═══ PRESSE-PAPIERS ════════════════════════════════════════════════
    ReglagesGroupe {
        visible: page.tab === "presse"
        title: "Presse-papiers"

        SettingsRow {
            name: Cliphist.count + " élément" + (Cliphist.count > 1 ? "s" : "") + " dans l'historique"
            icon: "clipboard"
            last: true
            Row {
                spacing: 8
                ReglagesBouton {
                    label: "Ouvrir"
                    onClicked: Quickshell.execDetached(["qs", "-p", page.island, "ipc", "call", "dynamique-island", "clipboard", ""])
                }
                ReglagesBouton {
                    danger: true
                    icon: "trash"
                    enabled: Cliphist.count > 0
                    onClicked: Cliphist.wipe()
                }
            }
        }
    }
}
