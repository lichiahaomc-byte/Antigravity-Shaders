#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"

in vec4 vColor;

/* RENDERTARGETS: 0,1,2,6 */
layout(location = 0) out vec4 outAlbedoAO;
layout(location = 1) out vec4 outNormalLM;
layout(location = 2) out vec4 outPBR;
layout(location = 3) out vec4 outGeoMat;

void main() {
    if (vColor.a < 0.01) discard;
    outAlbedoAO = vec4(vColor.rgb, 1.0);
    outNormalLM = vec4(octEncode(vec3(0.0, 1.0, 0.0)), 1.0, 1.0);
    outPBR      = vec4(0.9, 0.04, 0.0, 0.5);
    outGeoMat   = vec4(octEncode(vec3(0.0, 1.0, 0.0)), 0.0, 0.0);
}
