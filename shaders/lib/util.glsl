// =============================================================================
// Antigravity Shaderpack - Math, Noise, Encoding & Coordinate Space Utilities
// =============================================================================

#ifndef ANTIGRAVITY_UTIL_GLSL
#define ANTIGRAVITY_UTIL_GLSL

const float PI       = 3.14159265359;
const float TAU      = 6.28318530718;
const float HALF_PI  = 1.57079632679;
const float INV_PI   = 0.31830988618;
const float EPSILON  = 1e-6;

float saturate(float x) { return clamp(x, 0.0, 1.0); }
vec2  saturate(vec2  x) { return clamp(x, 0.0, 1.0); }
vec3  saturate(vec3  x) { return clamp(x, 0.0, 1.0); }
vec4  saturate(vec4  x) { return clamp(x, 0.0, 1.0); }

float sqr(float x) { return x * x; }
vec2  sqr(vec2  x) { return x * x; }
vec3  sqr(vec3  x) { return x * x; }

float pow4(float x) { float x2 = x * x; return x2 * x2; }
float pow5(float x) { float x2 = x * x; return x2 * x2 * x; }

float luminance(vec3 c) {
    return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

float max3(vec3 v) { return max(v.x, max(v.y, v.z)); }
float min3(vec3 v) { return min(v.x, min(v.y, v.z)); }

// Linear <-> sRGB conversions
vec3 srgbToLinear(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(2.2));
}

vec3 linearToSrgb(vec3 c) {
    return pow(max(c, vec3(0.0)), vec3(1.0 / 2.2));
}

// =============================================================================
// Octahedral Normal Encoding / Decoding (High Precision 2-Channel Storage)
// =============================================================================
vec2 octWrap(vec2 v) {
    vec2 s = vec2(v.x >= 0.0 ? 1.0 : -1.0, v.y >= 0.0 ? 1.0 : -1.0);
    return (1.0 - abs(v.yx)) * s;
}

vec2 octEncode(vec3 n) {
    n /= (abs(n.x) + abs(n.y) + abs(n.z) + EPSILON);
    if (n.z < 0.0) n.xy = octWrap(n.xy);
    return n.xy * 0.5 + 0.5;
}

vec3 octDecode(vec2 e) {
    e = e * 2.0 - 1.0;
    vec3 n = vec3(e.xy, 1.0 - abs(e.x) - abs(e.y));
    float t = saturate(-n.z);
    n.x += n.x >= 0.0 ? -t : t;
    n.y += n.y >= 0.0 ? -t : t;
    return normalize(n);
}

// =============================================================================
// Hashing, Interleaved Gradient Noise (IGN), Blue-Noise-Like R2 & Value Noise
// =============================================================================
float interleavedGradientNoise(vec2 p) {
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

float interleavedGradientNoiseTemporal(vec2 p, int frame) {
    p += float(frame & 63) * vec2(47.0, 17.0);
    return interleavedGradientNoise(p);
}

vec2 r2Sequence(int n) {
    const float g = 1.32471795724;
    const vec2 a = vec2(1.0 / g, 1.0 / (g * g));
    return fract(0.5 + float(n) * a);
}

float hash12(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * 0.1031);
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.x + p3.y) * p3.z);
}

float hash13(vec3 p3) {
    p3 = fract(p3 * 0.1031);
    p3 += dot(p3, p3.zyx + 31.32);
    return fract((p3.x + p3.y) * p3.z);
}

vec2 hash22(vec2 p) {
    vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yzx + 33.33);
    return fract((p3.xx + p3.yz) * p3.zy);
}

vec3 hash33(vec3 p3) {
    p3 = fract(p3 * vec3(0.1031, 0.1030, 0.0973));
    p3 += dot(p3, p3.yxz + 33.33);
    return fract((p3.xxy + p3.yxx) * p3.zyx);
}

float valueNoise2D(vec2 p) {
    vec2 i = floor(p);
    vec2 f = fract(p);
    // Quintic C2-continuous interpolation (eliminates grid-line artifacts completely)
    vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float a = hash12(i + vec2(0.0, 0.0));
    float b = hash12(i + vec2(1.0, 0.0));
    float c = hash12(i + vec2(0.0, 1.0));
    float d = hash12(i + vec2(1.0, 1.0));
    return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
}

float valueNoise3D(vec3 p) {
    vec3 i = floor(p);
    vec3 f = fract(p);
    // Quintic C2-continuous interpolation
    vec3 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
    float n000 = hash13(i + vec3(0.0, 0.0, 0.0));
    float n100 = hash13(i + vec3(1.0, 0.0, 0.0));
    float n010 = hash13(i + vec3(0.0, 1.0, 0.0));
    float n110 = hash13(i + vec3(1.0, 1.0, 0.0));
    float n001 = hash13(i + vec3(0.0, 0.0, 1.0));
    float n101 = hash13(i + vec3(1.0, 0.0, 1.0));
    float n011 = hash13(i + vec3(0.0, 1.0, 1.0));
    float n111 = hash13(i + vec3(1.0, 1.0, 1.0));
    float nx00 = mix(n000, n100, u.x);
    float nx10 = mix(n010, n110, u.x);
    float nx01 = mix(n001, n101, u.x);
    float nx11 = mix(n011, n111, u.x);
    return mix(mix(nx00, nx10, u.y), mix(nx01, nx11, u.y), u.z);
}

