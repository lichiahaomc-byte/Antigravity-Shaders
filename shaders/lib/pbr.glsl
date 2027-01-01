// =============================================================================
// Antigravity Shaderpack - LabPBR 1.3 & Intelligent Vanilla Auto-PBR
// =============================================================================

#ifndef ANTIGRAVITY_PBR_GLSL
#define ANTIGRAVITY_PBR_GLSL

struct Material {
    vec3  albedo;
    float roughness;     // Perceptual roughness [0.02 .. 1.0]
    float f0;            // Dielectric F0 [0.02 .. 0.9] or >0.9 for metallic
    float metallic;      // 0..1
    float porosity;      // 0..1
    float sss;           // 0..1 Subsurface scattering
    float emission;      // 0..N HDR emission strength
    float ao;            // Baked / texture AO
    int   id;            // Material ID
};

// LabPBR 1.3 Hardcoded Metals (Green channel 230..237)
vec3 getHardcodedMetalF0(int metalId, vec3 albedo) {
    if (metalId == 230) return vec3(0.53123, 0.51236, 0.49583); // Iron
    if (metalId == 231) return vec3(0.94423, 0.77610, 0.37340); // Gold
    if (metalId == 232) return vec3(0.91230, 0.91385, 0.91968); // Aluminum
    if (metalId == 233) return vec3(0.55560, 0.55454, 0.55478); // Chrome
    if (metalId == 234) return vec3(0.92595, 0.72090, 0.50415); // Copper
    if (metalId == 235) return vec3(0.63248, 0.62594, 0.64148); // Lead
    if (metalId == 236) return vec3(0.67885, 0.64240, 0.58841); // Platinum
    if (metalId == 237) return vec3(0.96200, 0.94947, 0.92212); // Silver
    return albedo;
}

// Compute effective F0 color from unpacked G-buffer attributes
vec3 computeMaterialF0(vec3 albedo, float f0Encoded) {
    if (f0Encoded > 0.90) {
        int code = int(floor((f0Encoded - 0.90) * 100.0 + 0.5)) + 230;
        if (code >= 230 && code <= 237) {
            return getHardcodedMetalF0(code, albedo);
        }
        return albedo; // Custom metallic (255)
    }
    return vec3(max(f0Encoded, 0.04));
}

float isMetallicMaterial(float f0Encoded) {
    return step(0.90, f0Encoded);
}

// Decode LabPBR 1.3 specular sample + apply intelligent vanilla Auto-PBR fallback
void decodePBRMaterial(
    vec4 specTex,
    vec3 albedoLinear,
    int matId,
    out float roughness,
    out float f0Encoded,
    out float sssOrNegPorosity,
    out float emission
) {
    bool hasLabPBR = false;
#ifdef LABPBR_ENABLED
    // Detect if a real LabPBR _s texture is bound (default empty specular is usually 0,0,0,0 or 0,0,0,1)
    hasLabPBR = (specTex.r > 0.004 || specTex.g > 0.004 || specTex.b > 0.004 || (specTex.a > 0.004 && specTex.a < 0.996));
#endif

    if (hasLabPBR) {
        float smoothness = specTex.r;
        roughness = clamp(sqr(1.0 - smoothness), 0.02, 1.0);

        float g255 = floor(specTex.g * 255.0 + 0.5);
        if (g255 >= 229.5) {
            if (g255 <= 237.5) {
                f0Encoded = 0.90 + (g255 - 230.0) * 0.01;
            } else {
                f0Encoded = 0.99; // Custom metal (albedo as F0)
            }
        } else {
            f0Encoded = clamp(specTex.g, 0.02, 0.89);
        }

        float b255 = floor(specTex.b * 255.0 + 0.5);
        if (b255 <= 64.5) {
            float porosity = b255 / 64.0;
            sssOrNegPorosity = -porosity;
        } else {
            float sss = (b255 - 65.0) / 190.0;
            sssOrNegPorosity = sss;
        }

        float a255 = floor(specTex.a * 255.0 + 0.5);
        emission = (a255 < 254.5 && a255 > 0.5) ? (a255 / 254.0) * 4.0 : 0.0;
    } else {
        // Default matte dielectric
        roughness = 0.82;
        f0Encoded = 0.04;
        sssOrNegPorosity = -0.35; // Moderately porous by default for rain darkening
        emission = 0.0;

#ifdef AUTO_PBR
        float luma = luminance(albedoLinear);
        if (matId == MAT_METAL) {
            roughness = mix(0.42, 0.16, saturate(luma * 1.4));
            f0Encoded = 0.99; // Metallic
            sssOrNegPorosity = 0.0;
        } else if (matId == MAT_POLISHED) {
            roughness = mix(0.32, 0.14, saturate(luma));
            f0Encoded = 0.06;
            sssOrNegPorosity = -0.05;
        } else if (matId == MAT_ICE_SNOW) {
            // Distinguish bright powdery snow (matte) from packed_ice / blue_ice (mirror-like polished ice!)
            bool isSnow = (luma > 0.72 && (albedoLinear.r > albedoLinear.b * 0.88));
            roughness = isSnow ? 0.88 : 0.05;
            f0Encoded = isSnow ? 0.02 : 0.08;
            sssOrNegPorosity = isSnow ? 0.55 : 0.45;
        } else if (matId == MAT_FOLIAGE || matId == MAT_FOLIAGE_TOP || matId == MAT_LEAVES) {
            roughness = 0.68;
            f0Encoded = 0.04;
            sssOrNegPorosity = (matId == MAT_LEAVES) ? 0.78 : 0.62;
        } else if (matId == MAT_GLASS || matId == MAT_WATER) {
            roughness = 0.04;
            f0Encoded = 0.04;
            sssOrNegPorosity = 0.0;
        } else if (matId == MAT_EMISSIVE_WARM) {
            roughness = 0.55;
            // Selective emission: only bright warm pixels (flame tips, lantern glass, lava) glow!
            // Keeps torch wooden sticks and lantern iron frames completely natural.
            float warmMask = smoothstep(0.32, 0.72, max3(albedoLinear)) * smoothstep(0.15, 0.55, albedoLinear.r - albedoLinear.b * 0.45);
            emission = 4.2 * warmMask;
            sssOrNegPorosity = 0.0;
        } else if (matId == MAT_EMISSIVE_COOL) {
            roughness = 0.30;
            float coolMask = smoothstep(0.28, 0.68, max3(albedoLinear));
            emission = 3.6 * coolMask;
            sssOrNegPorosity = 0.25;
        } else if (matId == MAT_EMISSIVE_RED) {
            roughness = 0.45;
            float redMask = smoothstep(0.25, 0.62, albedoLinear.r - albedoLinear.g * 0.3);
            emission = 3.0 * redMask;
            sssOrNegPorosity = 0.0;
        } else if (matId == MAT_PORTAL) {
            roughness = 0.20;
            emission = 4.2;
            sssOrNegPorosity = 0.0;
        } else {
            // Matte natural dielectrics (grass, dirt, sand, wood, rough stone): high roughness, zero plastic sheen!
            roughness = clamp(0.96 - luma * 0.07, 0.88, 0.98);
            f0Encoded = 0.02;
        }
#endif
    }

    // Selective emissive fallback when LabPBR pack lacks emissive alpha on light blocks
    if (emission < 0.01) {
        if (matId == MAT_EMISSIVE_WARM) {
            float warmMask = smoothstep(0.32, 0.72, max3(albedoLinear)) * smoothstep(0.15, 0.55, albedoLinear.r - albedoLinear.b * 0.45);
            emission = 3.8 * warmMask;
        } else if (matId == MAT_EMISSIVE_COOL) {
            emission = 3.2 * smoothstep(0.28, 0.68, max3(albedoLinear));
        } else if (matId == MAT_EMISSIVE_RED) {
            emission = 2.6 * smoothstep(0.25, 0.62, albedoLinear.r - albedoLinear.g * 0.3);
        } else if (matId == MAT_PORTAL) {
            emission = 3.8;
        }
    }
}

