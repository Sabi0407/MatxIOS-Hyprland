#version 440
// Neige réaliste : six couches de profondeur. Au loin, de petits flocons
// nets et lents ; devant, de gros flocons flous (profondeur de champ) qui
// tombent plus vite. Chaque flocon se balance de gauche à droite à son
// rythme, et le vent pousse l'ensemble.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float density;   // 0..1 : part des cases qui portent un flocon
    float alpha;
    float wind;      // pixels par seconde vers la droite (1080p)
    vec2 res;
};

float hash(vec2 p) {
    p = fract(p * vec2(127.1, 311.7));
    p += dot(p, p + 74.17);
    return fract(p.x * p.y);
}

void main() {
    vec2 px = qt_TexCoord0 * res;
    float k = res.y / 1080.0;
    float acc = 0.0;

    for (int i = 0; i < 6; i++) {
        float depth = float(i) / 5.0;                 // 0 loin, 1 près
        float cell = mix(26.0, 120.0, depth) * k;
        float size = mix(1.1, 6.5, pow(depth, 1.4)) * k;
        float fall = mix(22.0, 105.0, depth) * k;
        float blur = mix(0.5, 2.4, depth * depth);

        vec2 uv = px;
        uv.y -= time * fall;
        uv.x -= time * wind * k * mix(0.4, 1.2, depth);
        // grand balancement commun de la couche
        uv.x += sin(time * 0.35 + px.y / (cell * 3.0) + float(i) * 1.7) * cell * 0.18;

        vec2 g = uv / cell;
        vec2 id = floor(g) + float(i) * 17.0;
        vec2 f = fract(g);
        float h = hash(id);
        if (h > density) continue;

        // position et balancement propres au flocon
        vec2 c = 0.3 + 0.4 * vec2(hash(id + 1.3), hash(id + 2.7));
        c.x += sin(time * (0.8 + h * 1.6) + h * 6.283) * 0.12;
        float r = size * (0.55 + 0.9 * hash(id + 4.1));
        float d = length((f - c) * cell);
        float flake = 1.0 - smoothstep(r * (1.0 - 0.45 * blur / 2.4), r * (1.0 + 0.6 * blur), d);
        // les flocons proches et flous sont plus transparents
        float bright = mix(0.55, 1.0, depth) * mix(1.0, 0.6, depth * depth) * (0.7 + 0.3 * hash(id + 9.2));
        acc += flake * bright * (1.0 - acc);
    }

    float a = clamp(acc * alpha, 0.0, 0.95);
    vec3 col = vec3(0.95, 0.97, 1.0);
    fragColor = vec4(col * a, a) * qt_Opacity;
}
