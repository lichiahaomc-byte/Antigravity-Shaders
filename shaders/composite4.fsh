#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"

uniform sampler2D colortex4;
uniform float viewWidth;
uniform float viewHeight;

in vec2 vTexCoord;

/* RENDERTARGETS: 5 */
layout(location = 0) out vec4 outBloomCombined;

// Smooth 9-tap tent filter inside a specific packed mip tile
vec3 sampleTileBlurred(vec2 uv, vec2 tileOrigin, vec2 tileSize, float spread) {
    vec2 invRes = vec2(1.0 / viewWidth, 1.0 / viewHeight);
    vec2 pad = invRes * 1.5;
    vec2 lo = tileOrigin + pad;
    vec2 hi = tileOrigin + tileSize - pad;
    vec2 center = tileOrigin + uv * tileSize;
    vec2 d = invRes * spread;

    vec3 sum = vec3(0.0);
    sum += texture2D(colortex4, clamp(center, lo, hi)).rgb * 0.2500;
    sum += texture2D(colortex4, clamp(center + vec2( d.x,  0.0), lo, hi)).rgb * 0.1250;
    sum += texture2D(colortex4, clamp(center + vec2(-d.x,  0.0), lo, hi)).rgb * 0.1250;
    sum += texture2D(colortex4, clamp(center + vec2( 0.0,  d.y), lo, hi)).rgb * 0.1250;
    sum += texture2D(colortex4, clamp(center + vec2( 0.0, -d.y), lo, hi)).rgb * 0.1250;
    sum += texture2D(colortex4, clamp(center + vec2( d.x,  d.y), lo, hi)).rgb * 0.0625;
    sum += texture2D(colortex4, clamp(center + vec2(-d.x,  d.y), lo, hi)).rgb * 0.0625;
    sum += texture2D(colortex4, clamp(center + vec2( d.x, -d.y), lo, hi)).rgb * 0.0625;
    sum += texture2D(colortex4, clamp(center + vec2(-d.x, -d.y), lo, hi)).rgb * 0.0625;
    return sum;
}

void main() {
#ifndef BLOOM_ENABLED
    outBloomCombined = vec4(0.0);
    return;
#endif

    // Combine all 4 physically-weighted bloom octaves
    vec3 b1 = sampleTileBlurred(vTexCoord, vec2(0.0,    0.0), vec2(0.5,    0.5),    2.0);
    vec3 b2 = sampleTileBlurred(vTexCoord, vec2(0.5,    0.0), vec2(0.25,   0.25),   2.2);
    vec3 b3 = sampleTileBlurred(vTexCoord, vec2(0.75,   0.0), vec2(0.125,  0.125),  2.5);
    vec3 b4 = sampleTileBlurred(vTexCoord, vec2(0.875,  0.0), vec2(0.0625, 0.0625), 2.8);

    vec3 bloom = b1 * 0.18 + b2 * 0.28 + b3 * 0.30 + b4 * 0.24;
    outBloomCombined = vec4(max(bloom, vec3(0.0)), 1.0);
}
