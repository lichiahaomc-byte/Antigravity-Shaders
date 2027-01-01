// =============================================================================
// Antigravity Shaderpack - Sculpted Cotton-Ball 3D Worley Volumetric Clouds
// High Optical Extinction + Bump-to-Bump 3D Self-Shadowing + Crisp Cauliflower Puffs
// =============================================================================

#ifndef ANTIGRAVITY_CLOUDS_GLSL
#define ANTIGRAVITY_CLOUDS_GLSL

#if !defined(DIMENSION_NETHER) && !defined(DIMENSION_END)

float remap(float val, float origMin, float origMax, float newMin, float newMax) {
    return newMin + (val - origMin) * (newMax - newMin) / max(origMax - origMin, 1e-5);
}

// True 3D Worley Cellular Noise (strictly C0-continuous within 3x3x3 neighborhood -> zero cell seam artifacts!)
float worley3D(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    float minDistSq = 4.0;

    for (int z = -1; z <= 1; z++) {
        for (int y = -1; y <= 1; y++) {
            for (int x = -1; x <= 1; x++) {
                vec3 neighbor = vec3(float(x), float(y), float(z));
                vec3 rnd = hash33(i + neighbor);
                vec3 diff = neighbor + (0.22 + 0.56 * rnd) - f;
                float dSq = dot(diff, diff);
                minDistSq = min(minDistSq, dSq);
            }
        }
    }
    return saturate(1.0 - sqrt(minDistSq));
}

// High-detail sculpted 3D cumulus density field
// detailLevel: 0 = macro shape only (far shadow), 1 = medium puffs (near shadow), 2 = full crisp micro-bumps (primary ray)
float sampleCumulusDensity(vec3 p, float heightFrac, float coverage, float time, int detailLevel) {
    vec3 wind = vec3(time * 6.5, 0.0, time * 2.8);
    vec3 pos = (p + wind) * 0.00078;

    // Large organic cumulus weather clusters
    vec2 warp = vec2(
        valueNoise2D(pos.xz * 0.42 + vec2(3.1, 7.4)),
        valueNoise2D(pos.xz * 0.42 + vec2(9.2, 2.7))
    ) - 0.5;
    float weather = fbm2D(pos.xz * 0.58 + warp * 0.85, 4);

    float covEff = clamp(coverage, 0.15, 0.92);
    float baseShape = smoothstep(1.0 - covEff * 0.88, 1.0 - covEff * 0.88 + 0.30, weather);
    if (baseShape <= 0.001) return 0.0;

    // Macro 3D spherical Worley lobes form rounded cotton-ball clusters
    float macroWorley = worley3D(pos * vec3(2.4, 2.2, 2.4) + vec3(0.0, -time * 0.008, 0.0));
    float macroPerlin = fbm3D(pos * 1.6, 2);
    float baseCloud = remap(macroPerlin * 0.40 + macroWorley * 0.60, 0.22, 0.92, 0.0, 1.0);

    // Organic undulating billowy cloud underside (eliminates flat horizontal pancake bottoms!)
    float bottomWarp = 0.06 + 0.24 * (1.0 - macroWorley * 0.65 - baseShape * 0.35);
    float bottomRound = smoothstep(bottomWarp, bottomWarp + 0.22, heightFrac);
    float topRound    = smoothstep(1.0, 0.22 + 0.44 * baseShape, heightFrac);
    float heightProfile = bottomRound * topRound;

    float d = saturate(baseShape * heightProfile * (0.30 + 1.05 * baseCloud));
    if (d <= 0.001) return 0.0;

    // Medium cauliflower puff sculpting (USED BY BOTH PRIMARY & NEAR SHADOW RAYS -> real bump-to-bump 3D self-shadowing!)
    if (detailLevel >= 1) {
        float medWorley = worley3D(pos * vec3(5.6, 5.8, 5.6) + vec3(time * 0.015, 0.0, -time * 0.012));
        float erosion1 = (1.0 - medWorley) * mix(0.28, 0.56, heightFrac);
        d = saturate(remap(d, erosion1 * 0.62, 1.0, 0.0, 1.0));
    }

    // Crisp micro-cotton surface detail on primary ray
    if (detailLevel >= 2 && d > 0.001) {
        float fineTurb = fbm3D(pos * vec3(13.5, 14.0, 13.5) - vec3(time * 0.025, 0.0, time * 0.018), 3);
        float erosion2 = (1.0 - fineTurb) * 0.28;
        d = saturate(remap(d, erosion2 * 0.55, 1.0, 0.0, 1.0));
    }

    // Crisp cotton-ball density ramp (sharpens soft foggy edges into solid sculpted cumulus!)
    return smoothstep(0.0, 0.42, d);
}

