#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"

uniform float far;

in vec2 vLmCoord;
in vec4 vColor;
in vec3 vNormalWorld;
in vec3 vPlayerPos;

/* RENDERTARGETS: 0,1,2,6 */
layout(location = 0) out vec4 outAlbedoAO;
layout(location = 1) out vec4 outNormalLM;
layout(location = 2) out vec4 outPBR;
layout(location = 3) out vec4 outGeoMat;

void main() {
#ifndef DH_SUPPORT
    discard;
#endif
    // Prevent overlap with vanilla loaded terrain chunks
    if (length(vPlayerPos) < far * 0.72) discard;

    vec3 n = normalize(vNormalWorld);
    outAlbedoAO = vec4(vColor.rgb, 1.0);
    outNormalLM = vec4(octEncode(n), saturate(vLmCoord));
    outPBR      = vec4(0.85, 0.04, 0.0, 0.0);
    outGeoMat   = vec4(octEncode(n), float(MAT_DEFAULT) / 255.0, 1.0); // a=1.0 marks DH LOD pixel
}
