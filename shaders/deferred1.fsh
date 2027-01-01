#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/pbr.glsl"
#include "/lib/raytrace.glsl"

uniform sampler2D colortex0; // Direct lit HDR scene
uniform sampler2D colortex1; // Shade normal + lightmap
uniform sampler2D colortex2; // PBR
uniform sampler2D colortex6; // AlbedoLinear + GTAO
uniform sampler2D colortex7; // Previous frame denoised SSGI history + prevLinDepth
uniform sampler2D depthtex0;

uniform mat4 gbufferProjection;
uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferPreviousProjection;
uniform mat4 gbufferPreviousModelView;
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;

uniform float near;
uniform float far;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

in vec2 vTexCoord;

/* RENDERTARGETS: 0,7 */
layout(location = 0) out vec4 outHDR;
layout(location = 1) out vec4 outGIHistory;

vec2 reprojectPreviousUV(vec3 playerPos) {
    vec3 prevPlayerPos = playerPos + (cameraPosition - previousCameraPosition);
    vec4 prevClip = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(prevPlayerPos, 1.0));
    return (prevClip.xy / prevClip.w) * 0.5 + 0.5;
}

void main() {
    vec4 directHDR = texture2D(colortex0, vTexCoord);
    float depth = texture2D(depthtex0, vTexCoord).r;

#ifndef SSGI_ENABLED
    outHDR = directHDR;
    outGIHistory = vec4(0.0, 0.0, 0.0, linearizeDepth(depth, near, far));
    return;
#endif

    if (depth >= 0.99999) {
        outHDR = directHDR;
        outGIHistory = vec4(0.0, 0.0, 0.0, far);
        return;
    }

    vec4 gNormalLM   = texture2D(colortex1, vTexCoord);
    vec4 gPBR        = texture2D(colortex2, vTexCoord);
    vec4 gAlbedoGTAO = texture2D(colortex6, vTexCoord);

    vec3 shadeNormalWorld = octDecode(gNormalLM.rg);
    vec3 albedoLinear = gAlbedoGTAO.rgb;
    float gtao        = gAlbedoGTAO.a;
    float metallic    = isMetallicMaterial(gPBR.g);

    vec3 viewPos    = screenToView(vTexCoord, depth, gbufferProjectionInverse);
    vec3 playerPos  = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
    vec3 viewNormal = normalize(mat3(gbufferModelView) * shadeNormalWorld);
    float linDepth  = linearizeDepth(depth, near, far);

    // Skip hand pixels (very close to camera)
    if (linDepth < 0.28) {
        outHDR = directHDR;
        outGIHistory = vec4(0.0, 0.0, 0.0, linDepth);
        return;
    }

    // Cosine-weighted hemisphere SSGI raymarch
    mat3 basis = buildOrthonormalBasis(viewNormal);
    vec3 giAccum = vec3(0.0);
    const int SAMPLES = SSGI_SAMPLES;
    float baseJitter = interleavedGradientNoiseTemporal(gl_FragCoord.xy, frameCounter);

    for (int i = 0; i < SAMPLES; i++) {
        vec2 u = fract(r2Sequence(i + (frameCounter & 63) * SAMPLES) + baseJitter);
        float r = sqrt(u.x);
        float theta = TAU * u.y;
        vec3 localDir = vec3(r * cos(theta), r * sin(theta), sqrt(max(1.0 - u.x, 0.0)));
        vec3 rayDirView = normalize(basis * localDir);

        RayHit hit = traceScreenSpaceRay(
            viewPos + viewNormal * 0.04,
            rayDirView,
            10,
            fract(baseJitter + float(i) * 0.37),
            depthtex0,
            gbufferProjection,
            gbufferProjectionInverse,
            near, far
        );

        if (hit.hit) {
            vec3 bounceRad = texture2D(colortex0, hit.uv).rgb;
            // Clamp fireflies for clean temporal stability
            float l = luminance(bounceRad);
            if (l > 6.0) bounceRad *= 6.0 / l;
            giAccum += bounceRad * hit.edgeFade;
        }
    }

    vec3 rawGI = giAccum / float(SAMPLES);

    // Temporal Reprojection + Variance-Safe History Blending
    vec2 prevUV = reprojectPreviousUV(playerPos);
    vec3 denoisedGI = rawGI;

    if (prevUV.x > 0.002 && prevUV.x < 0.998 && prevUV.y > 0.002 && prevUV.y < 0.998) {
        // 5-tap edge-aware spatial filter on history to eliminate remaining noise
        vec2 texel = vec2(1.0 / viewWidth, 1.0 / viewHeight) * 1.5;
        vec4 hCenter = texture2D(colortex7, prevUV);
        float depthDiff = abs(hCenter.a - linDepth) / max(linDepth, 0.5);

        if (depthDiff < 0.12) {
            vec3 hSum = hCenter.rgb * 0.40;
            float wSum = 0.40;

            vec2 offsets[4] = vec2[4](
                vec2(texel.x, 0.0), vec2(-texel.x, 0.0),
                vec2(0.0, texel.y), vec2(0.0, -texel.y)
            );
            for (int k = 0; k < 4; k++) {
                vec4 hs = texture2D(colortex7, prevUV + offsets[k]);
                float w = exp(-abs(hs.a - linDepth) * 4.5 / max(linDepth, 0.5)) * 0.15;
                hSum += hs.rgb * w;
                wSum += w;
            }
            vec3 prevGI = hSum / max(wSum, 1e-4);
            denoisedGI = mix(prevGI, rawGI, 0.14);
        }
    }

    // Apply bounced indirect diffuse light (energy-conserving)
    vec3 indirectDiffuse = albedoLinear * INV_PI * (1.0 - metallic) * denoisedGI * 1.15 * mix(0.55, 1.0, gtao);

    outHDR = vec4(directHDR.rgb + indirectDiffuse, directHDR.a);
    outGIHistory = vec4(denoisedGI, linDepth);
}
