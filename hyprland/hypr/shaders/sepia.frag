#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
layout(location = 0) out vec4 fragColor;
void main() {
    vec4 c = texture(tex, v_texcoord);
    float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
    vec3 s = vec3(g * 1.07, g * 0.94, g * 0.74);
    fragColor = vec4(mix(c.rgb, s, 0.85), c.a);
}
