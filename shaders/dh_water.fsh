#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"

uniform float far;

in vec2 vLmCoord;
in vec4 vColor;
in vec3 vNormalWorld;
in vec3 vPlayerPos;

/* RENDERTARGETS: 4,5 */
layout(location = 0) out vec4 outTransAlbedo;
layout(location = 1) out vec4 outTransNormalData;

void main() {
#ifndef DH_SUPPORT
    discard;
#endif
    if (length(vPlayerPos) < far * 0.72) discard;

    vec2 lm = saturate(vLmCoord);
    float signedLM = pack2x8(lm.x, lm.y) + 1.0;
    outTransAlbedo = vec4(vColor.rgb, 1.0);
    outTransNormalData = vec4(octEncode(normalize(vNormalWorld)), signedLM, 1.0);
}
