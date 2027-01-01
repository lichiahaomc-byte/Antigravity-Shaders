// =============================================================================
// Antigravity Shaderpack - Shadow Mapping (Distortion, PCSS & Colored Shadows)
// =============================================================================

#ifndef ANTIGRAVITY_SHADOWS_GLSL
#define ANTIGRAVITY_SHADOWS_GLSL

const float SHADOW_DISTORT_BIAS = 0.85;

// Non-linear shadow map distortion: allocates much higher texel density near camera
vec2 distortShadowPos(vec2 pos) {
    float len = length(pos);
    float factor = (1.0 - SHADOW_DISTORT_BIAS) + len * SHADOW_DISTORT_BIAS;
    return pos / factor;
}

float getShadowDistortFactor(vec2 pos) {
    return (1.0 - SHADOW_DISTORT_BIAS) + length(pos) * SHADOW_DISTORT_BIAS;
}

vec2 vogelDiskSample(int index, int count, float phi) {
    const float GOLDEN_ANGLE = 2.39996323;
    float r = sqrt((float(index) + 0.5) / float(count));
    float theta = float(index) * GOLDEN_ANGLE + phi;
    return vec2(cos(theta), sin(theta)) * r;
}

// Evaluate shadows with PCSS (High/Ultra) or Vogel PCF (Low/Medium) + Colored Stained Glass
vec3 evaluateShadows(
    vec3 playerPos,
    vec3 geoNormalWorld,
    vec3 lightDirWorld,
    float dither,
    sampler2D sTex0,
    sampler2D sTex1,
    sampler2D sColor0,
    mat4 sModelView,
    mat4 sProjection,
    float sMapRes
) {
    float NdotL = dot(geoNormalWorld, lightDirWorld);

    // Distance fade before reaching shadowDistance edge
    float dist = length(playerPos);
    float edgeFade = smoothstep(shadowDistance * 0.82, shadowDistance * 0.98, dist);
    if (edgeFade >= 0.999) return vec3(1.0);

    // Tight near-field normal-scaled bias so thin blocks (like leaf litter & carpets) cast crisp micro-shadows!
    float distortApprox = clamp(dist / shadowDistance, 0.0, 1.0);
    float biasScale = mix(0.016, 0.22, distortApprox);
    vec3 biasedPos = playerPos + geoNormalWorld * biasScale * (1.15 - 0.55 * max(NdotL, 0.0)) + lightDirWorld * 0.012;

    vec4 shadowClip = sProjection * (sModelView * vec4(biasedPos, 1.0));
    vec3 shadowNDC = shadowClip.xyz / shadowClip.w;

    float distortFactor = getShadowDistortFactor(shadowNDC.xy);
    shadowNDC.xy /= distortFactor;
    shadowNDC.z *= 0.2; // Depth compression matching shadow.vsh

    vec3 shadowUV = shadowNDC * 0.5 + 0.5;
    if (shadowUV.x <= 0.002 || shadowUV.x >= 0.998 || shadowUV.y <= 0.002 || shadowUV.y >= 0.998 || shadowUV.z >= 0.999) {
        return vec3(1.0);
    }

    // Tiny depth epsilon (~0.02 blocks) since world-space normal bias already prevents acne ->
    // allows 1/16-block thin blocks (leaf_litter, carpets, rails, pressure plates) to cast crisp micro-shadows!
    float receiverDepth = shadowUV.z - 0.000018 * distortFactor;
    float phi = dither * TAU;
    float texelSize = 1.0 / sMapRes;

#if SHADOW_QUALITY >= 2
    // =========================================================================
    // PCSS: Percentage-Closer Soft Shadows (Blocker Search + Variable Penumbra)
    // =========================================================================
    const int BLOCKER_SAMPLES = (SHADOW_QUALITY == 3) ? 10 : 6;
    const int PCF_SAMPLES     = (SHADOW_QUALITY == 3) ? 16 : 10;

    float searchRadius = 10.0 * texelSize / distortFactor;
    float blockerSum = 0.0;
    float blockerCount = 0.0;

    for (int i = 0; i < BLOCKER_SAMPLES; i++) {
        vec2 offset = vogelDiskSample(i, BLOCKER_SAMPLES, phi) * searchRadius;
        float d = texture2D(sTex1, shadowUV.xy + offset).r;
        if (d < receiverDepth) {
            blockerSum += d;
            blockerCount += 1.0;
        }
    }

    float penumbraRadius = 1.2 * texelSize / distortFactor;
    if (blockerCount > 0.0) {
        float avgBlocker = blockerSum / blockerCount;
        float penumbra = clamp((receiverDepth - avgBlocker) * 42.0, 0.8, 12.0);
        penumbraRadius = penumbra * texelSize / distortFactor;
    }

    vec3 shadowAccum = vec3(0.0);
    for (int i = 0; i < PCF_SAMPLES; i++) {
        vec2 offset = vogelDiskSample(i, PCF_SAMPLES, phi) * penumbraRadius;
        vec2 uv = shadowUV.xy + offset;
        float opaqueDepth = texture2D(sTex1, uv).r;
        float opaqueVis = step(receiverDepth, opaqueDepth);

#ifdef COLORED_SHADOWS
        float allDepth = texture2D(sTex0, uv).r;
        if (opaqueVis > 0.5 && allDepth < receiverDepth) {
            vec4 colSample = texture2D(sColor0, uv);
            vec3 tinted = mix(vec3(1.0), srgbToLinear(colSample.rgb) * 1.35, saturate(colSample.a));
            shadowAccum += tinted;
        } else {
            shadowAccum += vec3(opaqueVis);
        }
#else
        shadowAccum += vec3(opaqueVis);
#endif
    }
    vec3 result = shadowAccum / float(PCF_SAMPLES);

#else
    // =========================================================================
    // Fast Vogel Disk PCF (Low / Medium)
    // =========================================================================
    const int PCF_SAMPLES = (SHADOW_QUALITY == 1) ? 8 : 4;
    float radius = 2.0 * texelSize / distortFactor;

    vec3 shadowAccum = vec3(0.0);
    for (int i = 0; i < PCF_SAMPLES; i++) {
        vec2 offset = vogelDiskSample(i, PCF_SAMPLES, phi) * radius;
        vec2 uv = shadowUV.xy + offset;
        float opaqueVis = step(receiverDepth, texture2D(sTex1, uv).r);
#ifdef COLORED_SHADOWS
        float allDepth = texture2D(sTex0, uv).r;
        if (opaqueVis > 0.5 && allDepth < receiverDepth) {
            vec4 colSample = texture2D(sColor0, uv);
            shadowAccum += mix(vec3(1.0), srgbToLinear(colSample.rgb) * 1.35, saturate(colSample.a));
        } else {
            shadowAccum += vec3(opaqueVis);
        }
#else
        shadowAccum += vec3(opaqueVis);
#endif
    }
    vec3 result = shadowAccum / float(PCF_SAMPLES);
#endif

    return mix(result, vec3(1.0), edgeFade);
}

#endif
