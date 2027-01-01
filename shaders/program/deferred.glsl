
#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/pbr.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/clouds.glsl"

// =============================================================================
// Pipeline Buffer Formats & Shadow Constants (Parsed by Iris & OptiFine)
// =============================================================================
/*
const int colortex0Format = RGBA16F;
const int colortex1Format = RGBA16F;
const int colortex2Format = RGBA16F;
const int colortex3Format = RGBA16F;
const int colortex4Format = RGBA16F;
const int colortex5Format = RGBA16F;
const int colortex6Format = RGBA16F;
const int colortex7Format = RGBA16F;
*/

const bool colortex3Clear = false;
const bool colortex7Clear = false;

const bool  shadowHardwareFiltering = false;
const float ambientOcclusionLevel   = 0.0;
const float eyeBrightnessHalflife   = 6.0;
const float centerDepthHalflife     = 1.2;

#include "/lib/shadows.glsl"

uniform sampler2D colortex0;
uniform sampler2D colortex1;
uniform sampler2D colortex2;
uniform sampler2D colortex6;
uniform sampler2D depthtex0;
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;

#ifdef DISTANT_HORIZONS
uniform sampler2D dhDepthTex0;
uniform mat4 dhProjectionInverse;
uniform float dhNearPlane;
uniform float dhFarPlane;
#endif

uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 shadowModelView;
uniform mat4 shadowProjection;

uniform vec3 cameraPosition;
uniform vec3 sunPosition;
uniform vec3 moonPosition;
uniform vec3 shadowLightPosition;
uniform float rainStrength;
uniform float wetness;
uniform float near;
uniform float far;
uniform float viewWidth;
uniform float viewHeight;
uniform float frameTimeCounter;
uniform int frameCounter;
uniform int moonPhase;
uniform int worldTime;
uniform int heldBlockLightValue;
uniform int heldBlockLightValue2;
uniform float nightVision;
uniform float blindness;

in vec2 vTexCoord;

/* RENDERTARGETS: 0,6 */
layout(location = 0) out vec4 outHDR;
layout(location = 1) out vec4 outAlbedoGTAO;

// Screen-Space Ground-Truth Ambient Occlusion (GTAO)
float computeGTAO(vec2 uv, vec3 viewPos, vec3 viewNormal, float dither) {
#ifndef GTAO_ENABLED
    return 1.0;
#endif
    float radius = clamp(1.15 / max(-viewPos.z, 0.5), 0.008, 0.065);
    float occ = 0.0;
    const int SAMPLES = GTAO_SAMPLES;

    for (int i = 0; i < SAMPLES; i++) {
        float angle = (float(i) + dither) * (TAU / float(SAMPLES));
        float r = radius * (0.25 + 0.75 * fract(dither * 3.7 + float(i) * 0.6180339));
        vec2 sampleUV = uv + vec2(cos(angle), sin(angle)) * r * vec2(viewHeight / viewWidth, 1.0);

        if (sampleUV.x < 0.0 || sampleUV.x > 1.0 || sampleUV.y < 0.0 || sampleUV.y > 1.0) continue;
        float sd = texture2D(depthtex0, sampleUV).r;
        if (sd >= 0.99999) continue;

        vec3 sampleView = screenToView(sampleUV, sd, gbufferProjectionInverse);
        vec3 diff = sampleView - viewPos;
        float dist = length(diff);
        if (dist < 1e-4) continue;

        float cosH = dot(viewNormal, diff / dist);
        float rangeFade = smoothstep(2.2, 0.15, dist);
        occ += saturate(cosH - 0.12) * rangeFade;
    }

    return saturate(1.0 - (occ / float(SAMPLES)) * 1.45);
}

