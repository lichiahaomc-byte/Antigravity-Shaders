
#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/tonemap.glsl"

uniform sampler2D colortex0; // TAA HDR Scene
uniform sampler2D colortex3; // Persistent TAA History (alpha = lens wetness state)
uniform sampler2D colortex5; // Multi-scale Bloom
uniform sampler2D depthtex0;

uniform mat4 gbufferProjection;
uniform mat4 gbufferModelViewInverse;
uniform vec3 sunPosition;
uniform ivec2 eyeBrightnessSmooth;
uniform float centerDepthSmooth;
uniform float rainStrength;
uniform float near;
uniform float far;
uniform float viewWidth;
uniform float viewHeight;
uniform float frameTimeCounter;
uniform int frameCounter;
uniform int isEyeInWater;

in vec2 vTexCoord;

layout(location = 0) out vec4 fragColor;

// Subtle cinematic sun lens flare (ghosts + anamorphic streak, depth-occluded)
vec3 computeLensFlare(vec2 uv) {
#if !defined(LENS_FLARE) || defined(DIMENSION_NETHER) || defined(DIMENSION_END)
    return vec3(0.0);
#endif
    vec4 sunClip = gbufferProjection * vec4(sunPosition, 1.0);
    if (sunClip.w <= 0.0) return vec3(0.0);

    vec2 sunUV = (sunClip.xy / sunClip.w) * 0.5 + 0.5;
    if (sunUV.x < -0.25 || sunUV.x > 1.25 || sunUV.y < -0.25 || sunUV.y > 1.25) return vec3(0.0);

    // Check if sun disc is unoccluded by terrain
    vec2 clampedSunUV = saturate(sunUV);
    float sunDepth = texture2D(depthtex0, clampedSunUV).r;
    if (sunDepth < 0.9999) return vec3(0.0);

    vec3 sunDirWorld = normalize(mat3(gbufferModelViewInverse) * normalize(sunPosition));
    float vis = smoothstep(-0.02, 0.12, sunDirWorld.y) * (1.0 - rainStrength * 0.9);
    if (vis <= 0.001) return vec3(0.0);

    float aspect = viewWidth / viewHeight;
    vec2 delta = (uv - sunUV) * vec2(aspect, 1.0);
    vec2 axis  = (vec2(0.5) - sunUV);

    // Anamorphic horizontal streak
    float streak = exp(-abs(delta.y) * 32.0) * exp(-abs(delta.x) * 3.8) * 0.16;

    // 3 optical lens ghosts along screen axis
    vec3 flare = vec3(1.0, 0.85, 0.65) * streak;
    float offsets[3] = float[3](0.45, 0.95, 1.45);
    vec3  tints[3]   = vec3[3](vec3(0.95, 0.65, 0.35), vec3(0.45, 0.78, 1.0), vec3(0.85, 0.45, 0.95));
    float sizes[3]   = float[3](0.06, 0.11, 0.075);

    for (int i = 0; i < 3; i++) {
        vec2 ghostPos = sunUV + axis * offsets[i];
        float d = length((uv - ghostPos) * vec2(aspect, 1.0));
        float g = smoothstep(sizes[i], 0.0, d);
        flare += tints[i] * g * g * 0.07;
    }

    return flare * vis;
}

// Optional Bokeh Depth of Field using centerDepthSmooth
vec3 sampleColorWithDoF(vec2 uv) {
#ifndef DOF_ENABLED
    return texture2D(colortex0, uv).rgb;
#endif
    float d = texture2D(depthtex0, uv).r;
    if (d < 0.56) return texture2D(colortex0, uv).rgb; // Keep hand sharp

    float linZ = linearizeDepth(d, near, far);
    float focusZ = linearizeDepth(centerDepthSmooth, near, far);
    float coc = clamp(abs(linZ - focusZ) / max(focusZ, 1.5), 0.0, 1.0) * DOF_STRENGTH * 0.012;
    if (coc < 0.0005) return texture2D(colortex0, uv).rgb;

    vec2 aspectScale = vec2(viewHeight / viewWidth, 1.0);
    vec3 accum = texture2D(colortex0, uv).rgb;
    float wSum = 1.0;

    for (int i = 0; i < 12; i++) {
        float angle = float(i) * (TAU / 12.0);
        float r = (0.45 + 0.55 * fract(float(i) * 0.618)) * coc;
        vec2 suv = clamp(uv + vec2(cos(angle), sin(angle)) * r * aspectScale, vec2(0.001), vec2(0.999));
        accum += texture2D(colortex0, suv).rgb;
        wSum += 1.0;
    }
    return accum / wSum;
}

