
#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/shadows.glsl"

uniform sampler2D colortex0;
uniform sampler2D depthtex0;
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;

#ifdef DISTANT_HORIZONS
uniform sampler2D dhDepthTex0;
uniform mat4 dhProjectionInverse;
uniform float dhFarPlane;
#endif

uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;

uniform vec3 cameraPosition;
uniform vec3 sunPosition;
uniform vec3 moonPosition;
uniform float rainStrength;
uniform float wetness;
uniform float near;
uniform float far;
uniform float frameTimeCounter;
uniform int frameCounter;
uniform int moonPhase;
uniform int worldTime;
uniform int isEyeInWater;
uniform ivec2 eyeBrightnessSmooth;

in vec2 vTexCoord;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outHDR;

vec3 sampleVolumetricShadow(vec3 playerPos) {
    vec4 sClip = shadowProjection * (shadowModelView * vec4(playerPos, 1.0));
    vec3 sNDC = sClip.xyz / sClip.w;
    float distort = getShadowDistortFactor(sNDC.xy);
    sNDC.xy /= distort;
    sNDC.z *= 0.2;
    vec3 sUV = sNDC * 0.5 + 0.5;
    if (sUV.x <= 0.002 || sUV.x >= 0.998 || sUV.y <= 0.002 || sUV.y >= 0.998 || sUV.z >= 0.999) {
        return vec3(1.0);
    }
    float opaqueVis = step(sUV.z - 0.0004, texture2D(shadowtex1, sUV.xy).r);
#ifdef COLORED_SHADOWS
    float allVis = step(sUV.z - 0.0004, texture2D(shadowtex0, sUV.xy).r);
    if (opaqueVis > 0.5 && allVis < 0.5) {
        vec4 c = texture2D(shadowcolor0, sUV.xy);
        return mix(vec3(1.0), srgbToLinear(c.rgb) * 1.35, saturate(c.a));
    }
#endif
    return vec3(opaqueVis);
}

