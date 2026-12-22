#version 440
// Scène du sélecteur de capture : à l'extérieur de la zone, l'écran figé flouté, voilé à la teinte de la palette et assombri ;
// dans la zone, l'image nette (remplie d'une teinte d'accent en mode Fenêtre) ; contour fin à l'accent avec une lueur douce.
// Compilation : qsb --qt6 -o HyprQuickShot-scene.frag.qsb HyprQuickShot-scene.frag

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(binding = 1) uniform sampler2D sharp;
layout(binding = 2) uniform sampler2D blurred;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 selectionRect;   // x, y, largeur, hauteur (pixels)
    vec4 accent;          // couleur d'accent
    vec4 tint;            // rgb = teinte du voile, a = force
    vec2 screenSize;
    float radius;         // rayon des coins de la zone
    float dim;            // assombrissement hors zone
    float blurAmt;        // 0 = écran net, 1 = entièrement flouté hors zone
    float glow;           // intensité de la lueur du contour
    float fill;           // voile d'accent dans la zone
    float outline;        // épaisseur du contour (pixels)
    float hasSel;         // 1 si une zone existe
};

float sdRoundRect(vec2 p, vec2 c, vec2 hs, float r) {
    vec2 q = abs(p - c) - hs + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void main() {
    vec2 px = qt_TexCoord0 * screenSize;
    vec3 s = texture(sharp, qt_TexCoord0).rgb;
    vec3 b = texture(blurred, qt_TexCoord0).rgb;

    vec2 hs = selectionRect.zw * 0.5;
    vec2 c = selectionRect.xy + hs;
    float d = hasSel > 0.5 ? sdRoundRect(px, c, hs, min(radius, min(hs.x, hs.y))) : 1.0e4;
    float outside = smoothstep(-0.7, 0.7, d);

    vec3 bg = mix(s, b, blurAmt);
    bg = mix(bg, tint.rgb, tint.a);
    bg *= (1.0 - dim);

    vec3 inside = mix(s, accent.rgb, fill);
    vec3 col = mix(inside, bg, outside);

    if (hasSel > 0.5) {
        // Lueur douce, surtout à l'extérieur du cadre, un peu à l'intérieur.
        float g = exp(-max(d, 0.0) / 9.0) * 0.55 + exp(-max(d, 0.0) / 28.0) * 0.45;
        float gIn = exp(-max(-d, 0.0) / 6.0) * 0.25;
        float glowA = glow * (step(0.0, d) * g * 0.5 + (1.0 - step(0.0, d)) * gIn);
        col = mix(col, accent.rgb, clamp(glowA, 0.0, 0.7));
        // Contour fin, net.
        float line = 1.0 - smoothstep(outline * 0.5 - 0.6, outline * 0.5 + 0.6, abs(d));
        col = mix(col, accent.rgb, line * accent.a);
    }

    fragColor = vec4(col, 1.0) * qt_Opacity;
}
