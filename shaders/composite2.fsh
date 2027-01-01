#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"

uniform sampler2D colortex0; // Current frame HDR
uniform sampler2D colortex3; // Previous frame TAA history
uniform sampler2D depthtex0;

uniform mat4 gbufferProjectionInverse;
uniform mat4 gbufferModelViewInverse;
uniform mat4 gbufferPreviousProjection;
uniform mat4 gbufferPreviousModelView;
uniform vec3 cameraPosition;
uniform vec3 previousCameraPosition;
uniform float viewWidth;
uniform float viewHeight;
uniform float frameTime;
uniform int frameCounter;
uniform int isEyeInWater;

in vec2 vTexCoord;

/* RENDERTARGETS: 0,3 */
layout(location = 0) out vec4 outHDR;
layout(location = 1) out vec4 outHistory;

vec3 rgbToYCoCg(vec3 c) {
    return vec3(
        0.25 * c.r + 0.50 * c.g + 0.25 * c.b,
        0.50 * c.r - 0.50 * c.b,
       -0.25 * c.r + 0.50 * c.g - 0.25 * c.b
    );
}

vec3 yCoCgToRgb(vec3 y) {
    return vec3(
        y.x + y.y - y.z,
        y.x + y.z,
        y.x - y.y - y.z
    );
}

// Reinhard reversible tone-weight for firefly-free HDR TAA blending
vec3 tonemapWeight(vec3 c) { return c / (1.0 + max3(c)); }
vec3 invTonemapWeight(vec3 c) { return c / max(1.0 - max3(c), 1e-4); }

// Fast 5-tap Catmull-Rom bicubic history sampling (keeps textures razor sharp!)
vec3 sampleCatmullRom(sampler2D tex, vec2 uv, vec2 texSize) {
    vec2 pos = uv * texSize;
    vec2 center = floor(pos - 0.5) + 0.5;
    vec2 f = pos - center;
    vec2 f2 = f * f;
    vec2 f3 = f2 * f;

    vec2 w0 = f2 - 0.5 * (f3 + f);
    vec2 w1 = 1.5 * f3 - 2.5 * f2 + 1.0;
    vec2 w3 = 0.5 * (f3 - f2);
    vec2 w2 = 1.0 - w0 - w1 - w3;

    vec2 w12 = w1 + w2;
    vec2 tc0 = (center - 1.0) / texSize;
    vec2 tc3 = (center + 2.0) / texSize;
    vec2 tc12 = (center + w2 / w12) / texSize;

    vec3 res = vec3(0.0);
    res += texture2D(tex, vec2(tc12.x, tc0.y)).rgb  * (w12.x * w0.y);
    res += texture2D(tex, vec2(tc0.x,  tc12.y)).rgb * (w0.x  * w12.y);
    res += texture2D(tex, vec2(tc12.x, tc12.y)).rgb * (w12.x * w12.y);
    res += texture2D(tex, vec2(tc3.x,  tc12.y)).rgb * (w3.x  * w12.y);
    res += texture2D(tex, vec2(tc12.x, tc3.y)).rgb  * (w12.x * w3.y);

    float norm = w12.x * w0.y + w0.x * w12.y + w12.x * w12.y + w3.x * w12.y + w12.x * w3.y;
    return max(res / max(norm, 1e-4), vec3(0.0));
}

