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

    Behavior on selectionX { SpringAnimation { spring: 4; damping: 0.4 } }  
    Behavior on selectionY { SpringAnimation { spring: 4; damping: 0.4 } }  
    Behavior on selectionHeight { SpringAnimation { spring: 4; damping: 0.4 } }  
    Behavior on selectionWidth { SpringAnimation { spring: 4; damping: 0.4 } }  
      
    // Overlay du shader  
    ShaderEffect {  
        anchors.fill: parent  
        z: 0  
          
        property vector4d selectionRect: Qt.vector4d(  
            root.selectionX,  
            root.selectionY,  
            root.selectionWidth,  
            root.selectionHeight  
        )  
        property real dimOpacity: root.dimOpacity  
        property vector2d screenSize: Qt.vector2d(root.width, root.height)  
        property real borderRadius: root.borderRadius  
        property real outlineThickness: root.outlineThickness  
          
        fragmentShader: root.fragmentShader  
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
