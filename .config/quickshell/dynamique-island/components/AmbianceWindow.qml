pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Fenêtre « Ambiance » (Super+Alt+Z, entrée « Ambiance » du lanceur Mod+Tab) : bruits de fond pour travailler.
 * Un clic sur une tuile lance le son (re-clic = arrêt en fondu), le curseur règle le volume en direct, l'arrêt automatique coupe tout
 * seul. Toute la logique (mpv, boucle, volume, minuteur) est dans Ambiance.qml ; les sons sont dans
 * ~/.local/share/dynamique-island/ambiance/ : glisser des fichiers audio sur la fenêtre (ou Ctrl+O) les convertit et les ajoute.
 * Deux visages suivant l'interrupteur de style : Material (pastille d'icône, tuiles tonales aux coins de 24, la tuile active se remplit)
 * et verre liquide / iOS (grand titre, capsule d'outils, tuiles de verre à pastille de couleur, filet d'accent sur la tuile active).
 * Briques : WinBtn, WinToolbar, WinCard, AppTitle.
 *   Échap fermer · Espace arrêter / reprendre le dernier son · ↑ ↓ volume · 1-9 lancer le son n° · Ctrl+O ajouter (sinon glisser-déposer)
 */
Rectangle {
    id: win

    property real s: Math.max(0.8, Math.min(1.3, Math.min(width / 560, height / 570)))
    signal closeRequested()

    gradient: Gradient {
        GradientStop { position: 0.0; color: Ui.winTop }
        GradientStop { position: 1.0; color: Ui.winBot }
    }
    readonly property bool mat: Ui.material
    readonly property real pad: (mat ? 24 : 18) * s
    readonly property int cols: width < 440 ? 2 : 3

    component Btn: WinBtn { s: win.s }

    Component.onCompleted: Ambiance.refresh()

    focus: true
    Keys.onPressed: (e) => {
        var ctrl = e.modifiers & Qt.ControlModifier;
        if (e.key === Qt.Key_Escape) win.closeRequested();
        else if (ctrl && e.key === Qt.Key_O) adder.running = true;
        else if (e.key === Qt.Key_Space) { if (Ambiance.alive) Ambiance.stop(); else if (Flags.ambLast !== "") Ambiance.play(Flags.ambLast); }
        else if (e.key === Qt.Key_Up) Ambiance.setVolume(Flags.ambVolume + 0.05);
        else if (e.key === Qt.Key_Down) Ambiance.setVolume(Flags.ambVolume - 0.05);
        else if (e.key >= Qt.Key_1 && e.key <= Qt.Key_9 && Ambiance.sounds.length >= e.key - Qt.Key_0) Ambiance.toggle(Ambiance.sounds[e.key - Qt.Key_1].id);
        else return;
        e.accepted = true;
    }

    Process {
        id: adder
        command: ["zenity", "--file-selection", "--multiple", "--separator=|", "--title=Ajouter des sons",
                  "--file-filter=Audio | *.mp3 *.ogg *.oga *.opus *.wav *.flac *.m4a"]
        stdout: StdioCollector {
            onStreamFinished: {
                var l = this.text.trim().split("|").filter(function (x) { return x.length > 0; });
                if (l.length) Ambiance.importFiles(l);
            }
        }
    }

    // ── En-tête
    Item {
        id: header
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        height: (win.mat ? 88 : 84) * win.s

        AppTitle {
            anchors.left: parent.left
            anchors.leftMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            s: win.s
            large: !win.mat
            maxW: header.width - 2 * win.pad - 150 * win.s
            icon: "waves"
            title: "Ambiance"
            subtitle: Ambiance.importing ? "Ajout des sons…"
                : Ambiance.alive && Ambiance.playing !== "" ? "En cours · " + Ambiance.labelOf(Ambiance.playing)
                : "Glissez des sons ici pour en ajouter"
        }
        // Un seul bouton, et seulement quand un son joue
        WinToolbar {
            visible: Ambiance.alive
            s: win.s
            anchors.right: parent.right
            anchors.rightMargin: win.pad
            anchors.verticalCenter: parent.verticalCenter
            Btn { bar: true; tip: "Tout arrêter"; keys: "Espace"; icon: "stop"; danger: true; onClicked: Ambiance.stop() }
        }
    }

    // ── Sons : une carte, tuiles en grille (Material : tuiles tonales, la tuile active se remplit ; iOS : tuiles de verre à pastille colorée)
    WinCard {
        id: soundsCard
        s: win.s
        anchors.top: header.bottom
        anchors.bottom: ctrl.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: win.pad
        anchors.rightMargin: win.pad
        anchors.bottomMargin: 10 * win.s

        Flickable {
            id: fl
            anchors.fill: parent
            anchors.margins: (win.mat ? 12 : 10) * win.s
            clip: true
            contentWidth: width
            contentHeight: grid.height
            boundsBehavior: Flickable.StopAtBounds

            Grid {
                id: grid
                width: fl.width
                columns: win.cols
                spacing: (win.mat ? 10 : 8) * win.s
                readonly property real cellW: (width - (columns - 1) * spacing) / columns

                Repeater {
                    model: Ambiance.sounds
                    delegate: Rectangle {
                        id: tile
                        required property var modelData
                        required property int index
                        readonly property bool on: Ambiance.alive && Ambiance.playing === modelData.id
                        readonly property color hue: Ambiance.hueOf(modelData.id)
                        width: grid.cellW
                        height: (win.mat ? 96 : 96) * win.s
                        radius: (win.mat ? (tArea.pressed ? 14 : 24) : 14) * win.s
                        Behavior on radius { NumberAnimation { duration: Motion.fast } }
                        color: win.mat
                            ? (on ? Ui.tileOn : (tArea.containsMouse ? Ui.tonalHover : Ui.tonal))
                            : (on ? Qt.alpha(hue, 0.20) : (tArea.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.07)))
                        border.width: !win.mat && on ? 1 : 0
                        border.color: Qt.alpha(hue, 0.75)
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        scale: !win.mat && tArea.pressed ? 0.97 : 1
                        Behavior on scale { NumberAnimation { duration: Motion.fast } }

                        // Respiration lente tant que le son joue
                        property real pulse: 1
                        SequentialAnimation on pulse {
                            running: tile.on
                            loops: Animation.Infinite
                            NumberAnimation { to: 0.6; duration: 1500; easing.type: Easing.InOutSine }
                            NumberAnimation { to: 1; duration: 1500; easing.type: Easing.InOutSine }
                        }

                        Column {
                            anchors.centerIn: parent
                            spacing: 9 * win.s
                            // Pastille d'icône : cercle tonal (Material) ou carré arrondi à la couleur du son (iOS)
                            Rectangle {
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: (win.mat ? 44 : 38) * win.s
                                height: width
                                radius: win.mat ? width / 2 : 11 * win.s
                                color: win.mat
                                    ? (tile.on ? Qt.alpha(Ui.tileOnText, 0.16) : Ui.secondaryContainer)
                                    : (tile.on ? tile.hue : Qt.alpha(tile.hue, 0.28))
                                GlyphIcon {
                                    anchors.centerIn: parent
                                    width: 22 * win.s
                                    height: 22 * win.s
                                    name: tile.modelData.glyph
                                    color: win.mat ? (tile.on ? Ui.tileOnText : Theme.cream) : (tile.on ? "#ffffff" : tile.hue)
                                    stroke: 1.9
                                    opacity: tile.on ? tile.pulse : 1
                                }
                            }
                            Text {
                                width: tile.width - 14 * win.s
                                horizontalAlignment: Text.AlignHCenter
                                elide: Text.ElideRight
                                text: tile.modelData.label
                                color: win.mat ? (tile.on ? Ui.tileOnText : Theme.cream) : (tile.on ? Theme.bright : Theme.cream)
                                font.family: Theme.fontUi
                                font.pixelSize: 12 * win.s
                                font.weight: tile.on ? Font.Bold : Font.Medium
                            }
                        }
                        MouseArea {
                            id: tArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Ambiance.toggle(tile.modelData.id)
                        }
                    }
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: Ambiance.sounds.length === 0
            width: parent.width - 40 * win.s
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            text: "Aucun son. Glissez des fichiers audio ici, ou utilisez le bouton +."
            color: Theme.subtle
            font.family: Theme.fontUi
            font.pixelSize: 12 * win.s
        }
    }

    // ── Réglages : volume, arrêt automatique
    WinCard {
        id: ctrl
        s: win.s
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.leftMargin: win.pad
        anchors.rightMargin: win.pad
        anchors.bottomMargin: win.pad
        height: ctrlCol.implicitHeight + 2 * (win.mat ? 18 : 14) * win.s

        Column {
            id: ctrlCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.leftMargin: (win.mat ? 20 : 16) * win.s
            anchors.rightMargin: (win.mat ? 20 : 16) * win.s
            spacing: (win.mat ? 14 : 12) * win.s

            // Volume
            Row {
                width: parent.width
                spacing: 12 * win.s
                GlyphIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18 * win.s
                    height: 18 * win.s
                    name: Flags.ambVolume < 0.05 ? "speaker-off" : (Flags.ambVolume < 0.5 ? "speaker-low" : "speaker")
                    color: Theme.subtle
                    stroke: 1.8
                }
                HFader {
                    id: vol
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 18 * win.s - 46 * win.s - 24 * win.s
                    s: win.s
                    subtle: true
                    showBubble: false
                    showReadout: false
                    value: Flags.ambVolume
                    onMoved: (v) => Ambiance.setVolume(v)
                    onCommitted: (v) => Ambiance.setVolume(v)
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 46 * win.s
                    horizontalAlignment: Text.AlignRight
                    text: Math.round(Flags.ambVolume * 100) + " %"
                    color: Theme.cream
                    font.family: Theme.fontUi
                    font.pixelSize: 12 * win.s
                    font.features: { "tnum": 1 }
                }
            }

            // Arrêt automatique
            Row {
                width: parent.width
                spacing: 8 * win.s
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: Ambiance.minutesLeft > 0 ? "Arrêt dans " + Ambiance.minutesLeft + " min" : "Arrêt auto"
                    color: Theme.subtle
                    font.family: Theme.fontUi
                    font.pixelSize: 12 * win.s
                    width: 104 * win.s
                }
                Repeater {
                    model: [{ l: "Non", m: 0 }, { l: "30 min", m: 30 }, { l: "1 h", m: 60 }, { l: "2 h", m: 120 }]
                    delegate: Rectangle {
                        id: chip
                        required property var modelData
                        readonly property bool picked: Ambiance.timerMin === modelData.m
                        anchors.verticalCenter: parent.verticalCenter
                        implicitWidth: lab.implicitWidth + 22 * win.s
                        implicitHeight: 28 * win.s
                        width: implicitWidth
                        height: implicitHeight
                        radius: height / 2
                        color: picked ? (win.mat ? Ui.tileOn : Qt.alpha(Theme.vermLit, 0.28))
                            : (cArea.containsMouse ? (win.mat ? Ui.tonalHover : Qt.rgba(1, 1, 1, 0.12)) : (win.mat ? Ui.tonal : Qt.rgba(1, 1, 1, 0.07)))
                        border.width: picked && !win.mat ? 1 : 0
                        border.color: Qt.alpha(Theme.vermLit, 0.6)
                        Behavior on color { ColorAnimation { duration: Motion.fast } }
                        Text {
                            id: lab
                            anchors.centerIn: parent
                            text: chip.modelData.l
                            color: chip.picked ? (win.mat ? Ui.tileOnText : Theme.bright) : Theme.subtle
                            font.family: Theme.fontUi
                            font.pixelSize: 12 * win.s
                            font.weight: chip.picked ? Font.Bold : Font.Medium
                        }
                        MouseArea {
                            id: cArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Ambiance.setTimer(chip.modelData.m)
                        }
                    }
                }
            }
        }
    }

    // ── Glisser-déposer de fichiers audio sur toute la fenêtre
    DropArea {
        id: drop
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: (d) => {
            if (!d.hasUrls) return;
            Ambiance.importFiles(d.urls.map(function (u) { return decodeURIComponent(String(u).replace(/^file:\/\//, "")); }));
        }
    }
    Rectangle {
        anchors.fill: parent
        visible: drop.containsDrag
        color: Qt.alpha(Theme.vermLit, 0.08)
        border.width: 2
        border.color: Qt.alpha(Theme.vermLit, 0.6)
        radius: (win.mat ? 24 : 14) * win.s
        Text {
            anchors.centerIn: parent
            text: "Déposer pour ajouter des sons"
            color: Theme.bright
            font.family: Theme.fontUi
            font.pixelSize: 15 * win.s
            font.weight: Font.DemiBold
        }
    }
}
