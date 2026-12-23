pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

/**
 * Décor des abysses de l'aquarium (components/Aquarium.qml) : dégradé bleu nuit → noir, rayons de lumière très pâles venus
 * d'une surface lointaine, méduses Atolla (cloche rouge sombre, anneau de lumière bleue qui tourne) qui montent, cténophores
 * aux rangées de cils irisés qui dérivent, et deux visiteurs par passage tirés au hasard : baudroie abyssale (leurre
 * lumineux), banc de poissons-lanternes, pieuvre Dumbo, calmar vampire, anguille pélican (queue lumineuse).
 * `on` vrai : fondu d'entrée lent ; `on` faux : tout file vers le haut en une demi-seconde (fuite) puis disparaît.
 * Un seul compteur de temps (t, en secondes) anime tout ; rien ne tourne quand le décor est caché.
 */
Item {
    id: sc

    property real s: 1
    property bool on: false
    /** Fondu d'entrée (0..1) et fuite au réveil (0..1). */
    property real k: 0
    property real flee: 0
    readonly property bool busy: k > 0.01
    /** Temps en secondes, et début du passage en cours. */
    property real t: 0
    property real t0: 0
    NumberAnimation on t { running: sc.busy; loops: Animation.Infinite; from: 0; to: 100000; duration: 100000000 }

    onOnChanged: {
        if (on) { fleeAnim.stop(); sc.flee = 0; sc.reset(); kIn.restart(); }
        else if (sc.busy) { kIn.stop(); fleeAnim.restart(); }
    }
    NumberAnimation { id: kIn; target: sc; property: "k"; to: 1; duration: 2500; easing.type: Easing.InOutQuad }
    SequentialAnimation {
        id: fleeAnim
        NumberAnimation { target: sc; property: "flee"; from: 0; to: 1; duration: 480; easing.type: Easing.InQuad }
        PropertyAction { target: sc; property: "k"; value: 0 }
        PropertyAction { target: sc; property: "flee"; value: 0 }
    }

    // ── Tirage d'un passage : positions des habitants, deux visiteurs différents et leurs heures d'arrivée
    property var seeds: []
    property string v1Kind: ""
    property string v2Kind: ""
    property real v1At: 0
    property real v2At: 0
    property bool v1Left: true
    property bool v2Left: false
    property real v1Y: 0.6
    property real v2Y: 0.4
    function reset() {
        sc.t0 = sc.t;
        var a = [];
        for (var i = 0; i < 16; i++) a.push(Math.random());
        sc.seeds = a;
        var kinds = ["angler", "lantern", "dumbo", "vampire", "gulper"];
        for (var j = kinds.length - 1; j > 0; j--) { var r = Math.floor(Math.random() * (j + 1)); var tmp = kinds[j]; kinds[j] = kinds[r]; kinds[r] = tmp; }
        sc.v1Kind = kinds[0]; sc.v2Kind = kinds[1];
        sc.v1At = sc.t + 5 + Math.random() * 5;
        sc.v2At = sc.t + 21 + Math.random() * 6;
        sc.v1Left = Math.random() < 0.5; sc.v2Left = !sc.v1Left;
        sc.v1Y = 0.5 + Math.random() * 0.25; sc.v2Y = 0.25 + Math.random() * 0.25;
    }
    function seed(i) { return sc.seeds.length > i ? sc.seeds[i] : 0.5; }

    // ══ Fond : bleu nuit en haut, noir des abysses en bas
    Rectangle {
        anchors.fill: parent
        opacity: 0.93 * sc.k * (1 - sc.flee)
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0b2c48" }
            GradientStop { position: 0.38; color: "#041526" }
            GradientStop { position: 1.0; color: "#000206" }
        }
    }

    // ══ Rayons de lumière : larges faisceaux pâles depuis le haut, qui se balancent et respirent
    component Ray: Shape {
        id: ray
        property real wTop: 90
        property real wBottom: 300
        property real len: 700
        property real ph: 0
        width: 1
        height: 1
        preferredRendererType: Shape.CurveRenderer
        rotation: 9 + Math.sin(sc.t * 0.18 + ray.ph) * 3
        opacity: 0.65 + 0.35 * Math.sin(sc.t * 0.27 + ray.ph * 1.7)
        ShapePath {
            strokeColor: "transparent"
            strokeWidth: 0
            fillGradient: LinearGradient {
                x1: 0; y1: 0; x2: 0; y2: ray.len
                GradientStop { position: 0.0; color: Qt.rgba(0.55, 0.78, 1.0, 0.11) }
                GradientStop { position: 0.55; color: Qt.rgba(0.45, 0.70, 1.0, 0.04) }
                GradientStop { position: 1.0; color: Qt.rgba(0.40, 0.65, 1.0, 0.0) }
            }
            PathSvg { path: "M " + (-ray.wTop / 2) + " 0 L " + (ray.wTop / 2) + " 0 L " + (ray.wBottom / 2) + " " + ray.len + " L " + (-ray.wBottom / 2) + " " + ray.len + " Z" }
        }
    }
    Item {
        anchors.fill: parent
        opacity: sc.k * (1 - sc.flee)
        Repeater {
            model: [{ x: 0.16, w: 1.0, ph: 0 }, { x: 0.38, w: 1.4, ph: 2.1 }, { x: 0.61, w: 0.9, ph: 4.0 }, { x: 0.84, w: 1.2, ph: 5.3 }]
            delegate: Ray {
                required property var modelData
                x: modelData.x * sc.width
                y: -20 * sc.s
                wTop: 70 * modelData.w * sc.s
                wBottom: 300 * modelData.w * sc.s
                len: sc.height * 0.78
                ph: modelData.ph
            }
        }
    }

    // ══ Point lumineux : jusqu'à trois cercles vectoriels concentriques (halo, milieu, cœur) ; g = intensité (0..1).
    // Des Rectangle agrandis par Scale devenaient carrés.
    component Glow: Shape {
        id: gl
        property real g: 1
        property real r1: 2
        property real r2: 1
        property real r3: 0
        property color c1: "#3aa6ff"
        property color c2: "#bfe6ff"
        property color c3: "#ffffff"
        property real a1: 0.35
        property real a2: 1
        property real a3: 1
        width: 1
        height: 1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"; strokeWidth: 0
            fillColor: Qt.rgba(gl.c1.r, gl.c1.g, gl.c1.b, gl.a1 * gl.g)
            PathAngleArc { centerX: 0; centerY: 0; radiusX: gl.r1; radiusY: gl.r1; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: "transparent"; strokeWidth: 0
            fillColor: Qt.rgba(gl.c2.r, gl.c2.g, gl.c2.b, gl.a2 * gl.g)
            PathAngleArc { centerX: 0; centerY: 0; radiusX: gl.r2; radiusY: gl.r2; startAngle: 0; sweepAngle: 360 }
        }
        ShapePath {
            strokeColor: "transparent"; strokeWidth: 0
            fillColor: gl.r3 > 0 ? Qt.rgba(gl.c3.r, gl.c3.g, gl.c3.b, gl.a3) : "transparent"
            PathAngleArc { centerX: 0; centerY: 0; radiusX: Math.max(0.01, gl.r3); radiusY: Math.max(0.01, gl.r3); startAngle: 0; sweepAngle: 360 }
        }
    }

    // ══ Méduse Atolla : cloche rouge sombre à sillon, anneau de points bleus qui s'allument en tournant, fins tentacules
    component Atolla: Item {
        id: at
        property real sz: 2
        property real ph: 0
        readonly property real pulse: Math.max(0, Math.sin((sc.t + at.ph) * 1.5))
        width: 40 * at.sz * sc.s
        height: 46 * at.sz * sc.s
        readonly property string tent: {
            var p = "";
            for (var i = 0; i < 8; i++) {
                var x = 5 + i * 4.3, w = Math.sin(sc.t * 1.2 + at.ph + i) * 2.6;
                p += "M " + x + " 15 Q " + (x + w) + " 25 " + (x - w * 0.6) + " " + (33 + (i % 3) * 4) + " ";
            }
            return p;
        }
        Item {
            width: 40
            height: 46
            transform: Scale { xScale: at.sz * sc.s; yScale: at.sz * sc.s }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.rgba(0.62, 0.12, 0.2, 0.7)
                    strokeWidth: 0.45
                    capStyle: ShapePath.RoundCap
                    PathSvg { path: at.tent }
                }
            }
            Item {
                width: 40
                height: 46
                transform: Scale { origin.x: 20; origin.y: 0; xScale: 1 - 0.07 * at.pulse; yScale: 1 + 0.05 * at.pulse }
                Shape {
                    anchors.fill: parent
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: "#b42438"
                        strokeWidth: 0.5
                        fillGradient: LinearGradient {
                            x1: 0; y1: 0; x2: 0; y2: 16
                            GradientStop { position: 0.0; color: "#a31d31" }
                            GradientStop { position: 1.0; color: "#4f0915" }
                        }
                        PathSvg { path: "M 2 14 C 2 5 10 0 20 0 C 30 0 38 5 38 14 Q 20 19 2 14 Z" }
                    }
                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: Qt.rgba(0.2, 0.02, 0.05, 0.8)
                        strokeWidth: 0.7
                        PathSvg { path: "M 4.5 9 Q 20 13.2 35.5 9" }
                    }
                }
                Repeater {
                    model: 12
                    delegate: Item {
                        id: dot
                        required property int index
                        readonly property real u: (dot.index + 0.5) / 12
                        readonly property real glow: 0.12 + 0.88 * Math.pow(Math.max(0, Math.sin(sc.t * 3 + at.ph - dot.index * 0.55)), 3)
                        x: (1 - u) * (1 - u) * 38 + 2 * (1 - u) * u * 20 + u * u * 2
                        y: (1 - u) * (1 - u) * 14 + 2 * (1 - u) * u * 19 + u * u * 14
                        Glow { g: dot.glow; r1: 1.8; r2: 0.75 }
                    }
                }
            }
        }
    }

    // ══ Cténophore : corps transparent, quatre rangées de cils qui s'irisent en vagues, deux longs filaments
    component Comb: Item {
        id: cb
        property real sz: 2
        property real ph: 0
        width: 16 * cb.sz * sc.s
        height: 40 * cb.sz * sc.s
        Item {
            width: 16
            height: 40
            transform: Scale { xScale: cb.sz * sc.s; yScale: cb.sz * sc.s }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Qt.rgba(0.85, 0.92, 1, 0.22)
                    strokeWidth: 0.35
                    capStyle: ShapePath.RoundCap
                    PathSvg {
                        path: "M 6 19 Q " + (4 + Math.sin(sc.t + cb.ph) * 3) + " 29 " + (6 - Math.sin(sc.t + cb.ph) * 2) + " 39 M 10 19 Q "
                            + (12 + Math.sin(sc.t * 1.1 + cb.ph) * 3) + " 29 " + (10 - Math.sin(sc.t * 1.1 + cb.ph) * 2) + " 38"
                    }
                }
                ShapePath {
                    fillColor: Qt.rgba(0.72, 0.86, 1, 0.07)
                    strokeColor: Qt.rgba(0.8, 0.92, 1, 0.3)
                    strokeWidth: 0.4
                    PathAngleArc { centerX: 8; centerY: 10; radiusX: 6; radiusY: 9.5; startAngle: 0; sweepAngle: 360 }
                }
            }
            Repeater {
                model: 28
                delegate: Rectangle {
                    id: cil
                    required property int index
                    readonly property int row: Math.floor(cil.index / 7)
                    readonly property int j: cil.index % 7
                    readonly property real yy: 2.2 + cil.j * 2.6
                    readonly property real off: [-0.75, -0.25, 0.25, 0.75][cil.row] * 6
                    x: 8 + cil.off * Math.sqrt(Math.max(0, 1 - Math.pow((cil.yy - 10) / 9.5, 2))) - width / 2
                    y: cil.yy - height / 2
                    width: 0.9
                    height: 1.7
                    radius: 0.45
                    color: Qt.hsla(((sc.t * 0.35 + cil.j * 0.11 + cil.row * 0.07 + cb.ph) % 1 + 1) % 1, 0.95, 0.62, 1)
                    opacity: 0.45 + 0.55 * Math.max(0, Math.sin(sc.t * 4 - cil.j * 0.9 + cb.ph))
                }
            }
        }
    }

    // ══ Baudroie abyssale (tournée vers la droite) : corps sombre éclairé par son leurre, gueule ouverte aux dents fines
    component Angler: Item {
        id: an
        property real sz: 2
        width: 60 * an.sz * sc.s
        height: 42 * an.sz * sc.s
        readonly property real glow: 0.6 + 0.4 * Math.sin(sc.t * 2.2)
        readonly property real sw: Math.sin(sc.t * 1.4)
        Item {
            width: 60
            height: 42
            transform: Scale { xScale: an.sz * sc.s; yScale: an.sz * sc.s }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "#17110d"
                    strokeColor: Qt.rgba(0.35, 0.85, 0.95, 0.22)
                    strokeWidth: 0.6
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: "M 4 22 L 12 18 C 18 11 30 8 42 11 C 50 13 56 18 57 23 L 46 25 L 56 29 C 54 35 46 39 36 39 C 26 40 18 36 12 28 L 4 32 Q 6 27 4 22 Z" }
                }
                ShapePath {
                    fillColor: "#241a14"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathSvg { path: "M 30 31 Q " + (32 + an.sw) + " 38 37 34 Q 34 32 30 31 Z" }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#e8e2d6"
                    strokeWidth: 0.5
                    joinStyle: ShapePath.MiterJoin
                    PathSvg { path: "M 47 24.6 L 48.2 22.2 L 49.6 24.3 L 51 21.8 L 52.4 24 L 53.8 21.6 L 55 23.4 M 47 25.6 L 48.4 28 L 49.8 26 L 51.2 28.6 L 52.6 26.6 L 54 29 L 55.2 27.6" }
                }
                ShapePath {
                    fillColor: Qt.rgba(0.75, 0.88, 1, 0.55)
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathAngleArc { centerX: 44; centerY: 17; radiusX: 1.3; radiusY: 1.3; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#3a2e26"
                    strokeWidth: 0.8
                    capStyle: ShapePath.RoundCap
                    PathSvg { path: "M 40 11 Q " + (43 + an.sw) + " 0 " + (53 + an.sw * 1.2) + " " + (2.6 + Math.cos(sc.t * 1.4) * 0.8) }
                }
            }
            // Leurre : halo vert-bleu qui respire et cœur blanc
            Item {
                x: 53 + an.sw * 1.2
                y: 2.6 + Math.cos(sc.t * 1.4) * 0.8
                Glow { g: an.glow; r1: 6; r2: 2.6; r3: 1.2; c1: "#5affd8"; c2: "#8bffe6"; c3: "#effffb"; a1: 0.22; a2: 0.45 }
            }
        }
    }

    // ══ Poisson-lanterne (vers la droite) : petit corps sombre, gros œil argenté, points bleus sous le ventre
    component Lantern: Item {
        id: lf
        property real ph: 0
        width: 14
        height: 6
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: "#0d1622"
                strokeColor: Qt.rgba(0.5, 0.7, 1, 0.3)
                strokeWidth: 0.35
                PathSvg { path: "M 0 3 C 3 0 9 0 12 2.6 L 14 " + (1 + Math.sin(sc.t * 9 + lf.ph) * 0.6) + " L 13.6 3 L 14 " + (5 + Math.sin(sc.t * 9 + lf.ph) * 0.6) + " L 12 3.4 C 9 6 3 6 0 3 Z" }
            }
            ShapePath {
                fillColor: Qt.rgba(0.82, 0.88, 0.95, 0.75)
                strokeColor: "transparent"
                strokeWidth: 0
                PathAngleArc { centerX: 2.7; centerY: 2.5; radiusX: 0.8; radiusY: 0.8; startAngle: 0; sweepAngle: 360 }
            }
        }
        Repeater {
            model: 4
            delegate: Rectangle {
                id: dotL
                required property int index
                x: 3.2 + dotL.index * 2 - 0.45
                y: 4 - 0.45
                width: 0.9
                height: 0.9
                radius: 0.45
                color: "#62c4ff"
                opacity: 0.5 + 0.5 * Math.sin(sc.t * 5 + lf.ph + dotL.index)
            }
        }
    }
    component LanternSchool: Item {
        id: ls
        property real sz: 2
        width: 90 * ls.sz * sc.s
        height: 40 * ls.sz * sc.s
        Item {
            width: 90
            height: 40
            transform: Scale { xScale: ls.sz * sc.s; yScale: ls.sz * sc.s }
            Repeater {
                model: 14
                delegate: Lantern {
                    id: fishy
                    required property int index
                    ph: fishy.index * 1.37
                    x: (fishy.index % 5) * 16 + ((fishy.index * 7) % 5) * 1.4 + Math.sin(sc.t * 1.3 + fishy.index) * 1.5
                    y: Math.floor(fishy.index / 5) * 11 + ((fishy.index * 3) % 4) * 1.6 + Math.sin(sc.t * 1.7 + fishy.index * 0.8) * 1.8
                }
            }
        }
    }

    // ══ Pieuvre Dumbo : manteau pêche, nageoires en oreilles qui battent, jupe palmée qui s'ouvre
    component Dumbo: Item {
        id: db
        property real sz: 2
        width: 30 * db.sz * sc.s
        height: 30 * db.sz * sc.s
        readonly property real flap: Math.sin(sc.t * 3)
        Item {
            width: 30
            height: 30
            transform: Scale { xScale: db.sz * sc.s; yScale: db.sz * sc.s }
            Item {
                x: 7.5; y: 6.5
                rotation: 25 * db.flap
                Shape {
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { fillColor: "#ee9d86"; strokeColor: "#c86e58"; strokeWidth: 0.35
                        PathAngleArc { centerX: -3.4; centerY: 0; radiusX: 3.8; radiusY: 2.3; startAngle: 0; sweepAngle: 360 } }
                }
            }
            Item {
                x: 22.5; y: 6.5
                rotation: -25 * db.flap
                Shape {
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath { fillColor: "#ee9d86"; strokeColor: "#c86e58"; strokeWidth: 0.35
                        PathAngleArc { centerX: 3.4; centerY: 0; radiusX: 3.8; radiusY: 2.3; startAngle: 0; sweepAngle: 360 } }
                }
            }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                transform: Scale { origin.x: 15; origin.y: 16; xScale: 1 + 0.1 * Math.max(0, -db.flap) }
                ShapePath {
                    fillColor: "#dc876d"
                    strokeColor: "#c86e58"
                    strokeWidth: 0.4
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: "M 6.5 16 Q 4 24 7.5 27.5 Q 10.5 24.5 11.5 28 Q 15 25 18.5 28 Q 19.5 24.5 22.5 27.5 Q 26 24 23.5 16 Z" }
                }
            }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: "#c86e58"
                    strokeWidth: 0.4
                    fillGradient: LinearGradient {
                        x1: 0; y1: 0; x2: 0; y2: 20
                        GradientStop { position: 0.0; color: "#f8bca3" }
                        GradientStop { position: 1.0; color: "#e3907a" }
                    }
                    PathSvg { path: "M 6 14 C 6 5 11 0 15 0 C 19 0 24 5 24 14 C 24 18 20 20 15 20 C 10 20 6 18 6 14 Z" }
                }
                ShapePath {
                    fillColor: "#2a1410"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathAngleArc { centerX: 11.6; centerY: 10.5; radiusX: 1.2; radiusY: 1.3; startAngle: 0; sweepAngle: 360 }
                    PathAngleArc { centerX: 18.4; centerY: 10.5; radiusX: 1.2; radiusY: 1.3; startAngle: 0; sweepAngle: 360 }
                }
            }
        }
    }

    // ══ Calmar vampire : manteau rouge sombre pointé vers le haut, cape qui s'ouvre et se ferme, yeux bleus lumineux
    component Vampire: Item {
        id: vp
        property real sz: 2
        width: 30 * vp.sz * sc.s
        height: 36 * vp.sz * sc.s
        readonly property real breath: Math.sin(sc.t * 1.6)
        readonly property real tipGlow: Math.pow(Math.max(0, Math.sin(sc.t * 0.9)), 4)
        Item {
            width: 30
            height: 36
            transform: Scale { xScale: vp.sz * sc.s; yScale: vp.sz * sc.s }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                transform: Scale { origin.x: 15; origin.y: 17; xScale: 1 + 0.13 * vp.breath }
                ShapePath {
                    fillColor: "#5c1020"
                    strokeColor: "#2a0509"
                    strokeWidth: 0.5
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: "M 7 17 Q 2 26 4 33 Q 10 29 15 34 Q 20 29 26 33 Q 28 26 23 17 Z" }
                }
            }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "#5a1222"
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathAngleArc { centerX: 9.6; centerY: 5; radiusX: 3; radiusY: 1.6; startAngle: 0; sweepAngle: 360 }
                    PathAngleArc { centerX: 20.4; centerY: 5; radiusX: 3; radiusY: 1.6; startAngle: 0; sweepAngle: 360 }
                }
                ShapePath {
                    fillColor: "#4a0d18"
                    strokeColor: "#2a0509"
                    strokeWidth: 0.4
                    PathSvg { path: "M 15 0 C 20 4 22 12 21 18 L 9 18 C 8 12 10 4 15 0 Z" }
                }
            }
            Repeater {
                model: [{ x: 12, y: 15 }, { x: 18, y: 15 }, { x: 15, y: 1.6, tip: true }]
                delegate: Item {
                    id: eyeV
                    required property var modelData
                    readonly property real g: eyeV.modelData.tip ? vp.tipGlow : 0.8 + 0.2 * Math.sin(sc.t * 2)
                    x: eyeV.modelData.x
                    y: eyeV.modelData.y
                    Glow { g: eyeV.g; r1: 2.4; r2: 1.1; c1: "#4aa8ff"; c2: "#a8dcff"; a1: 0.3 }
                }
            }
        }
    }

    // ══ Anguille pélican (vers la droite) : gueule immense, corps en fouet qui ondule, bout de queue lumineux rose
    component Gulper: Item {
        id: gu
        property real sz: 2
        width: 82 * gu.sz * sc.s
        height: 22 * gu.sz * sc.s
        function yAt(x) { return 11 + Math.sin(x * 0.16 + sc.t * 3) * 3.4 * (1 - x / 62); }
        readonly property string body: {
            var p = "M 58 11";
            for (var x = 54; x >= 2; x -= 4) p += " L " + x + " " + gu.yAt(x).toFixed(2);
            return p;
        }
        readonly property real tailGlow: 0.55 + 0.45 * Math.sin(sc.t * 3.4)
        Item {
            width: 82
            height: 22
            transform: Scale { xScale: gu.sz * sc.s; yScale: gu.sz * sc.s }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: "#101018"
                    strokeWidth: 1.7
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: gu.body }
                }
                ShapePath {
                    fillColor: "#0b0b10"
                    strokeColor: Qt.rgba(0.45, 0.55, 0.8, 0.3)
                    strokeWidth: 0.5
                    joinStyle: ShapePath.RoundJoin
                    PathSvg { path: "M 58 11 L 79 " + (2.2 - Math.max(0, Math.sin(sc.t * 0.8)) * 1.5) + " Q 81.5 11 79 " + (19.8 + Math.max(0, Math.sin(sc.t * 0.8)) * 1.5) + " Z" }
                }
                ShapePath {
                    fillColor: Qt.rgba(0.6, 0.8, 1, 0.6)
                    strokeColor: "transparent"
                    strokeWidth: 0
                    PathAngleArc { centerX: 60.5; centerY: 9.6; radiusX: 0.55; radiusY: 0.55; startAngle: 0; sweepAngle: 360 }
                }
            }
            Item {
                x: 2
                y: gu.yAt(2)
                Glow { g: gu.tailGlow; r1: 2.8; r2: 1; c1: "#ff5fb0"; c2: "#ffd0ea" }
            }
        }
    }

    Component { id: anglerC; Angler {} }
    Component { id: lanternC; LanternSchool {} }
    Component { id: dumboC; Dumbo {} }
    Component { id: vampireC; Vampire {} }
    Component { id: gulperC; Gulper {} }

    // ══ Visiteur : traverse l'écran une fois (de gauche à droite ou l'inverse), sur une durée qui dépend de l'espèce
    component Visitor: Item {
        id: v
        property string kind: ""
        property real at: 0
        property bool fromLeft: true
        property real yFrac: 0.6
        readonly property real dur: ({ angler: 30, lantern: 19, dumbo: 28, vampire: 30, gulper: 23 })[v.kind] || 26
        readonly property real sz: ({ angler: 2.3, lantern: 1.9, dumbo: 2.3, vampire: 2.9, gulper: 3.2 })[v.kind] || 2
        readonly property real boxW: (({ angler: 60, lantern: 90, dumbo: 30, vampire: 30, gulper: 82 })[v.kind] || 40) * v.sz * sc.s
        readonly property real p: (sc.t - v.at) / v.dur
        readonly property bool live: v.kind !== "" && v.p >= 0 && v.p <= 1
        visible: v.live
        x: v.fromLeft ? -v.boxW + v.p * (sc.width + v.boxW) : sc.width - v.p * (sc.width + v.boxW)
        y: v.yFrac * sc.height + Math.sin(sc.t * 0.7 + v.at) * 14 * sc.s - ((v.kind === "dumbo" || v.kind === "vampire") ? v.p * 110 * sc.s : 0)
        Loader {
            active: v.live
            sourceComponent: v.kind === "angler" ? anglerC : (v.kind === "lantern" ? lanternC : (v.kind === "dumbo" ? dumboC : (v.kind === "vampire" ? vampireC : gulperC)))
            onLoaded: item.sz = Qt.binding(function () { return v.sz; })
            transform: Scale { origin.x: v.boxW / 2; xScale: v.fromLeft ? 1 : -1 }
        }
    }

    // ══ Habitants et visiteurs ; à la fuite, tout file vers le haut et s'efface
    Item {
        anchors.fill: parent
        opacity: sc.k * (1 - sc.flee)
        transform: Translate { y: -Math.pow(sc.flee, 1.4) * 320 * sc.s }

        // Cténophores, plus loin (plus petits, plus pâles), qui dérivent lentement de côté
        Repeater {
            model: 3
            delegate: Comb {
                id: comb
                required property int index
                readonly property real sp: (8 + sc.seed(comb.index) * 7) * sc.s * (comb.index % 2 ? -1 : 1)
                sz: 2.3 + sc.seed(comb.index + 3) * 1.1
                ph: comb.index * 2.3
                opacity: 0.8
                x: ((sc.seed(comb.index + 6) * sc.width + (sc.t - sc.t0) * comb.sp) % (sc.width + 80 * sc.s) + sc.width + 80 * sc.s) % (sc.width + 80 * sc.s) - 40 * sc.s
                y: (0.18 + sc.seed(comb.index + 9) * 0.55) * sc.height + Math.sin(sc.t * 0.4 + comb.index) * 26 * sc.s
            }
        }

        // Méduses Atolla : montent lentement, déjà en place au début du passage, reviennent par le bas ailleurs
        Repeater {
            model: 4
            delegate: Atolla {
                id: atl
                required property int index
                readonly property real period: 52 + atl.index * 7
                readonly property real rise: sc.seed(atl.index + 10) * 0.9 + (sc.t - sc.t0) / atl.period
                readonly property int cycle: Math.floor(atl.rise / 1.2)
                readonly property real rr: atl.rise - atl.cycle * 1.2
                sz: 1.3 + ((sc.seed(atl.index) + atl.cycle * 0.31) % 1) * 1.3
                ph: atl.index * 1.9
                opacity: 0.6 + 0.4 * (atl.sz - 1.3) / 1.3
                x: ((sc.seed(atl.index + 4) + atl.cycle * 0.37) % 1) * (sc.width - width) + Math.sin(sc.t * 0.5 + atl.index) * 18 * sc.s
                y: sc.height + 30 * sc.s - atl.rr * (sc.height + 150 * sc.s) / 1.05
            }
        }

        Visitor { kind: sc.v1Kind; at: sc.v1At; fromLeft: sc.v1Left; yFrac: sc.v1Y }
        Visitor { kind: sc.v2Kind; at: sc.v2At; fromLeft: sc.v2Left; yFrac: sc.v2Y }
    }
}
