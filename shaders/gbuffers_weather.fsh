#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"

uniform sampler2D gtexture;

in vec2 vTexCoord;
in vec2 vLmCoord;
in vec4 vColor;

/* RENDERTARGETS: 4,5 */
layout(location = 0) out vec4 outTransAlbedo;
layout(location = 1) out vec4 outTransNormalData;

void main() {
    vec4 tex = texture2D(gtexture, vTexCoord) * vColor;
    if (tex.a < 0.05) discard;

    // Subtle semi-transparent rain streaks & snow flakes
    float signedLM = -(pack2x8(saturate(vLmCoord.x), saturate(vLmCoord.y)) + 1.0);
    outTransAlbedo = vec4(tex.rgb * 0.85, tex.a * 0.45);
    outTransNormalData = vec4(octEncode(vec3(0.0, 1.0, 0.0)), signedLM, 1.0);
}
