// =============================================================================
// Antigravity Shaderpack - Organic Procedural Water Waves, Absorption & Caustics
// =============================================================================

#ifndef ANTIGRAVITY_WATER_GLSL
#define ANTIGRAVITY_WATER_GLSL

// Smooth 2D Voronoi cell edge distance (for organic interconnected caustic webs)
float voronoiCausticLayer(vec2 p, float time) {
    vec2 n = floor(p);
    vec2 f = fract(p);

    float minDist1 = 8.0;
    float minDist2 = 8.0;

    for (int j = -1; j <= 1; j++) {
        for (int i = -1; i <= 1; i++) {
            vec2 g = vec2(float(i), float(j));
            vec2 rnd = hash22(n + g);
            // Smooth orbital motion of cell points so webs flow organically
            vec2 o = 0.5 + 0.42 * sin(time * 0.95 + TAU * rnd);
            vec2 r = g + o - f;
            float d = dot(r, r);
            if (d < minDist1) {
                minDist2 = minDist1;
                minDist1 = d;
            } else if (d < minDist2) {
                minDist2 = d;
            }
        }
    }

    // Distance to nearest cell ridge (bright thin filaments where F2 - F1 -> 0)
    float edge = sqrt(minDist2) - sqrt(minDist1);
    return exp(-edge * 7.5);
}

// Anisotropic wind-driven layered lake/river wave height field (natural parallel swells!)
float waterWaveHeight(vec2 pos, float time) {
    float t = time * WIND_SPEED;
    float h = 0.0;

    // 5 elongated wave octaves + crisp capillary ripples for sparkling liquid reflections
    const vec2 dirs[5] = vec2[5](
        vec2( 0.866,  0.500), //  30 deg (main wind)
        vec2( 0.940,  0.342), //  20 deg
        vec2( 0.766,  0.643), //  40 deg
        vec2( 0.920,  0.391), //  23 deg
        vec2( 0.799,  0.602)  //  37 deg
    );
    const float freqs[5]  = float[5](0.62, 1.15, 2.05, 3.60, 6.20);
    const float amps[5]   = float[5](0.40, 0.28, 0.18, 0.11, 0.06);
    const float speeds[5] = float[5](0.85, 1.15, 1.50, 1.95, 2.50);

    for (int i = 0; i < 5; i++) {
        vec2 d = dirs[i];
        vec2 perp = vec2(-d.y, d.x);
        // Elongate crests 2.8x across the wind for authentic shimmering lake/river ripples
        vec2 uv = vec2(dot(pos, d) * freqs[i] - t * speeds[i], dot(pos, perp) * freqs[i] * 0.36);
        float n = valueNoise2D(uv + float(i) * 13.7);
        float swell = sin(uv.x * 2.4 + n * 2.6) * 0.5 + 0.5;
        h += mix(n, swell, 0.52) * amps[i];
    }

    return h * WATER_WAVE_STRENGTH;
}

// Analytical finite-difference water surface normal in world space
vec3 computeWaterNormal(vec3 worldPos, vec3 baseNormal, float time, float rainStrength) {
    float eps = 0.06;
    float isHorizontal = saturate(abs(baseNormal.y));

    if (isHorizontal > 0.5) {
        float hC = waterWaveHeight(worldPos.xz, time);
        float hX = waterWaveHeight(worldPos.xz + vec2(eps, 0.0), time);
        float hZ = waterWaveHeight(worldPos.xz + vec2(0.0, eps), time);

        vec2 grad = vec2(hX - hC, hZ - hC) / eps;

        // Raindrop concentric ripples on top water surface during rain
        if (rainStrength > 0.01 && baseNormal.y > 0.0) {
            vec2 cell = floor(worldPos.xz * 2.2);
            vec2 f = fract(worldPos.xz * 2.2) - 0.5;
            float rnd = hash12(cell);
            float phase = fract(time * 1.6 + rnd);
            float dist = length(f);
            float ripple = sin((dist - phase * 0.45) * 42.0) * exp(-dist * 7.0) * (1.0 - phase);
            grad += normalize(f + 1e-4) * ripple * 0.16 * rainStrength;
        }

        float ySign = baseNormal.y >= 0.0 ? 1.0 : -1.0;
        // Crisp liquid wave slope (0.18) breaks sky & cloud reflections into natural shimmering ribbons
        vec3 waveN = normalize(vec3(-grad.x * 0.18, ySign, -grad.y * 0.18));
        return normalize(mix(baseNormal, waveN, isHorizontal));
    } else {
        // Vertical flowing water / waterfall ripples
        vec2 flowUV = vec2(worldPos.x + worldPos.z, worldPos.y * 0.8 + time * 1.8 * WIND_SPEED);
        float hC = waterWaveHeight(flowUV * 1.2, time * 0.4);
        float hU = waterWaveHeight(flowUV * 1.2 + vec2(eps, 0.0), time * 0.4);
        float hV = waterWaveHeight(flowUV * 1.2 + vec2(0.0, eps), time * 0.4);
        vec2 grad = vec2(hU - hC, hV - hC) / eps;
        vec3 tangent = normalize(cross(vec3(0.0, 1.0, 0.0), baseNormal));
        vec3 bitangent = vec3(0.0, 1.0, 0.0);
        return normalize(baseNormal + tangent * grad.x * 0.06 + bitangent * grad.y * 0.06);
    }
}

// Beer-Lambert physically-based water optical absorption & underwater in-scattering
vec3 waterTransmittance(float waterDepth) {
    // Crystal-clear natural shallows (warm sand shows through cleanly!) transitioning to deep ocean blue
    vec3 absorption = vec3(0.30, 0.11, 0.065) / max(WATER_CLARITY, 0.25);
    return exp(-absorption * max(waterDepth, 0.0));
}

vec3 waterScatterColor(vec3 sunColor, vec3 skyAmb) {
    // Deep rich sapphire-teal scatter (never bright neon cyan in shallow water)
    return vec3(0.004, 0.032, 0.062) * (luminance(sunColor) * 0.10 + luminance(skyAmb) * 0.65 + 0.03);
}

// Organic dual-layer domain-warped Voronoi sunlight caustics
float computeWaterCaustics(vec3 worldPos, vec3 lightDir, float time) {
#ifndef WATER_CAUSTICS
    return 0.0;
#endif
    vec2 proj = worldPos.xz - worldPos.y * (lightDir.xz / max(lightDir.y, 0.28));
    float t = time * WIND_SPEED * 0.85;

    // Organic domain warp so filaments bend like real refracted sunlight
    vec2 warp = vec2(
        fbm2D(proj * 0.35 + vec2(t * 0.15, -t * 0.11), 2),
        fbm2D(proj * 0.35 + vec2(-t * 0.12, t * 0.16) + 7.4, 2)
    ) - 0.5;
    vec2 warped = proj + warp * 0.85;

    const mat2 rotA = mat2(0.9205, -0.3907, 0.3907, 0.9205); // 23 deg
    const mat2 rotB = mat2(0.6293,  0.7771,-0.7771, 0.6293); // -51 deg

    float layer1 = voronoiCausticLayer(rotA * warped * 0.82 + vec2(t * 0.24, t * 0.12), t);
    float layer2 = voronoiCausticLayer(rotB * warped * 1.18 - vec2(t * 0.19, -t * 0.22), t * 1.15);

    // Combine intersecting bright web filaments naturally
    float caustic = (layer1 * 0.65 + layer2 * 0.55) + (layer1 * layer2) * 1.1;
    return saturate(caustic * 0.85);
}

#endif
