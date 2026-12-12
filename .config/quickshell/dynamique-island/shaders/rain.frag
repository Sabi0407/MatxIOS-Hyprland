#version 440

// Pluie qui tombe : trois couches de traînées (loin, milieu, près), chacune une
// colonne de traits qui descendent à vitesse propre, inclinés par le vent.
// Tout est calculé ici, sans texture. Compilé en rain.frag.qsb (voir README en
// tête de RainStreaks.qml).

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;      // secondes
    float density;   // 0 : rien, 1 : averse
    float alpha;     // opacité globale
    float tilt;      // décalage horizontal par pixel de hauteur (vent)
    float speed;     // multiplicateur de vitesse
    vec2 res;        // taille en pixels
};

float hash(vec2 p) {
    p = fract(p * vec2(123.34, 456.21));
    p += dot(p, p + 45.32);
    return fract(p.x * p.y);
}

// spacing : largeur d'une colonne, thick : épaisseur du trait, len : longueur,
// cycle : hauteur avant que le motif se répète, fall : vitesse (px/s).
float layer(vec2 px, float k, float spacing, float thick, float len, float cycle, float fall, float dens, float seed) {
    spacing *= k; thick *= k; len *= k; cycle *= k; fall *= k;
    float x = px.x + px.y * tilt;
    float col = floor(x / spacing);
    float f = fract(x / spacing);
    float h = hash(vec2(col, seed));
    float v = (px.y - time * fall * speed) / cycle + h * 7.0;
    float cyc = floor(v);
    float t = fract(v) * cycle;                  // px depuis le haut du cycle
    float here = step(hash(vec2(col + seed, cyc)), dens);
    float c = 0.25 + 0.5 * hash(vec2(col, seed + 3.1));
    float d = abs(f - c) * spacing;
    float line = 1.0 - smoothstep(thick * 0.35, thick, d);
    float tail = clamp(t / len, 0.0, 1.0);
    float body = (t < len) ? tail * tail : 0.0;  // tête en bas, queue qui s'efface
    return line * body * here;
}

void main() {
    vec2 px = qt_TexCoord0 * res;
    float k = res.y / 1080.0;
    float a = 0.0;
    a += layer(px, k, 8.0, 1.0, 42.0, 280.0, 760.0, density * 0.55, 1.0) * 0.30;
    a += layer(px, k, 13.0, 1.3, 76.0, 460.0, 1150.0, density * 0.42, 2.0) * 0.45;
    a += layer(px, k, 25.0, 1.9, 140.0, 760.0, 1750.0, density * 0.30, 3.0) * 0.60;
    a = clamp(a * alpha, 0.0, 0.85);
    vec3 col = vec3(0.80, 0.88, 1.0);
    fragColor = vec4(col * a, a) * qt_Opacity;
}