// Fast Screen-Space Contact Shadow (casts crisp dynamic shadows from handheld torches & sun/moon!)
float computeContactShadow(vec3 viewOrigin, vec3 viewRayDir, float maxDist, int steps, float dither) {
    vec3 startView = viewOrigin + viewRayDir * 0.03;
    float stepLen = maxDist / float(steps);
    float shadow = 1.0;

    for (int i = 0; i < steps; i++) {
        float t = (float(i) + 0.35 + dither * 0.65) * stepLen;
        vec3 sampleView = startView + viewRayDir * t;
        if (sampleView.z > -near) break;

        vec3 sp = viewToScreen(sampleView, gbufferProjection);
        if (sp.x < 0.002 || sp.x > 0.998 || sp.y < 0.002 || sp.y > 0.998) break;

        float sceneDepth = texture2D(depthtex0, sp.xy).r;
        // Ignore player hand depth (< 0.56) so held item doesn't self-shadow the world
        if (sceneDepth < 0.56 || sceneDepth >= 0.99999) continue;

        float rayLinZ   = -sampleView.z;
        float sceneLinZ = linearizeDepth(sceneDepth, near, far);
        float diff = rayLinZ - sceneLinZ;
        float thickness = max(0.08, t * 0.16);

        if (diff > 0.045 && diff < thickness) {
            float fade = 1.0 - smoothstep(0.65, 1.0, float(i) / float(steps));
            shadow = min(shadow, 1.0 - fade * 0.88);
            if (shadow < 0.15) break;
        }
    }
    return shadow;
}

