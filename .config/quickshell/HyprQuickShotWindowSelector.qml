import QtQuick
import Quickshell.Hyprland
import "dynamique-island/Singletons"

Item {  
    id: root

    property var monitor: Hyprland.focusedMonitor
    property var workspace: monitor?.activeWorkspace
    property var windows: workspace?.toplevels ?? []

    signal checkHover(real mouseX, real mouseY)
    signal regionSelected(real x, real y, real width, real height)  
      
    // Proprietes de personnalisation du shader  
    property real dimOpacity: 0.6  
    property real borderRadius: 10.0  
    property real outlineThickness: 2.0  
    property url fragmentShader: Qt.resolvedUrl("HyprQuickShot-dimming.frag.qsb")  
      
    property point startPos  
    property real selectionX: 0  
    property real selectionY: 0  
    property real selectionWidth: 0  
    property real selectionHeight: 0
    property string hoverTitle: ""

    /** Image figée de l'écran (FreezeScreen.frozenView) : source du flou hors de la fenêtre. */
    property Item sourceView: null
    /** Faux pour le premier survol : le cadre apparaît directement sur la fenêtre au lieu de partir du coin de l'écran. */
    property bool glide: false
    property bool hovering: false

    // Passage d'une fenêtre à l'autre : le cadre glisse (même courbe que les cartes de l'île), sans rebond.
    Behavior on selectionX { enabled: root.glide; NumberAnimation { duration: 230; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] } }
    Behavior on selectionY { enabled: root.glide; NumberAnimation { duration: 230; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] } }
    Behavior on selectionHeight { enabled: root.glide; NumberAnimation { duration: 230; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] } }
    Behavior on selectionWidth { enabled: root.glide; NumberAnimation { duration: 230; easing.type: Easing.BezierSpline; easing.bezierCurve: [0.22, 1, 0.36, 1, 1, 1] } }

    // Fond : écran flouté hors de la fenêtre survolée, qui reçoit un voile d'accent et ses coins arrondis.
    QuickShotScene {
        anchors.fill: parent
        z: 0
        sourceView: root.sourceView
        selX: root.selectionX
        selY: root.selectionY
        selW: root.selectionWidth
        selH: root.selectionHeight
        radius: root.borderRadius
        dimOpacity: root.dimOpacity
        outlineThickness: 1.8
        fillAmt: root.hovering ? 0.12 : 0
        Behavior on fillAmt { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }

    Repeater {
        model: root.windows

        Item {
            required property var modelData

            Connections {
                target: root

                function onCheckHover(mouseX, mouseY) {
                    const monitorX = root.monitor.lastIpcObject.x
                    const monitorY = root.monitor.lastIpcObject.y
                    
                    const windowX = modelData.lastIpcObject.at[0] - monitorX
                    const windowY = modelData.lastIpcObject.at[1] - monitorY
                    
                    const width = modelData.lastIpcObject.size[0]
                    const height = modelData.lastIpcObject.size[1]

                    if (mouseX >= windowX && mouseX <= windowX + width && mouseY >= windowY && mouseY <= windowY + height) {
                        selectionX = windowX
                        selectionY = windowY
                        selectionWidth = width
                        selectionHeight = height
                        root.hovering = true
                        if (!root.glide) glideOn.start()
                        const ipc = modelData.lastIpcObject
                        root.hoverTitle = (ipc && (ipc.title || ipc.class)) || ""
                    }
                }
            }
        }
    }
      

    /** Étiquette classe + taille de la fenêtre survolée, même style que le
     *  tag de la sélection en mode Zone. */
    Rectangle {
        id: windowTag
        z: 4
        visible: root.selectionWidth > 0 && root.selectionHeight > 0
        readonly property bool aboveFits: root.selectionY - height - 8 >= 0
        width: windowTagText.implicitWidth + 16
        height: 24
        radius: 8
        color: Qt.alpha(Theme.cardBot, 0.92)
        border.width: 1
        border.color: Theme.frameBorder
        x: Math.max(4, Math.min(root.width - width - 4, root.selectionX))
        y: aboveFits ? (root.selectionY - height - 8) : (root.selectionY + root.selectionHeight + 8)

        Text {
            id: windowTagText
            anchors.centerIn: parent
            text: (root.hoverTitle.length ? root.hoverTitle + " · " : "")
                + Math.round(root.selectionWidth) + " × " + Math.round(root.selectionHeight)
            color: Theme.cream
            font.family: Theme.font
            font.pixelSize: 11
            font.weight: Font.DemiBold
            font.features: { "tnum": 1 }
            elide: Text.ElideRight
        }
    }

    // Active le glissement après la pose du premier cadre.
    Timer { id: glideOn; interval: 30; onTriggered: root.glide = true }

    MouseArea {  
        id: mouseArea  
        anchors.fill: parent  
        z: 3
        hoverEnabled: true
          
        onPositionChanged: (mouse) => { 
            root.checkHover(mouse.x, mouse.y)
        }  
          
        onReleased: (mouse) => {  
            if (mouse.x >= root.selectionX && mouse.x <= root.selectionX + root.selectionWidth &&
                mouse.y >= root.selectionY && mouse.y <= root.selectionY + root.selectionHeight) {
                root.regionSelected(  
                    Math.round(root.selectionX),  
                    Math.round(root.selectionY),  
                    Math.round(root.selectionWidth),  
                    Math.round(root.selectionHeight)  
                )  
            }
        }  
    }  
}
