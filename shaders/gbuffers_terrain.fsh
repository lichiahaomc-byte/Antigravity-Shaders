#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/pbr.glsl"

uniform sampler2D gtexture;
uniform sampler2D normals;
uniform sampler2D specular;

in vec2 vTexCoord;
in vec2 vLmCoord;
in vec4 vColor;
in vec3 vNormalWorld;
in vec3 vTangentWorld;
in vec3 vBitangentWorld;
in vec3 vPlayerPos;
in vec2 vMidTexCoord;
in vec2 vTileHalfSize;
flat in int vMatId;

/* RENDERTARGETS: 0,1,2,6 */
layout(location = 0) out vec4 outAlbedoAO;
layout(location = 1) out vec4 outNormalLM;
layout(location = 2) out vec4 outPBR;
layout(location = 3) out vec4 outGeoMat;

vec2 wrapAtlasUV(vec2 uv, vec2 tileMin, vec2 tileSize) {
    return tileMin + fract((uv - tileMin) / max(tileSize, vec2(1e-5))) * tileSize;
}

void main() {
    vec2 texCoord = vTexCoord;
    vec2 dUVdx = dFdx(vTexCoord);
    vec2 dUVdy = dFdy(vTexCoord);

    mat3 TBN = mat3(normalize(vTangentWorld), normalize(vBitangentWorld), normalize(vNormalWorld));
    float pomAO = 1.0;

#if defined(LABPBR_ENABLED) && defined(POM_ENABLED)
    float dist = length(vPlayerPos);
    if (dist < 42.0 && vTileHalfSize.x > 1e-5 && vTileHalfSize.y > 1e-5) {
        vec4 nCheck = textureGrad(normals, texCoord, dUVdx, dUVdy);
        if (nCheck.a > 0.005 && nCheck.a < 0.999) {
            vec2 tileSize = vTileHalfSize * 2.0;
            vec2 tileMin  = vMidTexCoord - vTileHalfSize;
            vec3 viewDirWorld = normalize(-vPlayerPos);
            vec3 viewDirTS = normalize(transpose(TBN) * viewDirWorld);

            float layerDepth = 1.0 / float(POM_SAMPLES);
            vec2 deltaUV = (viewDirTS.xy / max(abs(viewDirTS.z), 0.25)) * POM_DEPTH * tileSize * layerDepth;

            float curDepth = 0.0;
            vec2 curUV = texCoord;
            float h = textureGrad(normals, curUV, dUVdx, dUVdy).a;

            for (int i = 0; i < POM_SAMPLES; i++) {
                if (curDepth >= (1.0 - h)) break;
                curUV -= deltaUV;
                curDepth += layerDepth;
                vec2 wrapped = wrapAtlasUV(curUV, tileMin, tileSize);
                h = textureGrad(normals, wrapped, dUVdx, dUVdy).a;
            }
            texCoord = wrapAtlasUV(curUV, tileMin, tileSize);
            pomAO = mix(1.0, 0.72 + 0.28 * h, smoothstep(42.0, 28.0, dist));
        }
    }
#endif

    vec4 texSample = textureGrad(gtexture, texCoord, dUVdx, dUVdy);
    if (texSample.a < 0.1) discard;

    // With separateAo = true, vColor.a carries vanilla baked vertex AO
    vec3 albedo = texSample.rgb * vColor.rgb;
    float vertexAO = vColor.a;

    vec3 geoNormal = normalize(vNormalWorld);
    vec3 shadeNormal = geoNormal;
    float texAO = 1.0;
    bool hasCustomNormal = false;

#ifdef LABPBR_ENABLED
    vec4 nSample = textureGrad(normals, texCoord, dUVdx, dUVdy);
    if (nSample.r > 0.004 || nSample.g > 0.004) {
        vec2 nXY = nSample.rg * 2.0 - 1.0;
        float nZ = sqrt(max(1.0 - dot(nXY, nXY), 0.0));
        vec3 tangentN = normalize(vec3(nXY, nZ));
        shadeNormal = normalize(TBN * tangentN);
        texAO = mix(1.0, nSample.b, step(0.01, nSample.b));
        hasCustomNormal = true;
    }
#endif

#ifdef AUTO_PBR
    // Procedural vanilla texture micro-bump normal (clamped strictly inside atlas tile -> zero edge outlines!)
    if (!hasCustomNormal && vMatId != MAT_FOLIAGE && vMatId != MAT_FOLIAGE_TOP && vMatId != MAT_LEAVES) {
        float distFade = smoothstep(16.0, 4.0, length(vPlayerPos));
        if (distFade > 0.01 && vTileHalfSize.x > 1e-5 && vTileHalfSize.y > 1e-5) {
            vec2 tileMin = vMidTexCoord - vTileHalfSize + vec2(1e-5);
            vec2 tileMax = vMidTexCoord + vTileHalfSize - vec2(1e-5);
            // Fixed 1-texel step inside a 16x16 Minecraft block tile (never grows with distance!)
            vec2 texelStep = vTileHalfSize / 8.0;
            vec2 uvR = clamp(texCoord + vec2(texelStep.x, 0.0), tileMin, tileMax);
            vec2 uvU = clamp(texCoord + vec2(0.0, texelStep.y), tileMin, tileMax);
            float hC = luminance(texSample.rgb);
            float hR = luminance(textureGrad(gtexture, uvR, dUVdx, dUVdy).rgb);
            float hU = luminance(textureGrad(gtexture, uvU, dUVdx, dUVdy).rgb);
            vec2 bumpGrad = clamp(vec2(hC - hR, hC - hU) * 1.15 * distFade, vec2(-0.25), vec2(0.25));
            vec3 autoTS = normalize(vec3(bumpGrad.x, bumpGrad.y, 1.0));
            shadeNormal = normalize(TBN * autoTS);
        }
    }
#endif

    // Foliage normals gently tilt upward for softer, more natural sunlit shading
    if (vMatId == MAT_FOLIAGE || vMatId == MAT_FOLIAGE_TOP) {
        shadeNormal = normalize(mix(shadeNormal, vec3(0.0, 1.0, 0.0), 0.55));
    }

    vec4 specSample = textureGrad(specular, texCoord, dUVdx, dUVdy);
    float roughness, f0Enc, sssOrPorosity, emission;
    decodePBRMaterial(specSample, srgbToLinear(albedo), vMatId, roughness, f0Enc, sssOrPorosity, emission);

    float combinedAO = saturate(vertexAO * texAO * pomAO);

    outAlbedoAO = vec4(albedo, combinedAO);
    outNormalLM = vec4(octEncode(shadeNormal), saturate(vLmCoord));
    outPBR      = vec4(roughness, f0Enc, sssOrPorosity, emission);
    outGeoMat   = vec4(octEncode(geoNormal), float(vMatId) / 255.0, 0.0);
}
