#version 300 es
precision highp float;
in vec2 v_texcoord;
uniform sampler2D tex;
layout(location = 0) out vec4 fragColor;
void main() {
    vec4 c = texture(tex, v_texcoord);
    float g = dot(c.rgb, vec3(0.299, 0.587, 0.114));
    vec3 w = c.rgb * vec3(1.0, 0.93, 0.80);
    fragColor = vec4(w, c.a);
}
