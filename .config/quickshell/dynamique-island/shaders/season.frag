#version 440
// Particules de saison, sur le modèle de la neige : cinq couches de profondeur, chaque pièce se balance et tourne.
//   kind 0 : feuilles d'automne (orange, ocre, brun)    kind 1 : pétales de cerisier (rose)
//   kind 2 : confettis qui se retournent (nouvel an)     kind 3 : braises qui montent (Halloween : orange, un peu de violet)
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float density;   // 0..1 : part des cases qui portent une pièce
    float alpha;
    float kind;
    vec2 res;
};

float hash(vec2 p) {
    p = fract(p * vec2(127.1, 311.7));
    p += dot(p, p + 74.17);
    return fract(p.x * p.y);
}

vec2 rot(vec2 p, float a) {
    float c = cos(a), s = sin(a);
    return vec2(c * p.x - s * p.y, s * p.x + c * p.y);
}

vec3 confettiColor(float t) {
    if (t < 0.17) return vec3(0.95, 0.26, 0.30);
    if (t < 0.34) return vec3(0.98, 0.78, 0.18);
    if (t < 0.51) return vec3(0.25, 0.72, 0.95);
    if (t < 0.68) return vec3(0.35, 0.85, 0.45);
    if (t < 0.85) return vec3(0.82, 0.40, 0.95);
    return vec3(0.98, 0.98, 0.98);
}

void main() {
    vec2 px = qt_TexCoord0 * res;
    float k = res.y / 1080.0;
    vec4 outc = vec4(0.0);

    for (int i = 0; i < 5; i++) {
        float depth = float(i) / 4.0;                 // 0 loin, 1 près
        float cell = mix(90.0, 230.0, depth) * k;
        float size = mix(5.0, 15.0, depth) * k;
        float fall = mix(38.0, 125.0, depth) * k;
        if (kind > 2.5) fall = -fall * 0.7;            // les braises montent

        vec2 uv = px;
        uv.y -= time * fall;
        uv.x += sin(time * 0.5 + px.y / (cell * 2.5) + float(i) * 1.9) * cell * 0.25;

        vec2 g = uv / cell;
        vec2 id = floor(g) + float(i) * 31.0;
        vec2 f = fract(g);
        float h = hash(id);
        if (h > density) continue;

        vec2 c = 0.25 + 0.5 * vec2(hash(id + 1.3), hash(id + 2.7));
        c.x += sin(time * (0.7 + h * 1.4) + h * 6.283) * 0.15;
        vec2 p = (f - c) * cell;
        float ang = time * (0.6 + h * 1.8) * (h > density * 0.5 ? 1.0 : -1.0) + h * 6.283;
        float r = size * (0.6 + 0.8 * hash(id + 4.1));
        float t = hash(id + 7.7);
        float shape = 0.0;
        vec3 base = vec3(1.0);

        if (kind < 0.5) {
            // feuille : fuseau pointu avec une nervure
            vec2 q = rot(p, ang);
            float l = r * 1.8;
            float prof = r * 0.85 * (1.0 - clamp(abs(q.x) / l, 0.0, 1.0));
            shape = (1.0 - smoothstep(prof - k, prof + k, abs(q.y))) * step(abs(q.x), l);
            shape *= 1.0 - 0.28 * (1.0 - smoothstep(0.0, 1.3 * k, abs(q.y)));
            base = t < 0.33 ? vec3(0.86, 0.36, 0.10) : (t < 0.66 ? vec3(0.96, 0.62, 0.13) : vec3(0.62, 0.22, 0.10));
        } else if (kind < 1.5) {
            // pétale : ellipse qui se plie un peu
            vec2 q = rot(p, ang);
            q.y *= 1.0 + 0.45 * sin(time * 2.0 + h * 10.0);
            float d = length(q / vec2(r * 1.2, r * 0.8));
            shape = 1.0 - smoothstep(0.85, 1.05, d);
            base = mix(vec3(1.0, 0.70, 0.82), vec3(1.0, 0.90, 0.94), t);
        } else if (kind < 2.5) {
            // confetti : rectangle qui se retourne
            vec2 q = rot(p, ang * 0.5);
            float sy = max(0.12, abs(cos(time * (2.0 + h * 4.0) + h * 9.0)));
            vec2 dd = abs(q) - vec2(r * 0.9, r * 0.5 * sy);
            shape = 1.0 - smoothstep(-k, k, max(dd.x, dd.y));
            base = confettiColor(t);
        } else {
            // braise : point lumineux qui scintille
            float d = length(p) / (r * 0.75);
            shape = exp(-d * d * 1.2) * (0.7 + 0.3 * sin(time * 6.0 + h * 20.0));
            base = t > 0.82 ? vec3(0.75, 0.30, 1.0) : mix(vec3(1.0, 0.40, 0.04), vec3(1.0, 0.72, 0.15), t);
        }

        float a = clamp(shape * mix(0.55, 1.0, depth), 0.0, 1.0);
        outc = vec4(base * a, a) + outc * (1.0 - a);
    }

    float a = clamp(alpha, 0.0, 1.0);
    fragColor = outc * a * qt_Opacity;
}