// =============================================================================
// GGX Microfacet Cook-Torrance BRDF
// =============================================================================
float distributionGGX(float NdotH, float alpha) {
    float a2 = alpha * alpha;
    float d = (NdotH * NdotH) * (a2 - 1.0) + 1.0;
    return a2 / (PI * d * d + EPSILON);
}

float geometrySmithGGX(float NdotV, float NdotL, float alpha) {
    float a2 = alpha * alpha;
    float gv = NdotL * sqrt(NdotV * NdotV * (1.0 - a2) + a2);
    float gl = NdotV * sqrt(NdotL * NdotL * (1.0 - a2) + a2);
    return 0.5 / (gv + gl + EPSILON);
}

vec3 fresnelSchlick(float cosTheta, vec3 F0) {
    return F0 + (1.0 - F0) * pow5(saturate(1.0 - cosTheta));
}

vec3 fresnelSchlickRoughness(float cosTheta, vec3 F0, float roughness) {
    return F0 + (max(vec3(1.0 - roughness), F0) - F0) * pow5(saturate(1.0 - cosTheta));
}

// Energy-conserving Cook-Torrance direct lighting evaluation
vec3 evaluatePBRDirect(
    vec3 N, vec3 V, vec3 L,
    vec3 albedo, float roughness, float f0Encoded,
    vec3 lightRadiance
) {
    float NdotL = max(dot(N, L), 0.0);
    if (NdotL <= 0.0) return vec3(0.0);

    float NdotV = max(dot(N, V), 1e-4);
    vec3 H = normalize(V + L);
    float NdotH = max(dot(N, H), 0.0);
    float VdotH = max(dot(V, H), 0.0);

    float alpha = max(roughness * roughness, 0.002);
    vec3 F0 = computeMaterialF0(albedo, f0Encoded);
    float metallic = isMetallicMaterial(f0Encoded);

    float D = distributionGGX(NdotH, alpha);
    float G = geometrySmithGGX(NdotV, NdotL, alpha);
    vec3  F = fresnelSchlick(VdotH, F0);

    vec3 specular = D * G * F;
    // Suppress unrealistic plastic grazing glare on dry matte dielectrics (grass, dirt, wood)
    float matteDamp = mix(1.0, 0.22, smoothstep(0.70, 0.94, roughness) * (1.0 - metallic));
    specular *= matteDamp;
    vec3 kD = (1.0 - F * matteDamp) * (1.0 - metallic);
    vec3 diffuse = kD * albedo * INV_PI;

    return (diffuse + specular) * lightRadiance * NdotL;
}

#endif