void main() {
    vec3 current = texture2D(colortex0, vTexCoord).rgb;

    // Persistent lens wetness state stored in colortex3.a (1.0 underwater -> slowly dries over ~4.5s after surfacing!)
    float prevWet = saturate(texture2D(colortex3, vec2(0.5)).a);
    float dt = clamp(frameTime, 0.001, 0.1);
    float lensWetness = (isEyeInWater == 1) ? 1.0 : max(prevWet - dt * 0.22, 0.0);

#ifndef TAA_ENABLED
    outHDR = vec4(current, 1.0);
    outHistory = vec4(current, lensWetness);
    return;
#endif

    vec2 texSize = vec2(viewWidth, viewHeight);
    vec2 invSize = 1.0 / texSize;

    // Exact Halton sub-pixel jitter offset applied in gbuffers vertex shaders (NDC * 1.2 -> UV * 0.6)
    vec2 jitterUV = halton23(frameCounter) * invSize * 0.6;

    // Closest-depth velocity lookup in 3x3 neighborhood (eliminates silhouette ghosting)
    float closestDepth = 1.0;
    vec2 closestUV = vTexCoord;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec2 suv = vTexCoord + vec2(float(x), float(y)) * invSize;
            float d = texture2D(depthtex0, suv).r;
            if (d < closestDepth) {
                closestDepth = d;
                closestUV = suv;
            }
        }
    }

    // Unjitter UV before reprojection so stationary distant terrain & trees have ZERO frame-to-frame shaking!
    vec2 unjitteredClosestUV = closestUV - (closestDepth < 0.99999 ? jitterUV : vec2(0.0));
    vec3 viewPos = screenToView(unjitteredClosestUV, closestDepth, gbufferProjectionInverse);
    vec3 playerPos = (gbufferModelViewInverse * vec4(viewPos, 1.0)).xyz;
    vec3 prevPlayerPos = playerPos + (closestDepth < 0.99999 ? (cameraPosition - previousCameraPosition) : vec3(0.0));
    vec4 prevClip = gbufferPreviousProjection * (gbufferPreviousModelView * vec4(prevPlayerPos, 1.0));
    vec2 prevUV = (prevClip.xy / prevClip.w) * 0.5 + 0.5;
    // Restore pixel offset relative to closestUV
    prevUV += (vTexCoord - closestUV);

    // Sample unjittered current pixel cleanly for crisp, shake-free detail
    vec2 curSampleUV = clamp(vTexCoord - (closestDepth < 0.99999 ? jitterUV : vec2(0.0)), vec2(0.001), vec2(0.999));
    current = texture2D(colortex0, curSampleUV).rgb;

    // Skip hand pixels (depth < 0.56 in clip space) or out-of-bounds reprojection
    if (closestDepth < 0.56 || prevUV.x < 0.001 || prevUV.x > 0.999 || prevUV.y < 0.001 || prevUV.y > 0.999) {
        outHDR = vec4(current, 1.0);
        outHistory = vec4(current, lensWetness);
        return;
    }

    // 3x3 YCoCg variance clipping bounds
    vec3 m1 = vec3(0.0);
    vec3 m2 = vec3(0.0);
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            vec3 s = tonemapWeight(texture2D(colortex0, clamp(curSampleUV + vec2(float(x), float(y)) * invSize, vec2(0.001), vec2(0.999))).rgb);
            vec3 yc = rgbToYCoCg(s);
            m1 += yc;
            m2 += yc * yc;
        }
    }
    vec3 mean = m1 / 9.0;
    vec3 stddev = sqrt(max(m2 / 9.0 - mean * mean, vec3(0.0)));
    float gamma = 1.05;
    vec3 boxMin = mean - gamma * stddev;
    vec3 boxMax = mean + gamma * stddev;

    vec3 history = sampleCatmullRom(colortex3, prevUV, texSize);
    vec3 historyYC = clamp(rgbToYCoCg(tonemapWeight(history)), boxMin, boxMax);
    vec3 clippedHistory = yCoCgToRgb(historyYC);

    vec3 curW = tonemapWeight(current);
    float vel = length((vTexCoord - prevUV) * texSize);
    float blend = mix(0.14, 0.42, saturate(vel * 0.08));

    vec3 resolved = invTonemapWeight(mix(clippedHistory, curW, blend));
    resolved = max(resolved, vec3(0.0));

    outHDR = vec4(resolved, 1.0);
    outHistory = vec4(resolved, lensWetness);
}
