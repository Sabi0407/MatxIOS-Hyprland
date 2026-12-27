pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../Singletons"

/**
 * Page « Son » de la fenêtre Réglages : sortie et entrée par défaut (liste des
 * appareils PipeWire, clic = choisir), volume et coupure de chacun, volume
 * maximum (100 ou 150 %, aussi pour les touches de volume), volume par appli,
 * micro anti-bruit (RNNoise, micro-antibruit.sh), test du micro (Casque.qml)
 * et sons du système (Sounds.qml).
 */
Column {
    id: page

    property string tab: ""

    width: parent ? parent.width : 0
    spacing: Ui.pageGap

    readonly property var nodes: Pipewire.nodes.values
    readonly property var sinks: page.nodes.filter(function (n) { return n && n.audio && n.isSink && !n.isStream; })
    readonly property var sources: page.nodes.filter(function (n) { return n && n.audio && !n.isSink && !n.isStream && (n.name || "").indexOf(".monitor") < 0; })
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    /** Applis qui jouent du son en ce moment (flux de sortie PipeWire). */
    readonly property var apps: page.nodes.filter(function (n) {
        if (!n || !n.isStream || !n.isSink || !n.audio) return false;
        var p = n.properties || {};
        return !p["media.class"] || p["media.class"] === "Stream/Output/Audio";
    })
    function appName(n) {
        var p = n.properties || {};
        return p["application.name"] || n.description || n.name || "Appli";
    }

    // Sans suivi, volume et muet ne sont ni lus ni modifiables.
    PwObjectTracker { objects: page.sinks.concat(page.sources).concat(page.apps) }

    /** Plafond du volume (1 ou 1,5) : curseurs d'ici et touches de volume (keybindings.lua). */
    readonly property real maxVol: Flags.soundMaxVolume / 100
    function setMax(pct) {
        Flags.soundMaxVolume = pct;
        var lim = (pct / 100).toFixed(1);
        Quickshell.execDetached(["sh", "-c",
            "sed -i -E 's/wpctl set-volume (-l [0-9.]+ )?@DEFAULT_AUDIO_SINK@ 5%\\+/wpctl set-volume -l " + lim + " @DEFAULT_AUDIO_SINK@ 5%+/' \"$HOME/.config/hypr/configs/keybindings.lua\" && hyprctl reload >/dev/null"]);
        if (page.sink && page.sink.audio && page.sink.audio.volume > pct / 100)
            page.sink.audio.volume = pct / 100;
    }

    /** Micro actif = au moins un micro (matériel ou anti-bruit) n'est pas coupé ; l'interrupteur les coupe tous. */
    readonly property bool micOn: page.sources.some(function (n) { return n.audio && !n.audio.muted; })
    function setMic(on) {
        for (var i = 0; i < page.sources.length; i++)
            if (page.sources[i].audio) page.sources[i].audio.muted = !on;
    }

    function label(n) { return n ? (n.description || n.nickname || n.name || "Appareil") : "—"; }

    // Micro anti-bruit : actif si son fichier PipeWire existe.
    property bool antibruit: false
    readonly property string abScript: Quickshell.env("HOME") + "/.config/Scripts/system/appareils/micro-antibruit.sh"
    Process {
        id: abProbe
        running: true
        command: ["test", "-f", Quickshell.env("HOME") + "/.config/pipewire/pipewire.conf.d/99-micro-antibruit.conf"]
        onExited: (code) => page.antibruit = code === 0
    }
    Process {
        id: abSet
        onExited: abProbe.running = true
    }

    readonly property var otherSinks: page.sinks.filter(function (n) { return n !== page.sink; })
    readonly property var otherSources: page.sources.filter(function (n) { return n !== page.source; })

    // ── SORTIE ─────────────────────────────────────────────────────────
    ReglagesGroupe {
        shown: page.tab !== "test"
        title: "Sortie"

        SettingsRow {
            name: "Volume"
            status: Casque.outLabel
            icon: page.sink && page.sink.audio && page.sink.audio.muted ? "speaker-off" : Casque.outIcon
            Row {
                spacing: 12
                ReglagesSlider {
                    from: 0; to: 1; step: 0.01; continuous: true
                    format: function (v) { return Math.round(v * (page.maxVol) * 100) + " %"; }
                    accent: ((Casque.onHeadphones && page.sink && page.sink.audio && page.sink.audio.volume * 100 > Casque.limit) || (page.sink && page.sink.audio && page.sink.audio.volume > 1.001)) ? Theme.stateBad : Theme.vermLit
                    anchors.verticalCenter: parent.verticalCenter
                    value: page.sink && page.sink.audio ? page.sink.audio.volume / page.maxVol : 0
                    onCommitted: (v) => { if (page.sink && page.sink.audio) page.sink.audio.volume = v * page.maxVol; }
                }
                LinkToggle {
                    anchors.verticalCenter: parent.verticalCenter
                    on: !!(page.sink && page.sink.audio && !page.sink.audio.muted)
                    onToggled: if (page.sink && page.sink.audio) page.sink.audio.muted = !page.sink.audio.muted
                }
            }
        }

        SettingsRow {
            info: "Où s'affiche le volume quand tu le changes : dans l'île ou en curseur vertical à gauche."
            name: "Indicateur de volume"
            icon: "gauge"
            last: true
            ReglagesSelect {
                options: [{ label: "Dans l'île", value: "ile" }, { label: "Vertical", value: "vertical" }]
                value: Flags.osdPlace
                onPicked: (v) => Flags.osdPlace = v
            }
        }
    }

    // ── MICRO ──────────────────────────────────────────────────────────
    ReglagesGroupe {
        shown: page.tab !== "test"
        title: "Micro"

        SettingsRow {
            name: "Micro"
            status: (page.micOn ? "Activé" : "Coupé") + " · " + Casque.micLabel
            icon: page.micOn ? (Casque.plugged && Casque.mic ? "headphones" : "mic") : "mic-off"
            LinkToggle {
                on: page.micOn
                onToggled: page.setMic(!page.micOn)
            }
        }
        SettingsRow {
            info: "Filtre les bruits de fond du micro (clavier, ventilateur)."
            name: "Réduction de bruit"
            icon: "waves"
            last: true
            LinkToggle {
                on: page.antibruit
                onToggled: {
                    if (abSet.running) return;
                    abSet.command = [page.abScript, page.antibruit ? "off" : "on"];
                    abSet.running = true;
                }
            }
        }
    }
    ReglagesGroupe {
        shown: page.tab === "test"
        title: "Tester le micro"
        SettingsRow {
            info: "Enregistre quelques secondes puis les rejoue, pour vérifier le micro du PC."
            name: "Tester le micro du PC"
            status: Casque.auditPhase === "pc" ? "Silence 2 s, puis parle quand « PARLE » s'affiche"
                : Casque.auditPc.length ? "Résultat : " + Casque.auditPc : "Micro intégré · silence, puis parle 4 s"
            icon: "mic"
            ReglagesBouton {
                label: Casque.auditPhase.length ? "…" : "Tester"
                enabled: Casque.auditPhase.length === 0 && Casque.testPhase.length === 0
                onClicked: Casque.audit("pc")
            }
        }
        SettingsRow {
            info: "Enregistre quelques secondes puis les rejoue, pour vérifier le micro du casque."
            name: "Tester le micro du casque"
            last: true
            status: !Casque.plugged ? "Aucun casque dans la prise du PC"
                : Casque.auditPhase === "casque" ? "Silence 2 s, puis parle quand « PARLE » s'affiche"
                : Casque.auditCasque.length ? "Résultat : " + Casque.auditCasque : "Micro du casque · silence, puis parle 4 s"
            icon: "headphones"
            ReglagesBouton {
                label: Casque.auditPhase.length ? "…" : "Tester"
                enabled: Casque.auditPhase.length === 0 && Casque.testPhase.length === 0 && Casque.plugged
                onClicked: Casque.audit("casque")
            }
        }
    }

    // ── AUTRES SORTIES (avancé) ─────────────────────────────────────────
    ReglagesGroupe {
        shown: page.tab !== "test"
        adv: true
        title: "Options de sortie"

        SettingsRow {
            info: "Permet de monter le volume au-delà de 100 %."
            name: "Volume maximum"
            icon: "gauge"
            last: page.otherSinks.length === 0
            ReglagesSelect {
                options: [{ label: "100 %", value: 100 }, { label: "150 %", value: 150 }]
                value: Flags.soundMaxVolume
                onPicked: (v) => page.setMax(v)
            }
        }
        Repeater {
            model: page.otherSinks
            delegate: SettingsRow {
                id: srow
                required property var modelData
                required property int index
                name: page.label(srow.modelData)
                icon: "speaker"
                last: srow.index === page.otherSinks.length - 1
                ReglagesBouton {
                    label: "Utiliser"
                    onClicked: Pipewire.preferredDefaultAudioSink = srow.modelData
                }
            }
        }
    }

    // ── RÉGLAGES DU MICRO (avancé) ──────────────────────────────────────
    ReglagesGroupe {
        shown: page.tab !== "test"
        adv: true
        title: "Réglages du micro"

        SettingsRow {
            name: "Volume"
            status: Casque.micLabel
            icon: page.source && page.source.audio && page.source.audio.muted ? "mic-off" : (Casque.plugged && Casque.mic ? "headphones" : "mic")
            Row {
                spacing: 12
                ReglagesSlider {
                    from: 0; to: 1; step: 0.01; continuous: true
                    format: function (v) { return Math.round(v * 1 * 100) + " %"; }
                    anchors.verticalCenter: parent.verticalCenter
                    value: page.source && page.source.audio ? page.source.audio.volume : 0
                    onCommitted: (v) => { if (page.source && page.source.audio) page.source.audio.volume = v; }
                }
                LinkToggle {
                    anchors.verticalCenter: parent.verticalCenter
                    on: !!(page.source && page.source.audio && !page.source.audio.muted)
                    onToggled: if (page.source && page.source.audio) page.source.audio.muted = !page.source.audio.muted
                }
            }
        }
        SettingsRow {
            info: "Renvoie le micro du PC dans le casque en direct, pour t'entendre."
            name: "Écouter le micro du PC"
            status: Casque.testPhase === "rec" ? "Parlez… 5 s" : Casque.testPhase === "play" ? "Réécoute" : ""
            icon: "mic"
            ReglagesBouton {
                label: Casque.testPhase.length ? "…" : "Écouter"
                enabled: Casque.testPhase.length === 0
                onClicked: Casque.testMic("pc")
            }
        }
        SettingsRow {
            info: "Renvoie le micro du casque dans le casque en direct, pour t'entendre."
            name: "Écouter le micro du casque"
            status: !Casque.plugged ? "Aucun casque dans la prise du PC" : !Casque.mic ? "Ce casque n'a pas de micro" : Casque.testPhase === "rec" ? "Parlez… 5 s" : Casque.testPhase === "play" ? "Réécoute" : ""
            icon: "headphones"
            last: page.otherSources.length === 0
            ReglagesBouton {
                label: Casque.testPhase.length ? "…" : "Écouter"
                enabled: Casque.testPhase.length === 0 && Casque.mic
                onClicked: Casque.testMic("casque")
            }
        }
        Repeater {
            model: page.otherSources
            delegate: SettingsRow {
                id: mrow
                required property var modelData
                required property int index
                name: page.label(mrow.modelData)
                icon: "mic"
                last: mrow.index === page.otherSources.length - 1
                ReglagesBouton {
                    label: "Utiliser"
                    onClicked: Pipewire.preferredDefaultAudioSource = mrow.modelData
                }
            }
        }
    }

    // ── APPLIS (seulement quand une appli joue du son) ─────────────────
    ReglagesGroupe {
        adv: true
        shown: page.tab !== "test" && (page.apps.length > 0)
        title: "Applis"

        Repeater {
            model: page.apps
            delegate: SettingsRow {
                id: arow
                required property var modelData
                required property int index
                name: page.appName(arow.modelData)
                icon: arow.modelData.audio && arow.modelData.audio.muted ? "speaker-off" : "speaker"
                last: arow.index === page.apps.length - 1
                Row {
                    spacing: 12
                    ReglagesSlider {
                        from: 0; to: 1; step: 0.01; continuous: true
                        format: function (v) { return Math.round(v * (page.maxVol) * 100) + " %"; }
                        anchors.verticalCenter: parent.verticalCenter
                        trackWidth: 150
                        value: arow.modelData.audio ? arow.modelData.audio.volume / page.maxVol : 0
                        onCommitted: (v) => { if (arow.modelData.audio) arow.modelData.audio.volume = v * page.maxVol; }
                    }
                    LinkToggle {
                        anchors.verticalCenter: parent.verticalCenter
                        on: !!(arow.modelData.audio && !arow.modelData.audio.muted)
                        onToggled: if (arow.modelData.audio) arow.modelData.audio.muted = !arow.modelData.audio.muted
                    }
                }
            }
        }
    }

    // ── SONS DU SYSTÈME ────────────────────────────────────────────────
    ReglagesGroupe {
        shown: page.tab !== "test"
        adv: true
        title: "Sons du système"

        SettingsRow {
            info: "Volume des petits sons de l'île (notifications, branchements)."
            name: "Volume des sons"
            icon: "speaker"
            ReglagesSlider {
                from: 0.1; to: 1; step: 0.05
                format: function (v) { return Math.round(v * 100) + " %"; }
                value: Flags.soundLevel
                onCommitted: (v) => { Flags.soundLevel = v; Sounds.play("message", true); }
            }
        }
        SoundRow { name: "Notification"; on: Flags.soundNotif; sound: "message"; onToggled: Flags.soundNotif = !Flags.soundNotif }
        SoundRow { name: "Capture d'écran"; on: Flags.soundCapture; sound: "screen-capture"; onToggled: Flags.soundCapture = !Flags.soundCapture }
        SoundRow { name: "Chargeur"; on: Flags.soundPower; sound: "power-plug"; onToggled: Flags.soundPower = !Flags.soundPower }
        SoundRow { name: "Changement de volume"; on: Flags.soundVolume; sound: "audio-volume-change"; last: true; onToggled: Flags.soundVolume = !Flags.soundVolume }
    }

    // ── BRANCHEMENTS ───────────────────────────────────────────────────
    ReglagesGroupe {
        shown: page.tab !== "test"
        title: "Branchements"

        SettingsRow {
            name: "Annoncer dans l'île"
            info: "Chargeur, casque et périphériques USB : une annonce dans l'île quand tu les branches."
            icon: "usb"
            last: true
            LinkToggle {
                on: Flags.plugReact
                onToggled: Flags.plugReact = !Flags.plugReact
            }
        }
    }

    /** Ligne d'un son : bouton écouter + interrupteur. */
    component SoundRow: SettingsRow {
        id: sr
        property bool on: false
        property string sound: ""
        signal toggled()
        icon: "bell"
        Row {
            spacing: 10
            ReglagesBouton {
                anchors.verticalCenter: parent.verticalCenter
                label: ""
                icon: "play"
                onClicked: Sounds.play(sr.sound, true)
            }
            LinkToggle {
                anchors.verticalCenter: parent.verticalCenter
                on: sr.on
                onToggled: sr.toggled()
            }
        }
    }
}
