// =============================================================================
// Antigravity Shaderpack - World Wind & Vertex Waving Animation
// =============================================================================

#ifndef ANTIGRAVITY_WAVING_GLSL
#define ANTIGRAVITY_WAVING_GLSL

vec3 computeVertexWaveOffset(vec3 worldPos, int matId, float isTopVertex, float time, float rainStrength) {
    vec3 offset = vec3(0.0);
    float windMult = WIND_SPEED * (1.0 + rainStrength * 0.85);
    float t = time * 1.8 * windMult;

#ifdef WAVING_PLANTS
    if (matId == MAT_FOLIAGE || matId == MAT_FOLIAGE_TOP) {
        // Seamless vertex welding between lower half (0.0 -> 0.08) and upper half (0.08 -> 0.14)
        float amp = (matId == MAT_FOLIAGE_TOP) ? mix(0.08, 0.14, isTopVertex) : (0.08 * isTopVertex);
        float gust = sin(worldPos.x * 0.35 + worldPos.z * 0.25 + t * 0.7) * 0.5 + 0.5;
        float swayX = sin(t * 1.45 + worldPos.x * 1.3 + worldPos.z * 0.7) * (0.65 + 0.35 * gust);
        float swayZ = cos(t * 1.15 + worldPos.z * 1.2 + worldPos.x * 0.6) * (0.55 + 0.45 * gust);
        offset.x = swayX * amp;
        offset.z = swayZ * amp * 0.8;
    }
#endif

#ifdef WAVING_LEAVES
    if (matId == MAT_LEAVES) {
        float amp = 0.065 * (1.0 + rainStrength * 0.5);
        offset.x = sin(t * 1.3 + worldPos.x * 0.9 + worldPos.y * 0.6 + worldPos.z * 0.5) * amp;
        offset.y = cos(t * 1.0 + worldPos.y * 1.1 + worldPos.x * 0.5) * amp * 0.45;
        offset.z = cos(t * 1.2 + worldPos.z * 0.8 + worldPos.y * 0.5) * amp;
    }
#endif

#ifdef WAVING_WATER
    if (matId == MAT_WATER) {
        float w = sin(t * 1.2 + worldPos.x * 0.8 + worldPos.z * 0.6) * 0.032
                + cos(t * 0.9 - worldPos.x * 0.5 + worldPos.z * 1.1) * 0.022;
        offset.y = w * WATER_WAVE_STRENGTH;
    }
#endif

    return offset;
}

#endif
