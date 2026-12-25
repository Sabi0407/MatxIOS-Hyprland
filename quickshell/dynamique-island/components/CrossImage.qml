import QtQuick

/**
 * Image à fondu enchaîné : deux couches superposées, la nouvelle image
 * apparaît en fondu par-dessus l'ancienne (qui reste pleine pendant le fondu,
 * donc aucun creux de transparence), puis l'ancienne est libérée. Source
 * vide : tout disparaît. Signaux : ready() quand la nouvelle image est
 * décodée, failed() si elle n'a pas pu l'être.
 */
Item {
    id: ci

    property string source: ""
    property int sourceW: 200
    property int sourceH: 200
    property int fillMode: Image.PreserveAspectCrop
    property int duration: 380
    signal ready()
    signal failed()

    /** true : la couche b est devant. */
    property bool useB: false
    function front() { return useB ? b : a; }
    function back() { return useB ? a : b; }

    component Layer: Image {
        anchors.fill: parent
        sourceSize: Qt.size(ci.sourceW, ci.sourceH)
        fillMode: ci.fillMode
        asynchronous: true
        cache: String(source).indexOf("file:") !== 0
        opacity: 0
        visible: opacity > 0.001
    }
    Layer { id: a; onStatusChanged: ci.layerStatus(a) }
    Layer { id: b; onStatusChanged: ci.layerStatus(b) }
    NumberAnimation { id: fadeA; target: a; property: "opacity"; from: 0; to: 1; duration: ci.duration; easing.type: Easing.InOutQuad; onFinished: ci.settle(a) }
    NumberAnimation { id: fadeB; target: b; property: "opacity"; from: 0; to: 1; duration: ci.duration; easing.type: Easing.InOutQuad; onFinished: ci.settle(b) }

    function layerStatus(img) {
        if (img !== back())
            return;
        if (img.status === Image.Ready) {
            img.z = 1;
            front().z = 0;
            (img === a ? fadeA : fadeB).restart();
            ci.ready();
        } else if (img.status === Image.Error && String(img.source) !== "") {
            ci.failed();
        }
    }

    function settle(img) {
        var old = img === a ? b : a;
        ci.useB = (img === b);
        old.opacity = 0;
        old.source = "";
    }

    onSourceChanged: {
        if (source === "") {
            fadeA.stop(); fadeB.stop();
            a.source = ""; b.source = "";
            a.opacity = 0; b.opacity = 0;
            return;
        }
        var bk = back();
        (bk === a ? fadeA : fadeB).stop();
        bk.opacity = 0;
        bk.source = source;
    }
    Component.onCompleted: if (source !== "") a.source = source
}