// High-altitude soft airy cirrus veils
vec4 evaluateCirrusLayer(vec3 ro, vec3 rd, vec3 lightDir, vec3 lightCol, vec3 ambCol, float rainStrength, float time) {
#ifndef CIRRUS_CLOUDS
    return vec4(0.0, 0.0, 0.0, 1.0);
#endif
    if (rd.y < 0.03) return vec4(0.0, 0.0, 0.0, 1.0);

    float cirrusAlt = CLOUD_ALTITUDE + 3100.0;
    float t = (cirrusAlt - ro.y) / max(rd.y, 0.03);
    if (t < 0.0 || t > 180000.0) return vec4(0.0, 0.0, 0.0, 1.0);

    vec2 p = (ro.xz + rd.xz * t) * 0.00022 + vec2(time * 0.0025, time * 0.0010);
    vec2 gentleWarp = vec2(valueNoise2D(p * 1.1), valueNoise2D(p * 1.1 + 13.7)) - 0.5;
    const mat2 rotC = mat2(0.866, -0.5, 0.5, 0.866);
    vec2 uv = (rotC * (p + gentleWarp * 0.30)) * vec2(2.4, 1.0);

    float wisps = fbm2D(uv, 4);
    float mask  = fbm2D(p * 0.65 + 4.2, 3);

    float density = smoothstep(0.50 - rainStrength * 0.12, 0.90, wisps) * smoothstep(0.40, 0.78, mask);
    float horizonFade = smoothstep(0.03, 0.20, rd.y);
    float dayVis = mix(0.20, 1.0, smoothstep(-0.08, 0.18, lightDir.y));
    density *= horizonFade * 0.16 * dayVis;
    if (density <= 0.001) return vec4(0.0, 0.0, 0.0, 1.0);

    float cosTheta = dot(rd, lightDir);
    float phase = mix(henyeyGreensteinPhase(cosTheta, 0.65), henyeyGreensteinPhase(cosTheta, -0.2), 0.25);
    vec3 col = lightCol * (0.40 + phase * 1.7) + ambCol * 0.65;
    float trans = exp(-density * 1.1);
    return vec4(col * (1.0 - trans), trans);
}

