
#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/tonemap.glsl"

uniform sampler2D colortex0; // TAA HDR Scene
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
uniform int frameCounter;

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

void main() {
    vec2 invRes = vec2(1.0 / viewWidth, 1.0 / viewHeight);
    vec3 hdr = sampleColorWithDoF(vTexCoord);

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
