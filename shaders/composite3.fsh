#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"

uniform sampler2D colortex0;
uniform float viewWidth;
uniform float viewHeight;

in vec2 vTexCoord;

/* RENDERTARGETS: 4 */
layout(location = 0) out vec4 outBloomTiles;

// Karis-weighted 9-tap box blur for firefly-free HDR bloom downsampling
vec3 sampleBloomDownsample(vec2 uv, float scale) {
    vec2 stepUV = vec2(scale / viewWidth, scale / viewHeight);
    vec3 sum = vec3(0.0);
    float wSum = 0.0;

    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 suv = clamp(uv + vec2(float(x), float(y)) * stepUV, vec2(0.001), vec2(0.999));
            vec3 c = max(texture2D(colortex0, suv).rgb, vec3(0.0));
            // Soft energy-preserving bloom curve (gives warm lush halo on torch flames & emissives)
            float l = luminance(c);
            float soft = max(l - 0.24, 0.0) / (l + 0.55);
            c *= soft;
            float karisW = 1.0 / (1.0 + luminance(c));
            sum += c * karisW;
            wSum += karisW;
        }
    }
    return sum / max(wSum, 1e-4);
}

void main() {
#ifndef BLOOM_ENABLED
    outBloomTiles = vec4(0.0);
    return;
#endif

    // Pack 4 mip scales side-by-side in colortex4
    vec3 col = vec3(0.0);
    if (vTexCoord.x < 0.5 && vTexCoord.y < 0.5) {
        // Octave 1 (1/2 res)
        vec2 uv = vTexCoord * 2.0;
        col = sampleBloomDownsample(uv, 1.5);
    } else if (vTexCoord.x >= 0.5 && vTexCoord.x < 0.75 && vTexCoord.y < 0.25) {
        // Octave 2 (1/4 res)
        vec2 uv = (vTexCoord - vec2(0.5, 0.0)) * 4.0;
        col = sampleBloomDownsample(uv, 3.5);
    } else if (vTexCoord.x >= 0.75 && vTexCoord.x < 0.875 && vTexCoord.y < 0.125) {
        // Octave 3 (1/8 res)
        vec2 uv = (vTexCoord - vec2(0.75, 0.0)) * 8.0;
        col = sampleBloomDownsample(uv, 7.5);
    } else if (vTexCoord.x >= 0.875 && vTexCoord.x < 0.9375 && vTexCoord.y < 0.0625) {
        // Octave 4 (1/16 res)
        vec2 uv = (vTexCoord - vec2(0.875, 0.0)) * 16.0;
        col = sampleBloomDownsample(uv, 15.0);
    }

    outBloomTiles = vec4(col, 1.0);
}
