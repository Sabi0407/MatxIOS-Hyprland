import QtQuick
import QtQuick.Effects
import "../Singletons"

/**
 * Tourne-disque (Spotify) : plaquette (le socle de la platine) avec le plateau, le vinyle noir à sillons dont la pochette est
 * l'étiquette, et le bras de lecture monté sur son support. En lecture le disque tourne et le bras se pose sur les sillons ;
 * en pause le disque s'arrête (sans revenir à zéro) et le bras se range sur son repose-bras.
 * La taille suit la largeur : c'est celle de la plaquette entière (carré). Unité interne : 1 = 1 % de la largeur.
 */
Item {
    id: vd

    property url art: ""
    property bool playing: false
    /** Faux = le disque est immobile (carte cachée). */
    property bool active: true
    property color tint: Theme.vermLit
    readonly property real u: width / 100

    height: width

    // ── Plaquette : socle de la platine
    Rectangle {
        id: plinth
        anchors.fill: parent
        radius: 13 * vd.u
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#232327" }
            GradientStop { position: 1.0; color: "#0f0f12" }
        }
        border.width: 1
        border.color: Qt.alpha("white", 0.10)
        layer.enabled: vd.visible
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: Qt.alpha("black", 0.55); shadowBlur: 0.5; shadowVerticalOffset: 2 }
    }
    // Reflet du bord supérieur
    Rectangle {
        x: 10 * vd.u; y: 1; width: parent.width - 20 * vd.u; height: 1
        color: Qt.alpha("white", 0.16)
    }
    // Vis aux coins gauches
    Repeater {
        model: [[7, 7], [7, 93]]
        Rectangle {
            x: modelData[0] * vd.u - width / 2; y: modelData[1] * vd.u - width / 2
            width: 4 * vd.u; height: width; radius: width / 2
            color: "#2c2c31"
            border.width: 1; border.color: Qt.alpha("black", 0.5)
        }
    }

    // ── Plateau (sous le disque)
    Rectangle {
        x: 6 * vd.u; y: 50 * vd.u - height / 2
        width: 82 * vd.u; height: width; radius: width / 2
        color: "#17171a"
        border.width: 1; border.color: Qt.alpha("white", 0.12)
    }

    // ── Vinyle
    Item {
        id: vinyl
        x: 8 * vd.u; y: 50 * vd.u - height / 2
        width: 78 * vd.u; height: width

        Rectangle {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 2 * vd.u
            width: parent.width; height: width; radius: width / 2
            color: Qt.alpha("black", 0.5)
            layer.enabled: vd.visible
            layer.effect: MultiEffect { blurEnabled: true; blur: 0.5; blurMax: 12 }
        }
        Item {
            id: disc
            anchors.fill: parent
            Canvas {
                anchors.fill: parent
                onWidthChanged: requestPaint()
                onPaint: {
                    var ctx = getContext("2d"), c = width / 2;
                    ctx.reset();
                    ctx.fillStyle = "#0a0a0c";
                    ctx.beginPath(); ctx.arc(c, c, c, 0, 2 * Math.PI); ctx.fill();
                    // Sillons serrés entre le bord lisse (0,96) et la zone morte autour de l'étiquette (0,40)
                    for (var r = c * 0.95; r > c * 0.44; r -= 0.9) {
                        var k = Math.round(r * 10);
                        ctx.strokeStyle = (k % 2) ? "rgba(255,255,255,0.055)" : "rgba(0,0,0,0.40)";
                        ctx.lineWidth = 0.5;
                        ctx.beginPath(); ctx.arc(c, c, r, 0, 2 * Math.PI); ctx.stroke();
                    }
                    // Séparations entre plages : fins anneaux plus lisses (sillon vide)
                    var gaps = [0.83, 0.72, 0.61, 0.52];
                    for (var g = 0; g < gaps.length; g++) {
                        ctx.strokeStyle = "rgba(0,0,0,0.85)";
                        ctx.lineWidth = 1.6;
                        ctx.beginPath(); ctx.arc(c, c, c * gaps[g], 0, 2 * Math.PI); ctx.stroke();
                        ctx.strokeStyle = "rgba(255,255,255,0.10)";
                        ctx.lineWidth = 0.5;
                        ctx.beginPath(); ctx.arc(c, c, c * gaps[g] + 1.2, 0, 2 * Math.PI); ctx.stroke();
                    }
                    // Bord biseauté et zone morte lisse autour de l'étiquette
                    ctx.strokeStyle = "rgba(255,255,255,0.14)";
                    ctx.lineWidth = 1.2;
                    ctx.beginPath(); ctx.arc(c, c, c - 0.8, 0, 2 * Math.PI); ctx.stroke();
                    ctx.fillStyle = "#111114";
                    ctx.beginPath(); ctx.arc(c, c, c * 0.43, 0, 2 * Math.PI); ctx.fill();
                }
            }
            Image {
                id: label
                anchors.centerIn: parent
                width: parent.width * 0.40; height: width
                source: vd.art
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize: Qt.size(160, 160)
                visible: false
            }
            Item {
                id: labelMask
                anchors.fill: label
                layer.enabled: true
                visible: false
                Rectangle { anchors.fill: parent; radius: width / 2; color: "black" }
            }
            MultiEffect {
                anchors.fill: label
                source: label
                maskEnabled: true
                maskSource: labelMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1.0
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.42; height: width; radius: width / 2
                color: "transparent"
                border.width: 1; border.color: Qt.alpha(vd.tint, 0.55)
            }
            Rectangle {
                anchors.centerIn: parent
                width: parent.width * 0.40; height: width; radius: width / 2
                color: "transparent"
                border.width: 1.5 * vd.u; border.color: Qt.alpha("black", 0.55)
            }
            Rectangle {
                anchors.centerIn: parent
                width: 5.5 * vd.u; height: width; radius: width / 2
                color: "#d4d4d9"
                border.width: 1; border.color: Qt.alpha("black", 0.55)
                Rectangle { anchors.centerIn: parent; width: parent.width * 0.4; height: width; radius: width / 2; color: "#0a0a0c" }
            }
            RotationAnimation on rotation {
                running: vd.visible && vd.active
                paused: running && !vd.playing
                from: 0; to: 360
                duration: Motion.ms(4000)
                loops: Animation.Infinite
            }
        }
        // Reflets fixes (ils ne tournent pas, comme sur un vrai disque) : deux éventails de lumière opposés, comme la lumière
        // qui court dans les sillons d'un vinyle, plus un liseré de bord.
        Canvas {
            anchors.fill: parent
            onWidthChanged: requestPaint()
            onPaint: {
                var ctx = getContext("2d"), c = width / 2;
                ctx.reset();
                ctx.save();
                ctx.beginPath(); ctx.arc(c, c, c - 0.5, 0, 2 * Math.PI); ctx.clip();
                var g = ctx.createConicalGradient(c, c, -0.9);
                g.addColorStop(0.00, "rgba(255,255,255,0.00)");
                g.addColorStop(0.03, "rgba(255,255,255,0.20)");
                g.addColorStop(0.08, "rgba(255,255,255,0.03)");
                g.addColorStop(0.16, "rgba(255,255,255,0.00)");
                g.addColorStop(0.50, "rgba(255,255,255,0.00)");
                g.addColorStop(0.53, "rgba(255,255,255,0.15)");
                g.addColorStop(0.58, "rgba(255,255,255,0.02)");
                g.addColorStop(0.66, "rgba(255,255,255,0.00)");
                g.addColorStop(1.00, "rgba(255,255,255,0.00)");
                ctx.fillStyle = g;
                ctx.fillRect(0, 0, width, height);
                ctx.restore();
                // Zone de l'étiquette sans reflet
                ctx.beginPath(); ctx.arc(c, c, c * 0.2, 0, 2 * Math.PI);
                ctx.fillStyle = "rgba(0,0,0,0)"; ctx.fill();
            }
        }
    }

    // ── Repose-bras : petit support où le bras se range en pause
    Rectangle {
        x: 89 * vd.u - width / 2; y: 41 * vd.u
        width: 7 * vd.u; height: 13 * vd.u; radius: 3 * vd.u
        color: "#26262b"
        border.width: 1; border.color: Qt.alpha("white", 0.14)
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 2 * vd.u
            width: 3 * vd.u; height: 8 * vd.u; radius: width / 2
            color: Qt.alpha("black", 0.55)
        }
    }

    // ── Support du bras : embase ronde vissée sur la plaquette, moyeu au centre
    Rectangle {
        id: armBase
        x: 88 * vd.u - width / 2; y: 14 * vd.u - height / 2
        width: 17 * vd.u; height: width; radius: width / 2
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#3a3a40" }
            GradientStop { position: 1.0; color: "#1d1d21" }
        }
        border.width: 1; border.color: Qt.alpha("white", 0.18)
        Rectangle {
            anchors.centerIn: parent
            width: parent.width * 0.55; height: width; radius: width / 2
            color: "#121215"
            border.width: 1; border.color: Qt.alpha(vd.tint, 0.6)
        }
    }

    // ── Bras de lecture : pivot au centre de l'embase
    Item {
        x: 88 * vd.u; y: 14 * vd.u
        width: 0; height: 0
        Item {
            id: arm
            // pause : rangé le long du bord, sur son repose-bras ; lecture : posé sur les sillons
            rotation: vd.playing ? 52 : -2
            Behavior on rotation { NumberAnimation { duration: Motion.ms(650); easing.type: Easing.InOutCubic } }
            // contrepoids derrière le pivot
            Rectangle {
                x: -3 * vd.u; y: -10 * vd.u
                width: 6 * vd.u; height: 9 * vd.u; radius: 2 * vd.u
                color: "#8d8d94"
            }
            // tube du bras
            Rectangle {
                x: -1.4 * vd.u
                width: 2.8 * vd.u; height: 24 * vd.u; radius: width / 2
                color: Qt.alpha("white", 0.82)
            }
            // coque de la tête de lecture, légèrement inclinée vers l'intérieur
            Item {
                x: 0; y: 22 * vd.u
                rotation: -16
                Rectangle {
                    x: -4 * vd.u
                    width: 8 * vd.u; height: 13 * vd.u; radius: 2 * vd.u
                    color: vd.tint
                    border.width: 1; border.color: Qt.alpha("black", 0.45)
                }
            }
        }
    }
}
