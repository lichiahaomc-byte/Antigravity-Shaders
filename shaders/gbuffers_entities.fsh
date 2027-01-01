#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/pbr.glsl"

uniform sampler2D gtexture;
uniform sampler2D specular;
uniform vec4 entityColor;
uniform int entityId;

in vec2 vTexCoord;
in vec2 vLmCoord;
in vec4 vColor;
in vec3 vNormalWorld;

/* RENDERTARGETS: 0,1,2,6 */
layout(location = 0) out vec4 outAlbedoAO;
layout(location = 1) out vec4 outNormalLM;
layout(location = 2) out vec4 outPBR;
layout(location = 3) out vec4 outGeoMat;

void main() {
    vec4 tex = texture2D(gtexture, vTexCoord);
    if (tex.a < 0.1) discard;

    vec3 albedo = tex.rgb * vColor.rgb;
    albedo = mix(albedo, entityColor.rgb, entityColor.a);

    vec3 n = normalize(vNormalWorld);
    vec4 specSample = texture2D(specular, vTexCoord);

    float roughness, f0Enc, sssOrPorosity, emission;
    decodePBRMaterial(specSample, srgbToLinear(albedo), MAT_ENTITY, roughness, f0Enc, sssOrPorosity, emission);

    outAlbedoAO = vec4(albedo, 1.0);
    outNormalLM = vec4(octEncode(n), saturate(vLmCoord));
    outPBR      = vec4(roughness, f0Enc, sssOrPorosity, emission);
    outGeoMat   = vec4(octEncode(n), float(MAT_ENTITY) / 255.0, 0.0);
}