void main() {
    vec3 color = texture2D(colortex0, vTexCoord).rgb;
    float depth = texture2D(depthtex0, vTexCoord).r;

    bool isSky = depth >= 0.99999;
    bool isDH = false;
    vec3 viewPos = screenToView(vTexCoord, isSky ? 1.0 : depth, gbufferProjectionInverse);

#ifdef DISTANT_HORIZONS
    float dhDepth = texture2D(dhDepthTex0, vTexCoord).r;
    if (isSky && dhDepth < 0.99999) {
        isSky = false;
        isDH = true;
        viewPos = screenToView(vTexCoord, dhDepth, dhProjectionInverse);
    }
#endif

    vec3 playerPos = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
    float dist = isSky ? 180.0 : length(playerPos);
    vec3 viewDir = normalize(playerPos);

    mat3 mvInv3 = mat3(gbufferModelViewInverse);
    vec3 sunDir  = normalize(mvInv3 * normalize(sunPosition));
    vec3 moonDir = computeRealMoonDir(sunDir, moonPhase, worldTime);
    bool isDay   = sunDir.y > -0.05;
    vec3 lightDir = isDay ? sunDir : normalize(mvInv3 * normalize(moonPosition));
    vec3 lightCol = isDay ? getSunColor(sunDir, rainStrength) : getMoonColor(moonDir, rainStrength) * (0.28 + 0.72 * getMoonPhaseFraction(sunDir, moonDir));
    vec3 skyAmb   = computeSkyAmbient(vec3(0.0, 1.0, 0.0), sunDir, moonDir, rainStrength);

    // =========================================================================
    // Underwater Volumetric Scattering & Absorption
    // =========================================================================
    if (isEyeInWater == 1) {
        float d = isSky ? 42.0 : dist;
        vec3 uwAbsorb = exp(-vec3(0.18, 0.065, 0.038) * d / max(WATER_CLARITY, 0.3));
        float upGrad = saturate(viewDir.y * 0.5 + 0.5);
        vec3 uwDeepCol = vec3(0.012, 0.055, 0.11);
        vec3 uwSurfCol = vec3(0.035, 0.16, 0.22);
        vec3 uwFogCol = mix(uwDeepCol, uwSurfCol, upGrad) * (luminance(lightCol) * 0.20 + luminance(skyAmb) * 0.90 + 0.06);
        color = color * uwAbsorb + uwFogCol * (1.0 - uwAbsorb);

#if defined(VOLUMETRIC_FOG) && !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)
        float dither = interleavedGradientNoiseTemporal(gl_FragCoord.xy, frameCounter);
        float maxD = min(d, 48.0);
        float stepL = maxD / float(VL_SAMPLES);
        float phase = henyeyGreensteinPhase(dot(viewDir, lightDir), 0.72);
        vec3 godray = vec3(0.0);
        for (int i = 0; i < VL_SAMPLES; i++) {
            float t = (float(i) + dither) * stepL;
            vec3 p = viewDir * t;
            vec3 vis = sampleVolumetricShadow(p);
            float atten = exp(-t * 0.06);
            godray += vis * atten * stepL;
        }
        color += godray * lightCol * vec3(0.35, 0.85, 1.0) * (0.15 + phase * 1.8) * 0.014;
#endif
        outHDR = vec4(color, 1.0);
        return;
    }

    // =========================================================================
    // Nether & End Atmospheric Distance Fog
    // =========================================================================
#ifdef DIMENSION_NETHER
    if (!isSky) {
        float fogAmt = 1.0 - exp(-dist * 0.011 * FOG_DENSITY);
        vec3 netherFog = vec3(0.28, 0.075, 0.032);
        color = mix(color, netherFog, saturate(fogAmt));
    }
    outHDR = vec4(color, 1.0);
    return;
#elif defined(DIMENSION_END)
    if (!isSky) {
        float fogAmt = 1.0 - exp(-dist * 0.0055 * FOG_DENSITY);
        vec3 endFog = vec3(0.035, 0.018, 0.065);
        color = mix(color, endFog, saturate(fogAmt));
    }
    outHDR = vec4(color, 1.0);
    return;
#endif

    // =========================================================================
    // Overworld Aerial Perspective / Distance & Height Fog (with Cave Adaptation!)
    // =========================================================================
    float eyeSkyFactor = smoothstep(0.02, 0.35, float(eyeBrightnessSmooth.y) / 240.0);

    if (!isSky) {
        // Keep mid-to-far forests sharp & detailed; only blend horizon sky at the very edge of render distance!
        float maxFogDist = isDH ? max(far * 2.5, 420.0) : far;
        float farHorizonBlend = smoothstep(maxFogDist * 0.78, maxFogDist * 1.02, dist) * eyeSkyFactor;
        vec3 outdoorFog  = computeSkyAmbient(vec3(viewDir.x, max(viewDir.y, 0.08), viewDir.z), sunDir, moonDir, rainStrength) * 1.05;
        vec3 caveFog     = vec3(0.008, 0.011, 0.016);
        vec3 cleanFogCol = mix(caveFog, outdoorFog, eyeSkyFactor);
        vec3 fullSkyFog  = computePhysicalSky(viewDir, sunDir, moonDir, rainStrength, wetness, false, frameTimeCounter);
        vec3 fogCol      = mix(cleanFogCol, fullSkyFog, farHorizonBlend);

        float heightFactor = exp(-max(cameraPosition.y + playerPos.y - 64.0, 0.0) * 0.018);
        float baseDensity = (0.00042 + rainStrength * 0.0042 * eyeSkyFactor) * FOG_DENSITY * (0.45 + 0.55 * heightFactor);
        baseDensity *= mix(0.65, 1.0, eyeSkyFactor);
        // Keep foreground 28 blocks crystal-clear without haze
        float fogDist = max(dist - 28.0 * eyeSkyFactor, 0.0);
        float fogTrans = exp(-fogDist * baseDensity);
        // Push chunk-border fog out to 86%..104% so distant lakes & forests stay crisp!
        float borderFog = smoothstep(maxFogDist * 0.86, maxFogDist * 1.04, dist) * (isDH ? DH_FOG_BLEND : 1.0) * eyeSkyFactor;
        float fogFactor = saturate(1.0 - fogTrans * (1.0 - borderFog));
        color = mix(color, fogCol, fogFactor);
    }

    // =========================================================================
    // Volumetric Sunlight Godrays (Crepuscular Rays)
    // =========================================================================
#ifdef VOLUMETRIC_FOG
    if (eyeSkyFactor > 0.01) {
        float dither = interleavedGradientNoiseTemporal(gl_FragCoord.xy, frameCounter);
        float maxRayDist = min(dist, shadowDistance * 0.92);
        float stepLen = maxRayDist / float(VL_SAMPLES);

        float cosTheta = dot(viewDir, lightDir);
        float phaseFwd = henyeyGreensteinPhase(cosTheta, 0.78);
        float phaseIso = 0.079577; // 1 / (4*PI)
        float phase = mix(phaseIso, phaseFwd, 0.85);

        // Crisp distant trees even at sunrise/sunset (subtle golden shafts, never washing out horizon forests!)
        float sunsetBoost = 1.0 + 1.15 * smoothstep(0.24, 0.0, abs(sunDir.y));
        float vlDensity = (0.00032 + rainStrength * 0.0028) * FOG_DENSITY * sunsetBoost * eyeSkyFactor;

        vec3 vlAccum = vec3(0.0);
        float trans = 1.0;

        for (int i = 0; i < VL_SAMPLES; i++) {
            float t = (float(i) + dither) * stepLen;
            vec3 p = viewDir * t;
            float worldY = cameraPosition.y + p.y;
            float hDens = exp(-max(worldY - 62.0, 0.0) * 0.018);
            float sigma = vlDensity * (0.35 + 0.65 * hDens);

            vec3 shadowVis = sampleVolumetricShadow(p);
            vec3 scatter = (lightCol * shadowVis * phase * 1.15 + skyAmb * 0.05) * sigma;
            float stepT = exp(-sigma * stepLen);
            vlAccum += trans * scatter * stepLen;
            trans *= stepT;
        }

        color = color * trans + vlAccum;
    }
#endif

    outHDR = vec4(max(color, vec3(0.0)), 1.0);
}
