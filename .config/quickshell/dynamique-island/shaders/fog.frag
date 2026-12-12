#version 440
// Brouillard : nappes douces (bruit fractal) qui dérivent lentement, plus
// denses en bas de l'écran.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float alpha;
    vec2 res;
};
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
    float v = 0.0, a = 0.5;
    for (int i = 0; i < 5; i++) { v += a * noise(p); p *= 2.03; a *= 0.5; }
    return v;
}
void main() {
    vec2 uv = qt_TexCoord0 * vec2(res.x / res.y, 1.0) * 2.2;
    float n = fbm(uv + vec2(time * 0.035, time * 0.008));
    n = fbm(uv + n * 1.4 + vec2(-time * 0.02, 0.0));
    float low = mix(0.45, 1.0, smoothstep(0.0, 1.0, qt_TexCoord0.y));
    float a = clamp(smoothstep(0.25, 0.85, n) * low * 0.55 * alpha, 0.0, 0.7);
    vec3 col = vec3(0.86, 0.88, 0.92);
    fragColor = vec4(col * a, a) * qt_Opacity;
}
