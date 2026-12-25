import QtQuick
import Quickshell
import Quickshell.Io
import "../Singletons"

/**
 * Aperçu en direct de l'île (Réglages › Apparence › Dynamic Island), comme celui de pocket-dots : un morceau de ton
 * fond d'écran avec l'île dessinée dessus. Tout ce que tu règles dessous (style, échelle, marge, opacité, position,
 * format de l'heure) se voit ici tout de suite. C'est un dessin : il n'ouvre rien et ne change rien.
 */
Rectangle {
    id: prev

    /** Style dessiné (« dynamicv2 », « minimal », « stripmin »). */
    property string face: "dynamicv2"
    readonly property string wall: (curFile.text() || "").trim()
    readonly property bool isImage: /\.(png|jpe?g|webp|bmp|avif)$/i.test(wall)
    readonly property string wallSrc: wall.length === 0 ? ""
        : "file://" + (isImage ? wall : Quickshell.env("HOME") + "/.cache/hyprlock/dynamic-wallpaper.png")
    readonly property bool atBottom: Flags.islandEdge === "bottom"

    width: parent ? parent.width : 400
    height: 116
    radius: Ui.shape(Ui.material ? 22 : 14)
    clip: true
    color: Theme.cardBot
    border.width: Ui.material ? 0 : 1
    border.color: Ui.cardRim

    FileView {
        id: curFile
        path: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/dynamique-island-wallpaper"
        watchChanges: true
        onFileChanged: reload()
        printErrors: false
    }
    SystemClock { id: clock; precision: Flags.clockSeconds ? SystemClock.Seconds : SystemClock.Minutes }

    Image {
        anchors.fill: parent
        source: prev.wallSrc
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: 900
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Motion.ms(240) } }
    }
    // Dégradé léger pour que le texte de l'aperçu se lise sur un fond clair.
    Rectangle {
        anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
        height: 34
        gradient: Gradient {
            GradientStop { position: 0; color: "transparent" }
            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.55) }
        }
    }

    IslandMini {
        id: island
        face: prev.face
        // Échelle réelle de l'interface : l'aperçu montre l'île à sa vraie taille (88 × 38 px à l'échelle 1).
        unit: Math.max(0.6, Flags.uiScale)
        fill: Ui.material ? 1 : Flags.pillOpacity
        timeText: Qt.formatTime(clock.date, (Flags.time12h ? "h:mm" : "HH:mm") + (Flags.clockSeconds ? ":ss" : "") + (Flags.time12h ? " AP" : ""))
        x: (prev.width - width) / 2
        // « Marge » (topGap) = 8 px × réglage × échelle, comme dans shell.qml ; la barre est collée au bord, sans marge.
        readonly property real gap: prev.face === "stripmin" ? 0 : 8 * Flags.topGap * unit
        y: prev.atBottom ? prev.height - height - gap : gap
        Behavior on y { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
        Behavior on width { NumberAnimation { duration: Motion.ms(180); easing.type: Easing.OutCubic } }
    }

    Text {
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        anchors.margins: 12
        text: "Aperçu · se met à jour tout de suite"
        color: Qt.rgba(1, 1, 1, 0.88)
        font.family: Theme.fontUi
        font.pixelSize: 11
    }
}
