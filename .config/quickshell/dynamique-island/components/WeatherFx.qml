import QtQuick
import "../Singletons"

/**
 * Effets météo à l'écran, pilotés par SkyFx : pluie (shaders/rain.frag),
 * neige (snow.frag), brouillard (fog.frag) et éclairs (flash blanc double,
 * comme un vrai éclair). Chaque couche apparaît et disparaît en fondu ;
 * `busy` reste vrai tant qu'un fondu de sortie est en cours, pour que la
 * fenêtre plein écran ne se ferme pas trop tôt.
 */
Item {
    id: root

    readonly property bool busy: rainItem.opacity > 0.01 || snowItem.opacity > 0.01 || fogItem.opacity > 0.01 || seasonItem.opacity > 0.01 || flash.opacity > 0.01

    // --- BROUILLARD (sous la pluie) ---
    Item {
        id: fogItem
        anchors.fill: parent
        opacity: SkyFx.fog ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(2500); easing.type: Easing.InOutQuad } }

        property real clock: 0
        NumberAnimation on clock {
            running: fogItem.opacity > 0.01
            from: 0; to: 3600; duration: 3600000; loops: Animation.Infinite
        }
        ShaderEffect {
            anchors.fill: parent
            visible: fogItem.opacity > 0.01
            property real time: fogItem.clock
            property real alpha: Flags.weatherFogOpacity
            property size res: Qt.size(width, height)
            fragmentShader: Qt.resolvedUrl("../shaders/fog.frag.qsb")
        }
    }

    // --- PLUIE ---
    Item {
        id: rainItem
        anchors.fill: parent
        opacity: SkyFx.rainLevel > 0 || SkyFx.thunder ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(1800); easing.type: Easing.InOutQuad } }

        // Dernier niveau non nul (l'orage seul fait tomber une pluie forte).
        readonly property int want: SkyFx.rainLevel > 0 ? SkyFx.rainLevel : (SkyFx.thunder ? 3 : 0)
        property int held: 1
        onWantChanged: if (rainItem.want > 0) rainItem.held = rainItem.want

        property real clock: 0
        NumberAnimation on clock {
            running: rainItem.opacity > 0.01
            from: 0; to: 3600; duration: 3600000; loops: Animation.Infinite
        }
        ShaderEffect {
            anchors.fill: parent
            visible: rainItem.opacity > 0.01
            property real time: rainItem.clock
            property real density: [0, 0.35, 0.7, 1.1, 1.6][Math.max(0, Math.min(4, rainItem.held))] * Flags.rainFxDensity
            property real alpha: Flags.rainFxOpacity
            property real tilt: Math.tan(Flags.rainFxWind * Math.PI / 180)
            property real speed: 0.85 + rainItem.held * 0.15
            property size res: Qt.size(width, height)
            fragmentShader: Qt.resolvedUrl("../shaders/rain.frag.qsb")
        }
    }

    // --- NEIGE ---
    Item {
        id: snowItem
        anchors.fill: parent
        opacity: (SkyFx.snow || Season.fx === "noel") ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(2500); easing.type: Easing.InOutQuad } }

        property real clock: 0
        NumberAnimation on clock {
            running: snowItem.opacity > 0.01
            from: 0; to: 3600; duration: 3600000; loops: Animation.Infinite
        }
        ShaderEffect {
            anchors.fill: parent
            visible: snowItem.opacity > 0.01
            property real time: snowItem.clock
            property real density: Math.min(1, 0.42 * Flags.weatherSnowDensity)
            property real alpha: Flags.weatherSnowOpacity
            property real wind: Flags.weatherSnowWind
            property size res: Qt.size(width, height)
            fragmentShader: Qt.resolvedUrl("../shaders/snow.frag.qsb")
        }
    }

    // --- SAISON : feuilles, pétales, confettis, braises (la neige de Noël passe par la couche ci-dessus) ---
    Item {
        id: seasonItem
        anchors.fill: parent
        readonly property bool on: Season.active && Season.fx !== "noel"
        opacity: on ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(2500); easing.type: Easing.InOutQuad } }
        // Dernière saison jouée : la pièce reste dessinée pendant le fondu de sortie.
        property string held: "automne"
        onOnChanged: if (on) held = Season.fx

        property real clock: 0
        NumberAnimation on clock {
            running: seasonItem.opacity > 0.01
            from: 0; to: 3600; duration: 3600000; loops: Animation.Infinite
        }
        ShaderEffect {
            anchors.fill: parent
            visible: seasonItem.opacity > 0.01
            property real time: seasonItem.clock
            property real density: seasonItem.held === "nouvelan" ? 0.30 : 0.22
            property real alpha: 0.9
            property real kind: Season.shaderKind(seasonItem.held) === undefined ? 0 : Season.shaderKind(seasonItem.held)
            property size res: Qt.size(width, height)
            fragmentShader: Qt.resolvedUrl("../shaders/season.frag.qsb")
        }
    }

    // --- ÉCLAIR : deux éclats rapprochés puis décroissance ---
    Rectangle {
        id: flash
        anchors.fill: parent
        color: Qt.rgba(0.93, 0.95, 1, 1)
        opacity: 0
    }
    SequentialAnimation {
        id: flashAnim
        NumberAnimation { target: flash; property: "opacity"; to: 0.55 * Flags.weatherThunderStrength; duration: Motion.ms(40) }
        NumberAnimation { target: flash; property: "opacity"; to: 0.08 * Flags.weatherThunderStrength; duration: Motion.ms(90) }
        NumberAnimation { target: flash; property: "opacity"; to: 0.4 * Flags.weatherThunderStrength; duration: Motion.ms(50) }
        NumberAnimation { target: flash; property: "opacity"; to: 0; duration: Motion.ms(700); easing.type: Easing.OutQuart }
    }
    Connections {
        target: SkyFx
        function onFlashTickChanged() { if (Flags.weatherThunderFx) flashAnim.restart(); }
    }
}
