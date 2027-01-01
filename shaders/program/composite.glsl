
#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/pbr.glsl"
#include "/lib/atmosphere.glsl"
#include "/lib/shadows.glsl"
#include "/lib/water.glsl"
#include "/lib/raytrace.glsl"

uniform sampler2D colortex0; // Lit opaque HDR
uniform sampler2D colortex1; // Opaque normal + LM
uniform sampler2D colortex2; // Opaque PBR
uniform sampler2D colortex4; // Translucent albedo + alpha
uniform sampler2D colortex5; // Translucent normal + LM + isWater
uniform sampler2D depthtex0; // All geometry depth (including translucent)
uniform sampler2D depthtex1; // Opaque geometry depth
uniform sampler2D shadowtex0;
uniform sampler2D shadowtex1;
uniform sampler2D shadowcolor0;

#ifdef DISTANT_HORIZONS
uniform sampler2D dhDepthTex0;
uniform sampler2D dhDepthTex1;
uniform mat4 dhProjectionInverse;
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
uniform float rainStrength;
uniform float wetness;
uniform float near;
uniform float far;
uniform float frameTimeCounter;
uniform int frameCounter;
uniform int moonPhase;
uniform int worldTime;
uniform int isEyeInWater;

in vec2 vTexCoord;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outHDR;

