pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Page « Scratchpad » de la fenêtre Réglages : réglages de chaque scratchpad à sa sortie (Super+M) — taille, position, appli
 * à côté (Thunar, Terminal, Obsidian, VSCodium : comme Telegram) —, animation d'ouverture (look.lua
 * via hypr-look-set.py, clé sp_style), applis préchargées cachées à
 * l'ouverture de session (scratchpad-comms.sh preload), fermeture des applis
 * oubliées (scratchpad-autohide.py) et point « non lu » dans l'île.
 * Les listes vivent dans Flags (scratchPreload, scratchIdleApps).
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property var apps: [
        { id: "signal",      label: "Signal",      icon: "signal-desktop" },
        { id: "telegram",    label: "Telegram",    icon: "org.telegram.desktop" },
        { id: "zapfast",     label: "ZapFast",     icon: "zapfast" },
        { id: "proton-pass", label: "Proton Pass", icon: "proton-pass" },
        { id: "spotify",     label: "Spotify",     icon: "spotify-client" },
        { id: "localsend",   label: "LocalSend",   icon: "localsend" },
        { id: "qbittorrent", label: "qBittorrent", icon: "qbittorrent" },
        { id: "terminal",    label: "Terminal",    icon: "kitty" }
    ]
    // qBittorrent n'est jamais fermé tout seul : un téléchargement tournerait.
    readonly property var idleApps: page.apps.filter(function (a) { return a.id !== "qbittorrent"; })

    function list(json) { try { return JSON.parse(json); } catch (e) { return []; } }
    readonly property var preload: page.list(Flags.scratchPreload)
    readonly property var idle: page.list(Flags.scratchIdleApps)
    function flip(arr, id) {
        var o = arr.slice(), i = o.indexOf(id);
        if (i >= 0) o.splice(i, 1); else o.push(id);
        return JSON.stringify(o);
    }
    // ── Réglages par scratchpad (Flags.scratchApps, lus par scratchpad-comms.sh) : mêmes défauts que le script
    readonly property var placeApps: page.apps.concat([{ id: "veracrypt", label: "VeraCrypt", icon: "veracrypt", key: "Super+Alt+V" }])
    readonly property var keys: ({ "proton-pass": "Super+Alt+Tab", "qbittorrent": "Super+Q", "spotify": "Super+Alt+1", "signal": "Super+Alt+2",
                                   "telegram": "Super+Alt+3", "terminal": "Dock", "localsend": "Dock", "zapfast": "Super+Alt+5", "veracrypt": "Super+Alt+V" })
    readonly property var appOpts: page.list2(Flags.scratchApps)
    function list2(json) { try { var o = JSON.parse(json); return o && typeof o === "object" ? o : {}; } catch (e) { return {}; } }
    function def(app, key) {
        if (key === "size") return app === "terminal" ? "large" : "normal";
        if (key === "place") return app === "telegram" ? "left" : "center";
        return app === "telegram" ? "thunar" : "none";
    }
    function opt(app, key) {
        var a = page.appOpts[app];
        if (key === "companion" && a && a.companion === undefined && a.thunar === true) return "thunar";   // ancien réglage « Thunar à côté »
        return a && a[key] !== undefined ? a[key] : page.def(app, key);
    }
    function setOpt(app, key, v) {
        var o = JSON.parse(JSON.stringify(page.appOpts));
        if (!o[app]) o[app] = {};
        o[app][key] = v;
        Flags.scratchApps = JSON.stringify(o);
    }
    function iconOf(name) {
        return Quickshell.hasThemeIcon(name) ? Quickshell.iconPath(name, "application-x-executable") : "";
    }

    // ── Animation (look.lua) ──
    readonly property string helper: Quickshell.env("HOME") + "/.config/Scripts/quickshell/hypr-look-set.py"
    property string spStyle: ""
    property string message: ""
    Process {
        id: getter
        running: true
        command: ["python3", page.helper, "get"]
        stdout: StdioCollector { onStreamFinished: { try { page.spStyle = JSON.parse(this.text).sp_style || ""; } catch (e) {} } }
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

    ReglagesNote {
        bad: true
        visible: page.message.length > 0
        width: parent.width
        text: page.message
        wrapMode: Text.WordWrap
    }

    ReglagesGroupe {
        title: "Chaque scratchpad"

        Repeater {
            model: page.placeApps
            delegate: SettingsRow {
                id: arow
                required property var modelData
                required property int index
                name: arow.modelData.label
                status: page.keys[arow.modelData.id] || ""
                iconSource: page.iconOf(arow.modelData.icon)
                icon: "app-window"
                last: false
                Row {
                    spacing: 8
                    ReglagesSelect {
                        width: 118
                        options: [{ label: "Petite", value: "small" }, { label: "Normale", value: "normal" }, { label: "Grande", value: "large" }, { label: "Très grande", value: "xl" }]
                        value: page.opt(arow.modelData.id, "size")
                        onPicked: (v) => page.setOpt(arow.modelData.id, "size", v)
                    }
                    SettingsSeg {
                        plain: true
                        width: 104
                        options: [{ label: "Gauche", value: "left" }, { label: "Centre", value: "center" }, { label: "Droite", value: "right" }]
                        value: page.opt(arow.modelData.id, "place")
                        onPicked: (v) => page.setOpt(arow.modelData.id, "place", v)
                    }
                    ReglagesSelect {
                        width: 150
                        options: [{ label: "Rien à côté", value: "none" }, { label: "Thunar", value: "thunar" }, { label: "Terminal", value: "terminal" },
                                  { label: "Obsidian", value: "obsidian" }, { label: "VSCodium", value: "codium" }]
                        value: page.opt(arow.modelData.id, "companion")
                        onPicked: (v) => page.setOpt(arow.modelData.id, "companion", v)
                    }
                }
            }
        }
        SettingsRow {
            info: "Remet la liste des applis cachées et leurs réglages d'origine."
            flag: "scratchApps"
            name: "Tout remettre par défaut"
            icon: "refresh"
            last: true
            ReglagesBouton { label: "Remettre"; enabled: Flags.scratchApps !== "{}"; onClicked: Flags.scratchApps = "{}" }
        }
    }

    ReglagesGroupe {
        title: "Animation"

        SettingsRow {
            info: "Animation quand une appli cachée apparaît ou disparaît."
            name: "Ouverture et fermeture"
            icon: "sparkles"
            last: true
            ReglagesSelect{
                options: [{ label: "Glisser + fondu", value: "slidefadevert" }, { label: "Glisser", value: "slidevert" },
                          { label: "De côté", value: "slidefade" }, { label: "Côté", value: "slide" }, { label: "Fondu", value: "fade" }]
                value: page.spStyle
                onPicked: (v) => {
                    if (setter.running) return;
                    page.spStyle = v;
                    setter.command = ["python3", page.helper, "set", "sp_style", v];
                    setter.running = true;
                }
            }
        }
    }

    ReglagesGroupe {
        adv: true
        title: "Préchargement"
        note: "Lancées cachées à l'ouverture de session : le premier raccourci les montre aussitôt."

        Repeater {
            model: page.apps
            delegate: SettingsRow {
                id: prow
                required property var modelData
                required property int index
                name: prow.modelData.label
                iconSource: page.iconOf(prow.modelData.icon)
                icon: "app-window"
                last: prow.index === page.apps.length - 1
                LinkToggle {
                    on: page.preload.indexOf(prow.modelData.id) >= 0
                    onToggled: Flags.scratchPreload = page.flip(page.preload, prow.modelData.id)
                }
            }
        }
    }

    ReglagesGroupe {
        adv: true
        title: "Applis oubliées"
        note: "Fermées après ce délai passé cachées, pour rendre la RAM. Super+Maj+T rouvre la dernière fermée."

        SettingsRow {
            info: "Ferme une appli cachée restée inutilisée pendant ce délai."
            flag: "scratchIdleMin"
            name: "Fermer après"
            icon: "clock"
            last: Flags.scratchIdleMin === 0
            ReglagesSelect{
                options: [{ label: "Jamais", value: 0 }, { label: "15 min", value: 15 }, { label: "30 min", value: 30 },
                          { label: "1 h", value: 60 }, { label: "2 h", value: 120 }]
                value: Flags.scratchIdleMin
                onPicked: (v) => Flags.scratchIdleMin = v
            }
        }
        Repeater {
            model: Flags.scratchIdleMin > 0 ? page.idleApps : []
            delegate: SettingsRow {
                id: irow
                required property var modelData
                required property int index
                readonly property bool kept: page.preload.indexOf(irow.modelData.id) >= 0
                name: irow.modelData.label
                status: irow.kept ? "Préchargée : reste ouverte"
                    : irow.modelData.id === "spotify" ? "Jamais pendant la lecture" : ""
                iconSource: page.iconOf(irow.modelData.icon)
                icon: "app-window"
                last: irow.index === page.idleApps.length - 1
                LinkToggle {
                    opacity: irow.kept ? 0.4 : 1
                    on: !irow.kept && page.idle.indexOf(irow.modelData.id) >= 0
                    onToggled: if (!irow.kept) Flags.scratchIdleApps = page.flip(page.idle, irow.modelData.id)
                }
            }
        }
    }

    ReglagesGroupe {
        adv: true
        title: "Icônes dans l'île"

        SettingsRow {
            info: "Un point sur l'icône de l'appli quand elle a des messages non lus."
            flag: "scratchBadge"
            name: "Point des messages non lus"
            icon: "bell"
            last: true
            LinkToggle {
                on: Flags.scratchBadge
                onToggled: Flags.scratchBadge = !Flags.scratchBadge
            }
        }
    }
}