// Spherical-shell volumetric cloud raymarcher
vec4 renderVolumetricClouds(
    vec3 cameraPos,
    vec3 viewDir,
    vec3 sunDir,
    vec3 moonDir,
    float rainStrength,
    float time,
    float dither
) {
#ifndef VOLUMETRIC_CLOUDS
    return vec4(0.0, 0.0, 0.0, 1.0);
#endif
    if (viewDir.y < 0.005) return vec4(0.0, 0.0, 0.0, 1.0);

    bool isDay = sunDir.y > -0.05;
    vec3 lightDir = isDay ? sunDir : moonDir;
    vec3 lightCol = isDay ? getSunColor(sunDir, rainStrength) : getMoonColor(moonDir, rainStrength) * 3.2;
    vec3 ambCol   = computeSkyAmbient(vec3(0.0, 1.0, 0.0), sunDir, moonDir, rainStrength);

    // Float32-safe curved cloud slab (uses parabolic horizon curvature r^2/(2R) -> ZERO float32 cancellation / right-angle cuts!)
    const float INV_2R = 1.0 / 1200000.0;
    float cloudBase = CLOUD_ALTITUDE;
    float cloudThickness = 540.0 + rainStrength * 160.0;
    float cloudTop = cloudBase + cloudThickness;

    float vy = max(viewDir.y, 0.018);
    float tMin = (cloudBase - cameraPos.y) / vy;
    float tMax = (cloudTop  - cameraPos.y) / vy;
    if (cameraPos.y > cloudBase && cameraPos.y < cloudTop) {
        tMin = 0.0;
    } else if (cameraPos.y >= cloudTop) {
        return vec4(0.0, 0.0, 0.0, 1.0);
    }

    tMin = max(tMin, 0.0);
    tMax = min(tMax, 24000.0);
    if (tMax <= tMin) return vec4(0.0, 0.0, 0.0, 1.0);

#if CLOUD_QUALITY == 0
    const int STEPS = 16;
    const int PRIMARY_DETAIL = 1;
#elif CLOUD_QUALITY == 1
    const int STEPS = 24;
    const int PRIMARY_DETAIL = 2;
#elif CLOUD_QUALITY == 2
    const int STEPS = 36;
    const int PRIMARY_DETAIL = 2;
#else
    const int STEPS = 48;
    const int PRIMARY_DETAIL = 2;
#endif

    float stepLen = (tMax - tMin) / float(STEPS);
    float coverage = mix(CLOUD_COVERAGE, 0.86, rainStrength);

    // Dual-lobe phase: crisp sunlit silver lining + soft warm back-scatter
    float cosTheta = dot(viewDir, lightDir);
    float phaseSilver = henyeyGreensteinPhase(cosTheta, 0.78);
    float phaseFwd    = henyeyGreensteinPhase(cosTheta, 0.35);
    float phaseBack   = henyeyGreensteinPhase(cosTheta, -0.25);
    float phase       = phaseSilver * 0.35 + phaseFwd * 0.40 + phaseBack * 0.25;

    vec3 accumLight = vec3(0.0);
    float transmittance = 1.0;

    float t = tMin + stepLen * dither;
    for (int i = 0; i < STEPS; i++) {
        if (transmittance < 0.008) break;

        vec3 pRel = viewDir * t;
        vec3 pWorld = cameraPos + pRel;
        // Exact float32-safe altitude above curved Earth surface
        float horizDistSq = dot(pRel.xz, pRel.xz);
        float curvedAlt = pWorld.y + horizDistSq * INV_2R;
        float hFrac = (curvedAlt - cloudBase) / cloudThickness;

        if (hFrac >= 0.0 && hFrac <= 1.0) {
            float density = sampleCumulusDensity(pWorld, hFrac, coverage, time, PRIMARY_DETAIL);

            if (density > 0.002) {
                // 4-step exponential light march using detailLevel=1 on near steps -> real 3D bump-to-bump self-shadowing!
                float lightOD = 0.0;
                float lDist = 28.0;
                for (int j = 0; j < 4; j++) {
                    vec3 lpRel = pRel + lightDir * lDist;
                    vec3 lpWorld = cameraPos + lpRel;
                    float lAlt = lpWorld.y + dot(lpRel.xz, lpRel.xz) * INV_2R;
                    float lh = (lAlt - cloudBase) / cloudThickness;
                    if (lh >= 0.0 && lh <= 1.0) {
                        int sDetail = (j < 2) ? 1 : 0;
                        lightOD += sampleCumulusDensity(lpWorld, lh, coverage, time, sDetail) * lDist * 0.032;
                    }
                    lDist *= 2.15;
                }

                // Multi-octave Beer-Lambert multiple scattering (bright creamy sunlit puffs + deep sculpted shaded bellies!)
                float beer1 = exp(-lightOD * 1.45);
                float beer2 = exp(-lightOD * 0.32) * 0.38;
                float beer3 = exp(-lightOD * 0.08) * 0.14;
                float directAtten = max(beer1, max(beer2, beer3));
                float powder = 1.0 - exp(-density * 2.8) * 0.52;

                vec3 directScatter = lightCol * directAtten * powder * (0.42 + phase * 3.4);
                // Rich cool-sky ambient in shadowed cloud undersides, bright on cloud tops
                vec3 ambScatter    = ambCol * mix(0.24, 1.35, pow(hFrac, 0.75)) * (0.50 + 0.50 * exp(-lightOD * 0.45));
                vec3 scatter       = (directScatter + ambScatter) * mix(1.0, 0.48, rainStrength);

                // High optical extinction (0.078) gives solid, crisp, sculptural cotton-ball clouds!
                float sigmaT = density * 0.078;
                float stepTrans = exp(-sigmaT * stepLen);
                accumLight += transmittance * scatter * (1.0 - stepTrans);
                transmittance *= stepTrans;
            }
        }
        t += stepLen;
    }

    // Smooth aerial perspective fade toward distant horizon
    float distFade = exp(-tMin * 0.000042);
    float horizonMask = smoothstep(0.008, 0.08, viewDir.y);
    float fade = distFade * horizonMask;
    accumLight *= fade;
    transmittance = mix(1.0, transmittance, fade);

    // Composite high-altitude cirrus behind cumulus
    vec4 cirrus = evaluateCirrusLayer(cameraPos, viewDir, lightDir, lightCol, ambCol, rainStrength, time);
    accumLight += transmittance * cirrus.rgb;
    transmittance *= cirrus.a;

    return vec4(accumLight, transmittance);
}

#endif
#endif