float fbm2D(vec2 p, int octaves) {
    float v = 0.0;
    float a = 0.5;
    const mat2 rot = mat2(0.80, -0.60, 0.60, 0.80);
    for (int i = 0; i < octaves; i++) {
        v += a * valueNoise2D(p);
        p = rot * p * 2.03 + vec2(17.3, 31.7);
        a *= 0.5;
    }
    return v;
}

float fbm3D(vec3 p, int octaves) {
    float v = 0.0;
    float a = 0.5;
    // Orthonormal 3D rotation matrix between octaves eliminates all cubic lattice artifacts
    const mat3 rot3 = mat3(
         0.00,  0.80,  0.60,
        -0.80,  0.36, -0.48,
        -0.60, -0.48,  0.64
    );
    for (int i = 0; i < octaves; i++) {
        v += a * valueNoise3D(p);
        p = rot3 * p * 2.04 + vec3(13.1, 29.3, 7.7);
        a *= 0.5;
    }
    return v;
}

// Fast billowy inverted-ridge noise for puffy cauliflower cloud silhouettes
float billowNoise3D(vec3 p) {
    float n = valueNoise3D(p);
    return 1.0 - abs(n * 2.0 - 1.0);
}

// =============================================================================
// Blackbody Color Temperature (Kelvin -> Linear RGB)
// =============================================================================
vec3 blackbodyColor(float kelvin) {
    float t = clamp(kelvin, 1000.0, 12000.0) * 0.01;
    vec3 c;
    if (t <= 66.0) {
        c.r = 1.0;
        c.g = saturate(0.390081578769 * log(t) - 0.631841443788);
        c.b = (t <= 19.0) ? 0.0 : saturate(0.543206789110 * log(t - 10.0) - 1.19625408914);
    } else {
        c.r = saturate(1.29293618606 * pow(t - 60.0, -0.1332047592));
        c.g = saturate(1.12989086090 * pow(t - 60.0, -0.0755148492));
        c.b = 1.0;
    }
    return srgbToLinear(c);
}

// =============================================================================
// Orthonormal Basis (Duff et al. 2017)
// =============================================================================
mat3 buildOrthonormalBasis(vec3 n) {
    float s = n.z >= 0.0 ? 1.0 : -1.0;
    float a = -1.0 / (s + n.z);
    float b = n.x * n.y * a;
    vec3 t = vec3(1.0 + s * n.x * n.x * a, s * b, -s * n.x);
    vec3 bt = vec3(b, s + n.y * n.y * a, -n.y);
    return mat3(t, bt, n);
}

// =============================================================================
// TAA Halton Jitter (2, 3)
// =============================================================================
vec2 halton23(int index) {
    const vec2 halton[16] = vec2[16](
        vec2(0.500000, 0.333333), vec2(0.250000, 0.666667),
        vec2(0.750000, 0.111111), vec2(0.125000, 0.444444),
        vec2(0.625000, 0.777778), vec2(0.375000, 0.222222),
        vec2(0.875000, 0.555556), vec2(0.062500, 0.888889),
        vec2(0.562500, 0.037037), vec2(0.312500, 0.370370),
        vec2(0.812500, 0.703704), vec2(0.187500, 0.148148),
        vec2(0.687500, 0.481481), vec2(0.437500, 0.814815),
        vec2(0.937500, 0.259259), vec2(0.031250, 0.592593)
    );
    return halton[index & 15] - 0.5;
}

// =============================================================================
// Screen / View / Player-Space Coordinate Helpers
// =============================================================================
vec3 screenToView(vec2 uv, float depth, mat4 invProj) {
    vec4 clip = vec4(uv * 2.0 - 1.0, depth * 2.0 - 1.0, 1.0);
    vec4 view = invProj * clip;
    return view.xyz / view.w;
}

vec3 viewToScreen(vec3 viewPos, mat4 proj) {
    vec4 clip = proj * vec4(viewPos, 1.0);
    return (clip.xyz / clip.w) * 0.5 + 0.5;
}

float linearizeDepth(float depth, float nearP, float farP) {
    return (nearP * farP) / (farP + depth * (nearP - farP));
}

// Pack/unpack two [0,1] values into one float (for 16F channels)
float pack2x8(float a, float b) {
    return floor(saturate(a) * 255.0) + saturate(b) * 0.996;
}

vec2 unpack2x8(float p) {
    float a = floor(p) / 255.0;
    float b = fract(p) / 0.996;
    return vec2(saturate(a), saturate(b));
}

#endif