// Refined, natural translucent water droplets with tapered sliding trails & micro-beads
// Returns vec4(refractNormal.xy, dropletMask, subtleGlint)
vec4 computeLensDropLayer(vec2 uv, float time, float scale, float wetness, float seed) {
    vec2 aspect = vec2(viewWidth / viewHeight, 1.0);
    vec2 p = uv * aspect * scale;
    vec2 grid = vec2(1.0, 2.0);
    vec2 st = p * grid;
    // Smooth downward gravity slide
    st.y += time * 0.42;

    vec2 cellId = floor(st);
    vec2 f = fract(st) - 0.5;
    vec2 rnd = hash22(cellId + vec2(seed * 17.3, 9.1));

    // Sparse natural distribution
    if (rnd.x < 0.68) return vec4(0.0);

    float rndSub = fract(rnd.x * 13.7);
    // Gentle organic meandering path (shared by BOTH droplet and its trail!)
    float wiggle = sin(p.y * 2.8 + rnd.y * TAU) * 0.10 + sin(p.y * 6.2 + rnd.x * TAU) * 0.03;
    float pathX = (rndSub - 0.5) * 0.50 + wiggle;

    float slidePhase = fract(time * (0.18 + 0.12 * rnd.y) + rnd.y);
    float dropY = 0.34 - slidePhase * 0.68;

    vec2 d = (f - vec2(pathX, dropY)) / grid;
    float gravityBulge = 1.0 + clamp(d.y * 3.0, -0.15, 0.25);
    vec2 tearD = vec2(d.x * gravityBulge, d.y * 0.78);
    float dist = length(tearD);

    // Refined smaller natural droplet size (fixed monotonic bounds, wetness scales softly)
    float dropRadius = mix(0.036, 0.064, rnd.y) * (0.55 + 0.45 * wetness);
    float mainDrop = smoothstep(dropRadius, dropRadius * 0.55, dist);
    float domeZ = sqrt(max(1.0 - sqr(dist / max(dropRadius, 1e-4)), 0.0));

    // Tapered wet trail left behind (above) the sliding droplet
    float trailLen = 0.34;
    float dyAbove = f.y - dropY; // > 0 above the droplet
    float trailSpan = smoothstep(0.0, 0.03, dyAbove) * smoothstep(trailLen, 0.03, dyAbove);
    float trailTaper = mix(0.46, 0.14, saturate(dyAbove / trailLen));
    float trailWidth = dropRadius * trailTaper;
    float trailDistX = abs(f.x - pathX) / grid.x;
    float trailStreak = smoothstep(trailWidth, trailWidth * 0.15, trailDistX) * trailSpan * 0.42;

    // Tiny residual micro-beads left along the wet trail behind the droplet
    float beadGridY = fract(f.y * 10.0 + rnd.x * 7.0) - 0.5;
    vec2 beadD = vec2((f.x - pathX) / grid.x, beadGridY * 0.10 / grid.y);
    float beadRad = dropRadius * 0.38;
    float trailBeads = smoothstep(beadRad, beadRad * 0.25, length(beadD)) * trailSpan * 0.55;

    float cellFade = smoothstep(0.46, 0.26, abs(dropY));
    float wetFade  = smoothstep(0.0, 0.28, wetness);

    float dropMask  = mainDrop * cellFade * wetFade;
    float trailMask = saturate(trailStreak + trailBeads) * cellFade * wetFade;

    // Clean, subtle convex refraction for drop + gentle side-refraction along trail
    vec2 dropNorm  = (tearD / max(dropRadius, 1e-4)) * dropMask;
    vec2 trailNorm = vec2(clamp((f.x - pathX) / max(trailWidth * grid.x, 1e-4), -1.0, 1.0) * 0.32, 0.0) * trailMask;
    vec2 normXY    = dropNorm + trailNorm;

    // Ultra-subtle natural water sheen (not shiny glass marbles!)
    float topGlint = pow(saturate(dot(normalize(vec3(dropNorm, max(domeZ, 0.15))), normalize(vec3(-0.25, 0.75, 0.6)))), 18.0) * dropMask;
    float rim      = smoothstep(0.65, 0.95, dist / max(dropRadius, 1e-4)) * dropMask * 0.035;
    float glint    = (topGlint * 0.12 + rim + trailMask * 0.018) * wetFade;

    return vec4(normXY, saturate(dropMask + trailMask * 0.5), glint);
}