void main() {
    float depth = texture2D(depthtex0, vTexCoord).r;
    bool isDH = false;

#ifdef DISTANT_HORIZONS
    float dhDepth = texture2D(dhDepthTex0, vTexCoord).r;
    if (depth >= 0.99999 && dhDepth < 0.99999) {
        isDH = true;
    }
#endif

    // World-space sun & astronomically accurate phase-orbiting moon directions
    mat3 mvInv3 = mat3(gbufferModelViewInverse);
    vec3 sunDir  = normalize(mvInv3 * normalize(sunPosition));
    vec3 vanillaMoonDir = normalize(mvInv3 * normalize(moonPosition));
    vec3 moonDir = computeRealMoonDir(sunDir, moonPhase, worldTime);
    vec3 lightDir = normalize(mvInv3 * normalize(shadowLightPosition));

    float dither = interleavedGradientNoiseTemporal(gl_FragCoord.xy, frameCounter);

    // =========================================================================
    // Sky Pass (Physical Multi-Scattering Sky + Dual-Layer Volumetric Clouds)
    // =========================================================================
    if (depth >= 0.99999 && !isDH) {
        vec3 viewPos = screenToView(vTexCoord, 1.0, gbufferProjectionInverse);
        vec3 viewDirWorld = normalize(mvInv3 * viewPos);

        vec3 sky = computePhysicalSky(viewDirWorld, sunDir, moonDir, rainStrength, wetness, true, frameTimeCounter);

#if !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)
        vec4 clouds = renderVolumetricClouds(cameraPosition, viewDirWorld, sunDir, moonDir, rainStrength, frameTimeCounter, dither);
        sky = sky * clouds.a + clouds.rgb;
#endif

        outHDR = vec4(sky, 1.0);
        outAlbedoGTAO = vec4(0.0, 0.0, 0.0, 1.0);
        return;
    }

    // =========================================================================
    // Unpack Opaque G-Buffer
    // =========================================================================
    vec4 gAlbedoAO = texture2D(colortex0, vTexCoord);
    vec4 gNormalLM = texture2D(colortex1, vTexCoord);
    vec4 gPBR      = texture2D(colortex2, vTexCoord);
    vec4 gGeoMat   = texture2D(colortex6, vTexCoord);

    vec3 albedoLinear = srgbToLinear(gAlbedoAO.rgb);
    float bakedAO     = gAlbedoAO.a;
    vec3 shadeNormal  = octDecode(gNormalLM.rg);
    // Remap Minecraft 16x16 lightmap texel centers [1/32 .. 31/32] -> exact [0.0 .. 1.0]
    vec2 lm           = saturate((gNormalLM.ba - 0.03125) / 0.9375);
    float roughness   = gPBR.r;
    float f0Encoded   = gPBR.g;
    float sssPorosity = gPBR.b;
    float emission    = gPBR.a;
    vec3 geoNormal    = octDecode(gGeoMat.rg);
    int matId         = int(gGeoMat.b * 255.0 + 0.5);

    float porosity = saturate(-sssPorosity);
    float sss      = saturate(sssPorosity);

    // Reconstruct View & Player Space Positions
    vec3 viewPos;
#ifdef DISTANT_HORIZONS
    if (isDH) {
        viewPos = screenToView(vTexCoord, dhDepth, dhProjectionInverse);
    } else {
        viewPos = screenToView(vTexCoord, depth, gbufferProjectionInverse);
    }
#else
    viewPos = screenToView(vTexCoord, depth, gbufferProjectionInverse);
#endif

    vec3 playerPos = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
    vec3 worldPos  = playerPos + cameraPosition;
    vec3 viewDir   = normalize(-playerPos);

    // =========================================================================
    // Rain Wetness & Reflective Rain Puddles
    // =========================================================================
#if defined(RAIN_PUDDLES) && !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)
    if (wetness > 0.005 && !isDH && matId != MAT_HAND) {
        float skyExposure = smoothstep(0.82, 0.96, lm.y);
        float upFacing = smoothstep(0.55, 0.92, geoNormal.y);
        float puddleNoise = fbm2D(worldPos.xz * 0.22, 3);
        float puddleMask = smoothstep(0.46, 0.66, puddleNoise) * upFacing * skyExposure * wetness;

        // Porous darkening on wet surfaces
        float wetMask = skyExposure * wetness * (0.35 + 0.65 * upFacing);
        albedoLinear *= mix(1.0, 1.0 - porosity * 0.42, wetMask);
        roughness = mix(roughness, max(roughness * 0.45, 0.08), wetMask);

        // Standing puddles are smooth mirrors with raindrop ripples
        if (puddleMask > 0.01) {
            roughness = mix(roughness, 0.03, puddleMask);
            vec3 puddleN = vec3(0.0, 1.0, 0.0);
            if (rainStrength > 0.01) {
                vec2 cell = floor(worldPos.xz * 3.0);
                vec2 f = fract(worldPos.xz * 3.0) - 0.5;
                float rnd = hash12(cell);
                float ph = fract(frameTimeCounter * 1.9 + rnd);
                float d = length(f);
                float rip = sin((d - ph * 0.45) * 48.0) * exp(-d * 8.0) * (1.0 - ph);
                vec2 g = normalize(f + 1e-4) * rip * 0.14 * rainStrength;
                puddleN = normalize(vec3(-g.x, 1.0, -g.y));
            }
            shadeNormal = normalize(mix(shadeNormal, puddleN, puddleMask));
        }
    }
#endif

    // =========================================================================
    // Direct Lighting (Sun / Moon / End Cosmic Light) + PCSS Shadows + SSS
    // =========================================================================
    vec3 directLight = vec3(0.0);

#ifdef DIMENSION_NETHER
    // Nether has no sun; subtle directional lava-glow rim from below
    vec3 netherRim = vec3(0.28, 0.07, 0.025) * saturate(-shadeNormal.y * 0.5 + 0.5);
    directLight += albedoLinear * INV_PI * netherRim;
#elif defined(DIMENSION_END)
    vec3 endLightDir = normalize(vec3(0.35, 0.52, -0.78));
    vec3 endRadiance = vec3(0.42, 0.28, 0.65);
    directLight += evaluatePBRDirect(shadeNormal, viewDir, endLightDir, albedoLinear, roughness, f0Encoded, endRadiance);
#else
    bool isDay = sunDir.y > -0.05;
    // Shadow map uses vanilla sun/moon axis; modulate night brightness by real lunar phase & altitude
    vec3 activeLightDir = isDay ? sunDir : vanillaMoonDir;
    float realMoonLit = 0.28 + 0.72 * getMoonPhaseFraction(sunDir, moonDir) * smoothstep(-0.08, 0.20, moonDir.y);
    vec3 lightRadiance  = isDay ? getSunColor(sunDir, rainStrength) : getMoonColor(vanillaMoonDir, rainStrength) * realMoonLit;

    vec3 shadow = vec3(1.0);
    if (!isDH && matId != MAT_HAND) {
        shadow = evaluateShadows(
            playerPos, geoNormal, activeLightDir, dither,
            shadowtex0, shadowtex1, shadowcolor0,
            shadowModelView, shadowProjection, float(shadowMapResolution)
        );
        // Short screen-space contact shadows ONLY very close to camera (< 10 blocks)
        // Prevents mid/far-distance 1-pixel "pencil outline" self-shadowing on block edges!
        float distToCam = length(playerPos);
        if (max3(shadow) > 0.05 && distToCam < 10.0) {
            vec3 sunDirView = normalize(mat3(gbufferModelView) * activeLightDir);
            float cs = computeContactShadow(viewPos, sunDirView, 0.55, 6, dither);
            float csFade = smoothstep(10.0, 4.5, distToCam);
            shadow *= mix(1.0, cs, csFade * 0.75);
        }
    } else if (isDH) {
        // Approximate macro self-shadowing for DH LOD terrain
        shadow = vec3(smoothstep(-0.1, 0.25, dot(geoNormal, activeLightDir)));
    }

    // Gate direct sun/moon light by skylight (lm.y) to completely eliminate 1-pixel shadow-map light leaks in caves!
    float caveSunMask = isDH ? 1.0 : smoothstep(0.0, 0.08, lm.y);
    shadow *= caveSunMask;

    directLight += evaluatePBRDirect(
        shadeNormal, viewDir, activeLightDir,
        albedoLinear, roughness, f0Encoded,
        lightRadiance * shadow
    );

    // Subsurface Scattering (SSS) for leaves, grass, snow, ice & LabPBR SSS materials
    // Energy-conserving (* INV_PI) with rich chlorophyll warmth so leaves & grass glow lush vibrant green!
#ifdef SSS_ENABLED
    if (sss > 0.01) {
        float backScatter = pow(saturate(dot(viewDir, -activeLightDir)), 3.0);
        float wrapLight = saturate((dot(geoNormal, activeLightDir) + 0.45) / 1.45);
        bool isLeaves  = (matId == MAT_LEAVES);
        bool isFoliage = (matId == MAT_FOLIAGE || matId == MAT_FOLIAGE_TOP || isLeaves);
        vec3 sssTint = isFoliage ? (albedoLinear * vec3(1.18, 1.12, 0.45)) : albedoLinear;
        float sssMult = isLeaves ? 0.62 : 0.45;
        directLight += sssTint * INV_PI * lightRadiance * shadow * sss * (0.26 * wrapLight + 0.70 * backScatter) * sssMult;
    }
#endif
#endif

    // =========================================================================
    // Ambient Sky Irradiance + GTAO + Baked AO (computed early so blocklight gets real corner AO!)
    // =========================================================================
    float gtao = 1.0;
    if (!isDH && matId != MAT_HAND) {
        vec3 viewNormal = normalize(mat3(gbufferModelView) * shadeNormal);
        gtao = computeGTAO(vTexCoord, viewPos, viewNormal, dither);
    }
    float totalAO = mix(1.0, pow(bakedAO, 1.35) * gtao, 0.94);

    // =========================================================================
    // Directional Artificial Blocklight & Dynamic Handheld Light with Contact Shadows!
    // =========================================================================
    float blockL = pow(lm.x, 2.3) * 1.35 + pow(lm.x, 5.2) * 1.65;
    vec3 blockColor = blackbodyColor(BLOCKLIGHT_TEMP);

    // Directional Blocklight from screen-space lightmap gradient (gives tactile relief to walls & bumps!)
    float dirBlockTerm = 1.0;
    if (!isDH && matId != MAT_HAND && lm.x > 0.01) {
        vec3 dPosX = dFdx(playerPos);
        vec3 dPosY = dFdy(playerPos);
        float dLmX = dFdx(lm.x);
        float dLmY = dFdy(lm.x);
        vec3 lmGrad = dPosX * dLmX + dPosY * dLmY;
        float gradLen = length(lmGrad);
        if (gradLen > 1e-5) {
            vec3 approxBlockDir = normalize(lmGrad / gradLen + geoNormal * 0.35);
            dirBlockTerm = mix(0.62, 1.28, saturate(dot(shadeNormal, approxBlockDir) * 0.5 + 0.5));
        }
    }
    // Apply corner/contact AO to blocklight so beds & stair corners stay grounded!
    float blockAO = mix(0.30, 1.0, totalAO);
    vec3 blockLight = albedoLinear * INV_PI * blockColor * blockL * 1.95 * dirBlockTerm * blockAO;

#ifdef DYNAMIC_HANDLIGHT
    float mainHeld = float(heldBlockLightValue);
    float offHeld  = float(heldBlockLightValue2);
    float heldVal  = max(mainHeld, offHeld);
    if (heldVal > 0.5 && !isDH) {
        // Exact 3D view-space position of left-hand (off-hand) or right-hand (main-hand) torch!
        float handSide = (offHeld > mainHeld) ? -0.34 : 0.34;
        vec3 handPosView = vec3(handSide, -0.18, -0.22);
        vec3 toHandView = handPosView - viewPos;
        float dist = length(toHandView);
        float range = heldVal * 1.15;

        if (dist < range) {
            vec3 handDirView  = toHandView / max(dist, 1e-4);
            vec3 handDirWorld = normalize(mat3(gbufferModelViewInverse) * handDirView);
            float atten = sqr(saturate(1.0 - dist / range)) / (1.0 + dist * dist * 0.24);
            float handNdotL = (matId == MAT_HAND) ? 0.58 : saturate(dot(shadeNormal, handDirWorld) * 0.85 + 0.15);

            // Real dynamic screen-space contact shadow cast from held torch onto ground torches, beds & ledges!
            float handShadow = 1.0;
            if (matId != MAT_HAND && dist > 0.35 && dist < 14.0) {
                handShadow = computeContactShadow(viewPos, handDirView, min(dist - 0.25, 3.2), 8, dither);
            }

            blockLight += albedoLinear * INV_PI * blockColor * atten * handNdotL * handShadow * blockAO * (heldVal / 15.0) * 3.6;
        }
    }
#endif

    float skyFactor = pow(lm.y, 1.55);
    vec3 skyAmb = computeSkyAmbient(shadeNormal, sunDir, moonDir, rainStrength);
    vec3 caveAmb = vec3(0.008, 0.010, 0.015) * (1.0 + nightVision * 12.0);
    float metallic = isMetallicMaterial(f0Encoded);

    vec3 ambient = albedoLinear * INV_PI * (1.0 - metallic * 0.75) * (skyAmb * skyFactor * 0.85 + caveAmb) * totalAO;

    // Metallic indirect sky reflection approximation (refined further by SSR in composite)
    if (metallic > 0.5) {
        vec3 R = reflect(-viewDir, shadeNormal);
        vec3 envSky = computeSkyAmbient(R, sunDir, moonDir, rainStrength) * skyFactor;
        vec3 F0 = computeMaterialF0(albedoLinear, f0Encoded);
        ambient += F0 * envSky * (1.0 - roughness * 0.65) * totalAO * 0.85;
    }

    // Emissive contribution
    vec3 emissiveLight = albedoLinear * emission * 2.8;

    vec3 finalHDR = directLight + blockLight + ambient + emissiveLight;
    finalHDR *= (1.0 - blindness * 0.92);

    outHDR = vec4(max(finalHDR, vec3(0.0)), 1.0);
    outAlbedoGTAO = vec4(albedoLinear, gtao);
}
