// =============================================================================
// Antigravity Shaderpack - Color Science & Tonemapping (AgX & ACES Filmic)
// =============================================================================

#ifndef ANTIGRAVITY_TONEMAP_GLSL
#define ANTIGRAVITY_TONEMAP_GLSL

// AgX Default Contrast Approximation (Troy Sobotka / Benjamin Wrensch)
vec3 agxDefaultContrastApprox(vec3 x) {
    vec3 x2 = x * x;
    vec3 x4 = x2 * x2;
    return + 15.5     * x4 * x2
           - 40.14    * x4 * x
           + 31.96    * x4
           - 6.868    * x2 * x
           + 0.4298   * x2
           + 0.1191   * x
           - 0.00232;
}

vec3 agxTransform(vec3 val) {
    const mat3 agx_mat = mat3(
        0.842479062253094,  0.0423282422610123, 0.0423756549057051,
        0.0784335999999992, 0.878468636469772,  0.0784336,
        0.0792237451477643, 0.0791661274605434, 0.879142973793104
    );
    const float min_ev = -12.47393;
    const float max_ev = 4.026069;

    val = agx_mat * max(val, vec3(0.0));
    val = clamp(log2(max(val, vec3(1e-10))), min_ev, max_ev);
    val = (val - min_ev) / (max_ev - min_ev);
    val = agxDefaultContrastApprox(val);
    return val;
}

vec3 agxEotf(vec3 val) {
    const mat3 agx_mat_inv = mat3(
         1.19687900512017,   -0.0528968517574562, -0.0529716355144438,
        -0.0980208811401368,  1.15190312990417,   -0.0980434501171241,
        -0.0990297440797205, -0.0989611768448433,  1.15107367264116
    );
    val = agx_mat_inv * val;
    return saturate(val);
}

vec3 agxLook(vec3 val) {
    vec3 lw = vec3(0.2126, 0.7152, 0.0722);
    float luma = dot(val, lw);
#if AGX_LOOK == 1
    // Punchy cinematic look (rich shadows, natural balanced midtones, smooth highlight rolloff)
    vec3 offset = vec3(0.0);
    vec3 slope  = vec3(1.0);
    vec3 power  = vec3(1.18, 1.18, 1.18);
    float sat   = 1.15;
#elif AGX_LOOK == 2
    // Golden cinema look
    vec3 offset = vec3(0.0);
    vec3 slope  = vec3(1.03, 0.99, 0.92);
    vec3 power  = vec3(1.22, 1.20, 1.24);
    float sat   = 1.20;
#else
    // Default neutral AgX
    vec3 offset = vec3(0.0);
    vec3 slope  = vec3(1.0);
    vec3 power  = vec3(1.08);
    float sat   = 1.12;
#endif
    val = pow(max(val * slope + offset, vec3(0.0)), power);
    return luma + sat * (val - luma);
}

vec3 tonemapAgX(vec3 color) {
    color = agxTransform(color);
    color = agxLook(color);
    color = agxEotf(color);
    return color;
}

// ACES Filmic Fitted (Stephen Hill / Krzysztof Narkowicz)
vec3 tonemapACES(vec3 color) {
    const mat3 ACESInputMat = mat3(
        0.59719, 0.07600, 0.02840,
        0.35458, 0.90834, 0.13383,
        0.04823, 0.01566, 0.83777
    );
    const mat3 ACESOutputMat = mat3(
         1.60475, -0.10208, -0.00327,
        -0.53108,  1.10813, -0.07276,
        -0.07367, -0.00605,  1.07602
    );
    color = ACESInputMat * max(color, vec3(0.0));
    vec3 a = color * (color + 0.0245786) - 0.000090537;
    vec3 b = color * (0.983729 * color + 0.4329510) + 0.238081;
    color = ACESOutputMat * (a / b);
    return linearToSrgb(saturate(color));
}

vec3 applyTonemap(vec3 hdrColor) {
#if TONEMAP_OPERATOR == 1
    return tonemapACES(hdrColor);
#else
    return tonemapAgX(hdrColor);
#endif
}

#endif