void main() {
    vec2 invRes = vec2(1.0 / viewWidth, 1.0 / viewHeight);
    vec2 sampleUV = vTexCoord;
    float dropGlint = 0.0;

#ifdef LENS_WATER_DROPS
    if (isEyeInWater == 0) {
        float lensWet = saturate(texture2D(colortex3, vec2(0.5)).a);
        if (lensWet > 0.008) {
            float t = frameTimeCounter;
            vec4 layer1 = computeLensDropLayer(vTexCoord, t * 0.85, 3.0, lensWet, 1.0);
            vec4 layer2 = computeLensDropLayer(vTexCoord + vec2(0.41, 0.23), t * 0.58, 4.6, lensWet * 0.9, 2.0);

            vec2 dropOffset = (layer1.xy * 0.015 + layer2.xy * 0.009) * smoothstep(0.0, 0.35, lensWet);
            sampleUV = clamp(vTexCoord - dropOffset, vec2(0.002), vec2(0.998));
            dropGlint = (layer1.w + layer2.w * 0.70);
        }
    }
#endif

    vec3 hdr = sampleColorWithDoF(sampleUV);
    hdr += vec3(0.92, 0.97, 1.0) * dropGlint;

    // Optional Subtle Chromatic Aberration at screen edges
#ifdef CHROMATIC_ABERRATION
    vec2 caDir = (vTexCoord - 0.5) * 0.0032;
    hdr.r = texture2D(colortex0, clamp(vTexCoord + caDir, vec2(0.0), vec2(1.0))).r;
    hdr.b = texture2D(colortex0, clamp(vTexCoord - caDir, vec2(0.0), vec2(1.0))).b;
#endif

    // Contrast Adaptive Sharpening (CAS) in HDR before tonemapping
    if (TAA_SHARPEN > 0.001) {
        vec3 n = texture2D(colortex0, vTexCoord + vec2(0.0, invRes.y)).rgb;
        vec3 s = texture2D(colortex0, vTexCoord - vec2(0.0, invRes.y)).rgb;
        vec3 e = texture2D(colortex0, vTexCoord + vec2(invRes.x, 0.0)).rgb;
        vec3 w = texture2D(colortex0, vTexCoord - vec2(invRes.x, 0.0)).rgb;
        vec3 blur = (n + s + e + w) * 0.25;
        vec3 detail = hdr - blur;
        // Prevent ringing on ultra-bright specular edges
        float maxEdge = max(luminance(hdr), 0.15);
        detail = clamp(detail, vec3(-maxEdge * 0.35), vec3(maxEdge * 0.35));
        hdr = max(hdr + detail * TAA_SHARPEN, vec3(0.0));
    }

    // Add Multi-Scale Physically-Based Bloom
#ifdef BLOOM_ENABLED
    vec3 bloom = texture2D(colortex5, vTexCoord).rgb;
    hdr += bloom * BLOOM_STRENGTH;
#endif

    // Add Subtle Sun Lens Flare
    hdr += computeLensFlare(vTexCoord);

    // Physical Auto-Exposure Adaptation
    float exposure = 1.0;
#ifdef AUTO_EXPOSURE
    // Smooth eye adaptation based on player environment sky/block brightness & time of day
    float eyeSky = float(eyeBrightnessSmooth.y) / 240.0;
    float eyeBlock = float(eyeBrightnessSmooth.x) / 240.0;
    vec3 sunDirW = normalize(mat3(gbufferModelViewInverse) * normalize(sunPosition));
    float dayAmt = smoothstep(-0.12, 0.22, sunDirW.y);

#if defined(DIMENSION_NETHER)
    exposure = 1.55;
#elif defined(DIMENSION_END)
    exposure = 1.95;
#else
    float envLight = max(eyeSky * mix(0.20, 1.0, dayAmt), eyeBlock * 0.65);
    exposure = mix(2.15, 1.02, saturate(envLight));
#endif
#endif
    exposure *= exp2(EXPOSURE_COMPENSATION);

    // Cinematic Tonemapping (AgX Default / Punchy / Golden or ACES Filmic)
    vec3 ldr = applyTonemap(hdr * exposure);

    // Subtle Optical Vignette
    if (VIGNETTE_STRENGTH > 0.001) {
        vec2 centered = (vTexCoord - 0.5) * 2.0;
        float vig = 1.0 - dot(centered, centered) * 0.28 * VIGNETTE_STRENGTH;
        ldr *= saturate(vig);
    }

    // Triangular Blue-Noise-Like Dithering (eliminates 8-bit sky gradient banding)
    float d1 = interleavedGradientNoiseTemporal(gl_FragCoord.xy, frameCounter);
    float d2 = interleavedGradientNoiseTemporal(gl_FragCoord.xy + vec2(17.0, 31.0), frameCounter);
    ldr += (d1 - d2) / 255.0;

    fragColor = vec4(saturate(ldr), 1.0);
}