void main() {
    vec3 color = texture2D(colortex0, vTexCoord).rgb;

    float depth0 = texture2D(depthtex0, vTexCoord).r;
    float depth1 = texture2D(depthtex1, vTexCoord).r;

    bool isDHWater = false;
#ifdef DISTANT_HORIZONS
    float dhDepth0 = texture2D(dhDepthTex0, vTexCoord).r;
    float dhDepth1 = texture2D(dhDepthTex1, vTexCoord).r;
    if (depth0 >= 0.99999 && dhDepth0 < dhDepth1 - 1e-6) {
        isDHWater = true;
    }
#endif

    mat3 mvInv3 = mat3(gbufferModelViewInverse);
    vec3 sunDir  = normalize(mvInv3 * normalize(sunPosition));
    vec3 moonDir = computeRealMoonDir(sunDir, moonPhase, worldTime);
    bool isDay = sunDir.y > -0.05;
    vec3 activeLightDir = isDay ? sunDir : moonDir;
    vec3 lightCol = isDay ? getSunColor(sunDir, rainStrength) : getMoonColor(moonDir, rainStrength) * (0.28 + 0.72 * getMoonPhaseFraction(sunDir, moonDir));
    float dither = interleavedGradientNoiseTemporal(gl_FragCoord.xy, frameCounter);

    // =========================================================================
    // 1. Opaque Glossy / Metallic / Rain-Puddle Screen-Space Reflections (SSR)
    // =========================================================================
#ifdef SSR_ENABLED
    if (depth1 < 0.99999) {
        vec4 gPBR = texture2D(colortex2, vTexCoord);
        float roughness = gPBR.r;
        float f0Encoded = gPBR.g;
        vec4 gNormalLM = texture2D(colortex1, vTexCoord);
        vec3 N = octDecode(gNormalLM.rg);
        float skyLM = gNormalLM.a;

        // Wetness boosts reflectivity on upward-facing surfaces
        float effRoughness = roughness;
#if defined(RAIN_PUDDLES) && !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)
        float wetBoost = wetness * smoothstep(0.82, 0.96, skyLM) * smoothstep(0.6, 0.95, N.y);
        effRoughness = mix(effRoughness, min(effRoughness, 0.08), wetBoost * 0.75);
#endif

        if (effRoughness < 0.55) {
            vec3 viewPos = screenToView(vTexCoord, depth1, gbufferProjectionInverse);
            vec3 playerPos = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
            vec3 V = normalize(-playerPos);
            vec3 R = reflect(-V, N);
            vec3 Rview = normalize(mat3(gbufferModelView) * R);

            vec3 F0 = computeMaterialF0(vec3(0.85), f0Encoded);
            vec3 F = fresnelSchlickRoughness(max(dot(N, V), 0.0), F0, effRoughness);
            float reflWeight = smoothstep(0.55, 0.05, effRoughness);

            vec3 envFallback = computePhysicalSky(R, sunDir, moonDir, rainStrength, wetness, false, frameTimeCounter) * pow(skyLM, 1.8);
            vec3 reflCol = envFallback;

            RayHit hit = traceScreenSpaceRay(
                viewPos + normalize(mat3(gbufferModelView) * N) * 0.04,
                Rview,
                SSR_STEPS,
                dither,
                depthtex1,
                gbufferProjection,
                gbufferProjectionInverse,
                near, far
            );
            if (hit.hit) {
                reflCol = mix(envFallback, texture2D(colortex0, hit.uv).rgb, hit.edgeFade);
            }

            color = mix(color, reflCol, saturate(max3(F) * reflWeight * 0.78));
        }
    }
#endif

    // =========================================================================
    // 2. Water & Translucent Shading (Refraction, Beer-Lambert, Caustics, SSR)
    // =========================================================================
    bool hasTranslucent = (depth0 < depth1 - 1e-6) || isDHWater;
    if (hasTranslucent) {
        vec4 transAlbedo = texture2D(colortex4, vTexCoord);
        vec4 transNormalData = texture2D(colortex5, vTexCoord);

        if (transAlbedo.a > 0.005) {
            vec3 baseN = octDecode(transNormalData.rg);
            float signedLM = transNormalData.b;
            bool isWater = signedLM > 0.0;
            bool isIce   = signedLM < -400.0;
            float lmMag  = isIce ? (abs(signedLM) - 501.0) : (abs(signedLM) - 1.0);
            vec2 lmUnpacked = unpack2x8(max(lmMag, 0.0));
            float blockLM = lmUnpacked.x;
            float skyLM = lmUnpacked.y;

            vec3 frontView, backView;
#ifdef DISTANT_HORIZONS
            if (isDHWater) {
                frontView = screenToView(vTexCoord, dhDepth0, dhProjectionInverse);
                backView  = screenToView(vTexCoord, dhDepth1, dhProjectionInverse);
            } else {
                frontView = screenToView(vTexCoord, depth0, gbufferProjectionInverse);
                backView  = screenToView(vTexCoord, depth1, gbufferProjectionInverse);
            }
#else
            frontView = screenToView(vTexCoord, depth0, gbufferProjectionInverse);
            backView  = screenToView(vTexCoord, depth1, gbufferProjectionInverse);
#endif

            vec3 frontPlayer = (gbufferModelViewInverse * vec4(frontView, 1.0)).xyz;
            vec3 backPlayer  = (gbufferModelViewInverse * vec4(backView, 1.0)).xyz;
            vec3 frontWorld  = frontPlayer + cameraPosition;
            vec3 backWorld   = backPlayer + cameraPosition;
            vec3 V = normalize(-frontPlayer);

            if (isWater) {
                vec3 waterN = computeWaterNormal(frontWorld, baseN, frameTimeCounter, rainStrength);
                // Ensure normal always faces the camera (handles both top & underside of water)
                if (dot(waterN, V) < 0.0) {
                    waterN = -waterN;
                    baseN = -baseN;
                }
                float NdotV = max(dot(waterN, V), 0.001);

                if (isEyeInWater == 1) {
                    // =========================================================
                    // Underwater looking OUT through water surface (Snell's Window + TIR)
                    // =========================================================
                    vec3 refractedAbove = color;
#ifdef WATER_REFRACTION
                    if (!isDHWater) {
                        vec3 nView = mat3(gbufferModelView) * (waterN - baseN);
                        // Gentle underwater surface refraction (0.014) prevents harsh shoreline silhouette tearing!
                        vec2 refractOffset = nView.xy * 0.014;
                        vec2 refractUV = clamp(vTexCoord + refractOffset, vec2(0.002), vec2(0.998));
                        float refrDepth1 = texture2D(depthtex1, refractUV).r;
                        float validMask = smoothstep(depth0 - 0.0005, depth0 + 0.002, refrDepth1);
                        refractedAbove = mix(color, texture2D(colortex0, refractUV).rgb, validMask);
                    }
#endif
                    // Snell's Law for Water (n1 = 1.333) -> Air (n2 = 1.0)
                    // Critical angle ~48.6 deg -> sin^2(theta_t) = 1.333^2 * (1 - NdotV^2)
                    float sin2ThetaI = max(1.0 - NdotV * NdotV, 0.0);
                    float sin2ThetaT = (1.333 * 1.333) * sin2ThetaI;

                    float tirFactor = 1.0;
                    if (sin2ThetaT < 1.0) {
                        float cosThetaT = sqrt(max(1.0 - sin2ThetaT, 0.0));
                        // Exact dielectric Fresnel for water->air inside Snell's window
                        float rs = (1.333 * NdotV - cosThetaT) / max(1.333 * NdotV + cosThetaT, 1e-4);
                        float rp = (NdotV - 1.333 * cosThetaT) / max(NdotV + 1.333 * cosThetaT, 1e-4);
                        tirFactor = saturate(0.5 * (rs * rs + rp * rp));
                    }

                    // Underwater Total Internal Reflection (SSR of seabed + deep turquoise fallback)
                    vec3 skyAmb = computeSkyAmbient(vec3(0.0, 1.0, 0.0), sunDir, moonDir, rainStrength);
                    vec3 uwRefl = waterScatterColor(lightCol, skyAmb) * 1.35;
#ifdef WATER_SSR
                    if (!isDHWater && tirFactor > 0.08) {
                        vec3 R = reflect(-V, waterN);
                        vec3 Rview = normalize(mat3(gbufferModelView) * R);
                        RayHit hit = traceScreenSpaceRay(
                            frontView + normalize(mat3(gbufferModelView) * waterN) * 0.06,
                            Rview,
                            SSR_STEPS,
                            dither,
                            depthtex1,
                            gbufferProjection,
                            gbufferProjectionInverse,
                            near, far
                        );
                        if (hit.hit) {
                            vec3 hitCol = texture2D(colortex0, hit.uv).rgb;
                            uwRefl = mix(uwRefl, hitCol * vec3(0.55, 0.85, 0.92), hit.edgeFade * 0.85);
                        }
                    }
#endif
                    // Soft transition around critical angle for cinematic clarity
                    color = mix(refractedAbove * vec3(0.86, 0.96, 1.0), uwRefl, smoothstep(0.0, 1.0, tirFactor));
                } else {
                    // =========================================================
                    // Above water looking INTO water surface
                    // =========================================================
                    float waterDepth = (depth1 < 0.99999 || isDHWater) ? length(backPlayer - frontPlayer) : 32.0;

                    // Screen-Space Water Refraction (subtle & crisp, never smears shallow sand!)
                    vec3 refractedColor = color;
#ifdef WATER_REFRACTION
                    if (!isDHWater) {
                        vec3 nView = mat3(gbufferModelView) * (waterN - baseN);
                        vec2 refractOffset = nView.xy * clamp(waterDepth * 0.0045, 0.0, 0.009) / max(length(frontPlayer) * 0.14, 1.0);
                        vec2 refractUV = clamp(vTexCoord + refractOffset, vec2(0.002), vec2(0.998));
                        float refrDepth1 = texture2D(depthtex1, refractUV).r;
                        if (refrDepth1 > depth0) {
                            refractedColor = texture2D(colortex0, refractUV).rgb;
                        }
                    }
#endif

                    // Underwater Sunlight Caustics on submerged seabed (gentle modulation, never blows out bright sand!)
#if defined(WATER_CAUSTICS) && !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)
                    if (!isDHWater && depth1 < 0.99999) {
                        vec4 sClip = shadowProjection * (shadowModelView * vec4(backPlayer + vec3(0.0, 0.08, 0.0), 1.0));
                        vec3 sNDC = sClip.xyz / sClip.w;
                        sNDC.xy /= getShadowDistortFactor(sNDC.xy);
                        sNDC.z *= 0.2;
                        vec3 sUV = sNDC * 0.5 + 0.5;
                        float sunVis = 1.0;
                        if (sUV.x > 0.002 && sUV.x < 0.998 && sUV.y > 0.002 && sUV.y < 0.998 && sUV.z < 0.999) {
                            sunVis = step(sUV.z - 0.0006, texture2D(shadowtex1, sUV.xy).r);
                        }
                        if (sunVis > 0.01) {
                            float caustic = computeWaterCaustics(backWorld, activeLightDir, frameTimeCounter);
                            float depthFade = exp(-waterDepth * 0.16) * smoothstep(0.35, 1.4, waterDepth);
                            float sunStrength = saturate(luminance(lightCol) * 0.12);
                            refractedColor *= (1.0 + caustic * 0.42 * depthFade * sunVis * sunStrength * pow(skyLM, 1.5));
                        }
                    }
#endif

                    // Beer-Lambert Optical Absorption + Volumetric Water Scattering
                    vec3 trans = waterTransmittance(waterDepth);
                    vec3 skyAmb = computeSkyAmbient(vec3(0.0, 1.0, 0.0), sunDir, moonDir, rainStrength);
                    vec3 scatter = waterScatterColor(lightCol, skyAmb) * (0.25 + 0.75 * pow(skyLM, 1.4));
                    vec3 waterBody = refractedColor * trans + scatter * (1.0 - trans);

                    // Delicate shoreline edge foam (tight to the shore, zero noisy beach blotches)
                    float isTopWater = smoothstep(0.5, 0.9, abs(baseN.y));
                    float foamNoise = fbm2D(frontWorld.xz * 3.2 + frameTimeCounter * 0.35, 3);
                    float foam = smoothstep(0.14, 0.01, waterDepth) * smoothstep(0.48, 0.82, foamNoise) * 0.14 * isTopWater;
                    waterBody = mix(waterBody, vec3(0.85, 0.92, 0.98) * (luminance(skyAmb) + luminance(lightCol) * 0.12), foam);

                    // Physical Water Fresnel (IOR 1.333 -> F0 = 0.02) + SSR + Sky Reflection
                    float F = 0.02 + 0.98 * pow5(1.0 - NdotV);
                    // Prevent harsh solid mirror banding on steep vertical waterfall sides
                    F *= mix(0.45, 1.0, isTopWater);

                    vec3 R = reflect(-V, waterN);
                    if (R.y < 0.0) R.y = abs(R.y) * 0.15;
                    vec3 envRefl = computePhysicalSky(R, sunDir, moonDir, rainStrength, wetness, false, frameTimeCounter);

#if defined(VOLUMETRIC_CLOUDS) && !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)
                    // Fast single-plane procedural cloud reflection so lake water reflects bright crisp puffy clouds!
                    if (R.y > 0.015) {
                        float tCloud = (CLOUD_ALTITUDE + 160.0 - frontWorld.y) / max(R.y, 0.015);
                        vec2 cPos = (frontWorld.xz + R.xz * min(tCloud, 24000.0) + vec2(frameTimeCounter * 6.5, frameTimeCounter * 2.8)) * 0.00078;
                        vec2 cWarp = vec2(valueNoise2D(cPos * 0.42 + vec2(3.1, 7.4)), valueNoise2D(cPos * 0.42 + vec2(9.2, 2.7))) - 0.5;
                        float cCov = fbm2D(cPos * 0.58 + cWarp * 0.85, 3);
                        float cMask = smoothstep(1.0 - CLOUD_COVERAGE * 0.88, 1.0 - CLOUD_COVERAGE * 0.88 + 0.24, cCov) * smoothstep(0.015, 0.10, R.y);
                        vec3 cCol = (lightCol * 0.58 + skyAmb * 1.25) * mix(1.0, 0.45, rainStrength);
                        envRefl = mix(envRefl, cCol, cMask * 0.92);
                    }
#endif
                    envRefl *= pow(skyLM, 1.5);
                    vec3 reflColor = envRefl;

#ifdef WATER_SSR
                    if (!isDHWater) {
                        vec3 Rview = normalize(mat3(gbufferModelView) * R);
                        RayHit hit = traceScreenSpaceRay(
                            frontView + normalize(mat3(gbufferModelView) * waterN) * 0.06,
                            Rview,
                            SSR_STEPS,
                            dither,
                            depthtex1,
                            gbufferProjection,
                            gbufferProjectionInverse,
                            near, far
                        );
                        if (hit.hit) {
                            // Reject false SSR hits on submerged underwater blocks below the water surface!
                            float hitDepth = texture2D(depthtex1, hit.uv).r;
                            vec3 hitView = screenToView(hit.uv, hitDepth, gbufferProjectionInverse);
                            float hitPlayerY = (gbufferModelViewInverse * vec4(hitView, 1.0)).y;
                            if (hitPlayerY >= frontPlayer.y - 0.12) {
                                reflColor = mix(envRefl, texture2D(colortex0, hit.uv).rgb, hit.edgeFade);
                            }
                        }
                    }
#endif

                    // Sun / Moon GGX Specular Glint on Water Ripples (razor-sharp sparkling glints, properly shadowed!)
                    float waterSunVis = 1.0;
#if !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)
                    if (!isDHWater) {
                        vec4 wsClip = shadowProjection * (shadowModelView * vec4(frontPlayer + vec3(0.0, 0.06, 0.0), 1.0));
                        vec3 wsNDC = wsClip.xyz / wsClip.w;
                        wsNDC.xy /= getShadowDistortFactor(wsNDC.xy);
                        wsNDC.z *= 0.2;
                        vec3 wsUV = wsNDC * 0.5 + 0.5;
                        if (wsUV.x > 0.002 && wsUV.x < 0.998 && wsUV.y > 0.002 && wsUV.y < 0.998 && wsUV.z < 0.999) {
                            waterSunVis = step(wsUV.z - 0.0005, texture2D(shadowtex1, wsUV.xy).r);
                        }
                    }
#endif
                    vec3 H = normalize(V + activeLightDir);
                    float NdotH = max(dot(waterN, H), 0.0);
                    float NdotL = max(dot(waterN, activeLightDir), 0.0);
                    // Tight alpha (0.009) creates crisp photographic sun sparkles instead of a blurry white stripe!
                    float D = distributionGGX(NdotH, 0.009);
                    float G = geometrySmithGGX(NdotV, NdotL, 0.009);
                    vec3 sunSpec = lightCol * D * G * F * NdotL * 0.42 * pow(skyLM, 2.0) * waterSunVis;

                    color = mix(waterBody, reflColor, saturate(F * 0.95)) + sunSpec;
                }
            } else if (isIce) {
                // =============================================================
                // Solid Crystalline Mirror Ice (frosted interior + glossy mirror SSR on top!)
                // =============================================================
                vec3 iceAlbedo = srgbToLinear(transAlbedo.rgb);
                // Ensure normal faces camera
                vec3 iceN = (dot(baseN, V) < 0.0) ? -baseN : baseN;

                // Subtle frosted surface micro-variation
                float micro = (valueNoise2D(frontWorld.xz * 4.5 + frontWorld.y * 2.1) - 0.5) * 0.025;
                iceN = normalize(iceN + vec3(micro, 0.0, -micro));

                vec3 skyAmb = computeSkyAmbient(iceN, sunDir, moonDir, rainStrength);
                float NdotL = max(dot(iceN, activeLightDir), 0.0);
                float NdotV = max(dot(iceN, V), 0.001);

                // Full PCSS / Vogel PCF soft shadows on ice (matches terrain soft shadows seamlessly!)
                vec3 iceShadow = vec3(1.0);
#if !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)
                iceShadow = evaluateShadows(
                    frontPlayer, baseN, activeLightDir, dither,
                    shadowtex0, shadowtex1, shadowcolor0,
                    shadowModelView, shadowProjection, float(shadowMapResolution)
                );
#endif
                float iceSunVis = luminance(iceShadow);

                // Solid frosted ice diffuse + balanced neutral-cool ambient in shadow (no harsh cobalt-blue shadow!)
                vec3 iceAmb = mix(vec3(luminance(skyAmb)), skyAmb, 0.55) * 1.15;
                vec3 litIce = iceAlbedo * (
                    iceAmb * pow(skyLM, 1.4) +
                    blackbodyColor(BLOCKLIGHT_TEMP) * pow(blockLM, 2.4) * 1.4 +
                    lightCol * (NdotL * 0.85 + 0.15) * INV_PI * iceShadow
                );

                // Subtle frosted depth transmission (~22% only, so sides look solid & icy, never hollow glass!)
                float iceDepth = (depth1 < 0.99999) ? length(backPlayer - frontPlayer) : 4.0;
                vec3 iceTransmit = color * exp(-vec3(0.75, 0.28, 0.12) * max(iceDepth, 0.2)) * iceAlbedo * 1.15;
                vec3 iceBody = mix(litIce, iceTransmit, 0.22);

                // Mirror-like Reflection on Ice (strongest on horizontal top ice surfaces!)
                float isTopIce = smoothstep(0.5, 0.9, abs(baseN.y));
                float F = mix(0.08, 0.26, isTopIce) + mix(0.92, 0.74, isTopIce) * pow5(1.0 - NdotV);

                vec3 R = reflect(-V, iceN);
                vec3 envRefl = computePhysicalSky(R, sunDir, moonDir, rainStrength, wetness, false, frameTimeCounter);
#if defined(VOLUMETRIC_CLOUDS) && !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)
                if (R.y > 0.015) {
                    float tCloud = (CLOUD_ALTITUDE + 160.0 - frontWorld.y) / max(R.y, 0.015);
                    vec2 cPos = (frontWorld.xz + R.xz * min(tCloud, 24000.0) + vec2(frameTimeCounter * 6.5, frameTimeCounter * 2.8)) * 0.00078;
                    vec2 cWarp = vec2(valueNoise2D(cPos * 0.42 + vec2(3.1, 7.4)), valueNoise2D(cPos * 0.42 + vec2(9.2, 2.7))) - 0.5;
                    float cCov = fbm2D(cPos * 0.58 + cWarp * 0.85, 3);
                    float cMask = smoothstep(1.0 - CLOUD_COVERAGE * 0.88, 1.0 - CLOUD_COVERAGE * 0.88 + 0.24, cCov) * smoothstep(0.015, 0.10, R.y);
                    vec3 cCol = (lightCol * 0.58 + skyAmb * 1.25) * mix(1.0, 0.45, rainStrength);
                    envRefl = mix(envRefl, cCol, cMask * 0.90);
                }
#endif
                envRefl *= pow(skyLM, 1.5);
                vec3 reflCol = envRefl;

#ifdef SSR_ENABLED
                vec3 Rview = normalize(mat3(gbufferModelView) * R);
                RayHit hit = traceScreenSpaceRay(
                    frontView + normalize(mat3(gbufferModelView) * iceN) * 0.05,
                    Rview,
                    SSR_STEPS,
                    dither,
                    depthtex1,
                    gbufferProjection,
                    gbufferProjectionInverse,
                    near, far
                );
                if (hit.hit) {
                    reflCol = mix(envRefl, texture2D(colortex0, hit.uv).rgb, hit.edgeFade);
                }
#endif

                // Crisp mirror sun/moon specular glint on ice
                vec3 H = normalize(V + activeLightDir);
                float NdotH = max(dot(iceN, H), 0.0);
                float D = distributionGGX(NdotH, 0.014);
                float G = geometrySmithGGX(NdotV, NdotL, 0.014);
                vec3 iceSpec = lightCol * D * G * F * NdotL * 0.55 * pow(skyLM, 1.8) * iceSunVis;

                color = mix(iceBody, reflCol, saturate(F * mix(0.45, 0.85, isTopIce))) + iceSpec;
            } else {
                // Stained Glass, Translucent Blocks & Weather
                vec3 glassAlbedo = srgbToLinear(transAlbedo.rgb);
                float alpha = transAlbedo.a;
                vec3 skyAmb = computeSkyAmbient(baseN, sunDir, moonDir, rainStrength);
                vec3 litGlass = glassAlbedo * (skyAmb * pow(skyLM, 1.5) + blackbodyColor(BLOCKLIGHT_TEMP) * pow(blockLM, 2.5) * 1.5 + lightCol * max(dot(baseN, activeLightDir), 0.0) * 0.45);

                float NdotV = max(dot(baseN, V), 0.001);
                float F = 0.04 + 0.96 * pow5(1.0 - NdotV);
                vec3 R = reflect(-V, baseN);
                vec3 envRefl = computePhysicalSky(R, sunDir, moonDir, rainStrength, wetness, false, frameTimeCounter) * pow(skyLM, 1.5);

                // Tinted transmission + Fresnel reflection
                vec3 transmitted = color * mix(vec3(1.0), glassAlbedo * 1.35, alpha);
                color = mix(transmitted, litGlass, alpha * 0.55) + envRefl * F * 0.65;
            }
        }
    }

    outHDR = vec4(max(color, vec3(0.0)), 1.0);
}
