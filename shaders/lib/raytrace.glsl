// =============================================================================
// Antigravity Shaderpack - Fast Screen-Space Raytracer (SSR & SSGI)
// =============================================================================

#ifndef ANTIGRAVITY_RAYTRACE_GLSL
#define ANTIGRAVITY_RAYTRACE_GLSL

struct RayHit {
    bool  hit;
    vec2  uv;
    float edgeFade;
};

// Screen-space raymarch in view space with binary refinement
RayHit traceScreenSpaceRay(
    vec3 viewOrigin,
    vec3 viewDir,
    int maxSteps,
    float jitter,
    sampler2D depthSampler,
    mat4 proj,
    mat4 invProj,
    float nearP,
    float farP
) {
    RayHit res;
    res.hit = false;
    res.uv = vec2(0.0);
    res.edgeFade = 0.0;

    // Prevent ray from going behind camera near plane
    float maxDist = 80.0;
    if (viewOrigin.z + viewDir.z * maxDist > -nearP) {
        maxDist = (-nearP - viewOrigin.z) / min(viewDir.z, -1e-4);
    }
    if (maxDist <= 0.05) return res;

    vec3 startScreen = viewToScreen(viewOrigin, proj);
    vec3 endScreen   = viewToScreen(viewOrigin + viewDir * maxDist, proj);

    vec3 rayStep = (endScreen - startScreen) / float(maxSteps);
    vec3 curPos = startScreen + rayStep * (0.25 + jitter * 0.75);

    float prevDepthDiff = 0.0;
    float stepScale = 1.0;

    for (int i = 0; i < maxSteps; i++) {
        if (curPos.x < 0.001 || curPos.x > 0.999 || curPos.y < 0.001 || curPos.y > 0.999 || curPos.z < 0.0 || curPos.z > 1.0) {
            break;
        }

        float sampledDepth = texture2D(depthSampler, curPos.xy).r;
        if (sampledDepth < 0.99999) {
            float rayLinZ    = linearizeDepth(curPos.z, nearP, farP);
            float sampleLinZ = linearizeDepth(sampledDepth, nearP, farP);
            float diff = rayLinZ - sampleLinZ;
            float thickness = max(0.35, rayLinZ * 0.075);

            if (diff > 0.02 && diff < thickness) {
                // Binary search refinement (4 steps) for crisp reflections
                vec3 lo = curPos - rayStep * stepScale;
                vec3 hi = curPos;
                for (int b = 0; b < 4; b++) {
                    vec3 mid = 0.5 * (lo + hi);
                    float md = linearizeDepth(texture2D(depthSampler, mid.xy).r, nearP, farP);
                    float rz = linearizeDepth(mid.z, nearP, farP);
                    if (rz > md) hi = mid;
                    else lo = mid;
                }
                res.hit = true;
                res.uv = hi.xy;
                vec2 edge = smoothstep(vec2(0.0), vec2(0.08), hi.xy) * smoothstep(vec2(1.0), vec2(0.92), hi.xy);
                res.edgeFade = edge.x * edge.y;
                return res;
            }
            prevDepthDiff = diff;
        }

        curPos += rayStep * stepScale;
        stepScale = min(stepScale * 1.06, 2.5);
    }

    return res;
}

#endif
