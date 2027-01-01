#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"

uniform sampler2D gtexture;

in vec2 vTexCoord;
in vec2 vLmCoord;
in vec4 vColor;
in vec3 vNormalWorld;
flat in int vMatId;

/* RENDERTARGETS: 4,5 */
layout(location = 0) out vec4 outTransAlbedo;
layout(location = 1) out vec4 outTransNormalData;

void main() {
    vec4 tex = texture2D(gtexture, vTexCoord);
    vec4 col = vec4(tex.rgb * vColor.rgb, tex.a * vColor.a);
    if (col.a < 0.01 && vMatId != MAT_WATER) discard;

    float isWater = (vMatId == MAT_WATER) ? 1.0 : 0.0;
    bool  isIce   = (vMatId == MAT_ICE_SNOW);
    vec2 lm = saturate(vLmCoord);
    float packedLM = pack2x8(lm.x, lm.y) + 1.0;
    // Encoding in .b: > 0 = water, (-500..0) = glass/weather, <= -500 = translucent ice
    float signedLM = (isWater > 0.5) ? packedLM : (isIce ? -(packedLM + 500.0) : -packedLM);

    outTransAlbedo = vec4(col.rgb, isWater > 0.5 ? 1.0 : col.a);
    outTransNormalData = vec4(octEncode(normalize(vNormalWorld)), signedLM, 1.0);
}
