// =============================================================================
// Antigravity Shaderpack - User Configurable Settings & Pipeline Constants
// =============================================================================

#ifndef ANTIGRAVITY_SETTINGS_GLSL
#define ANTIGRAVITY_SETTINGS_GLSL

// -----------------------------------------------------------------------------
// Lighting & Shadows
// -----------------------------------------------------------------------------
const int   shadowMapResolution     = 2048; // [1024 2048 4096]
const float shadowDistance          = 160.0; // [96.0 128.0 160.0 192.0 256.0]
const float sunPathRotation         = -32.0; // [-60.0 -45.0 -32.0 -15.0 0.0 15.0 32.0 45.0]

#define SHADOW_QUALITY 2 // [0 1 2 3] 0=Low(PCF), 1=Medium(PCF), 2=High(PCSS), 3=Ultra(PCSS)
#define COLORED_SHADOWS // Stained glass & translucent colored shadow transmission
#define SSGI_ENABLED // Screen-Space Global Illumination (temporally denoised)
#define SSGI_SAMPLES 6 // [4 6 8 10 12] Number of SSGI rays per pixel
#define GTAO_ENABLED // Ground-Truth Ambient Occlusion
#define GTAO_SAMPLES 8 // [4 6 8 12] Number of GTAO horizon samples
#define DYNAMIC_HANDLIGHT // Dynamic light from held torches, lanterns, glowstone
#define BLOCKLIGHT_TEMP 3300.0 // [2200.0 2500.0 2900.0 3300.0 3600.0 4200.0] Artificial light color temperature (Kelvin)
#define SUN_INTENSITY 1.0 // [0.6 0.8 0.9 1.0 1.1 1.2 1.4] Direct sunlight multiplier
#define MOON_INTENSITY 1.0 // [0.4 0.6 0.8 1.0 1.2 1.5 2.0] Direct moonlight multiplier

// -----------------------------------------------------------------------------
// Atmosphere, Sky & Volumetrics
// -----------------------------------------------------------------------------
#define VOLUMETRIC_CLOUDS // 3D raymarched cumulus clouds
#define CLOUD_QUALITY 2 // [0 1 2 3] 0=Fast, 1=Medium, 2=High, 3=Ultra
#define CIRRUS_CLOUDS // High-altitude cirrus & altostratus cloud layer
#define CLOUD_COVERAGE 0.50 // [0.20 0.30 0.40 0.50 0.60 0.70 0.80] Base cloud coverage
#define CLOUD_ALTITUDE 900.0 // [500.0 700.0 900.0 1200.0 1600.0] Cumulus cloud base altitude
#define VOLUMETRIC_FOG // Volumetric sunlight godrays & atmospheric fog
#define VL_SAMPLES 12 // [6 8 12 16 24] Volumetric fog raymarching steps
#define FOG_DENSITY 1.0 // [0.2 0.5 0.75 1.0 1.25 1.5 2.0] Atmospheric fog density multiplier
#define STARS_ENABLED // Physically-distributed night sky stars
#define MILKY_WAY // Subtle Milky Way galactic band at night
#define AURORA_ENABLED // Northern lights aurora in night sky

// -----------------------------------------------------------------------------
// Water & PBR Materials
// -----------------------------------------------------------------------------
#define LABPBR_ENABLED // Full LabPBR 1.3 specular/normal/SSS/porosity/emission support
#define AUTO_PBR // Intelligent PBR fallback for vanilla textures
#define POM_ENABLED // Parallax Occlusion Mapping (requires LabPBR heightmap)
#define POM_SAMPLES 32 // [16 24 32 48 64] POM raymarching iterations
#define POM_DEPTH 0.25 // [0.05 0.10 0.15 0.20 0.25 0.35 0.50] POM extrusion depth
#define RAIN_PUDDLES // Wet surfaces & reflective rain puddles during rain
#define SSS_ENABLED // Subsurface scattering for foliage, ice, snow, and LabPBR
#define SSR_ENABLED // Screen-Space Reflections on glossy & wet surfaces
#define SSR_STEPS 24 // [12 16 24 32 48] SSR raymarch steps
#define WATER_SSR // Screen-Space Reflections on water surfaces
#define WATER_CAUSTICS // Animated underwater sunlight caustics
#define WATER_REFRACTION // Screen-space water refraction
#define WATER_WAVE_STRENGTH 1.0 // [0.3 0.5 0.75 1.0 1.25 1.5 2.0] Water wave amplitude
#define WATER_CLARITY 1.0 // [0.4 0.6 0.8 1.0 1.3 1.6 2.0] Water optical clarity

// -----------------------------------------------------------------------------
// Post-Processing & Camera
// -----------------------------------------------------------------------------
#define TONEMAP_OPERATOR 0 // [0 1] 0=AgX (Cinematic), 1=ACES Filmic
#define AGX_LOOK 1 // [0 1 2] 0=Default, 1=Punchy, 2=Golden
#define AUTO_EXPOSURE // Physical camera luminance adaptation
#define EXPOSURE_COMPENSATION 0.0 // [-1.5 -1.0 -0.5 -0.25 0.0 0.25 0.5 1.0 1.5] EV exposure bias
#define BLOOM_ENABLED // Physically-based multi-scale lens bloom
#define BLOOM_STRENGTH 0.065 // [0.02 0.04 0.065 0.09 0.13 0.18 0.24] Bloom intensity
#define TAA_ENABLED // Temporal Anti-Aliasing with variance clipping
#define TAA_SHARPEN 0.35 // [0.0 0.15 0.25 0.35 0.50 0.70 1.0] Contrast Adaptive Sharpening
//#define DOF_ENABLED // Camera Depth of Field
#define DOF_STRENGTH 0.5 // [0.2 0.35 0.5 0.75 1.0 1.5] Depth of Field blur radius
#define LENS_FLARE // Subtle cinematic sun lens flare
#define LENS_WATER_DROPS // Realistic water droplets sliding down camera lens when surfacing from water
#define VIGNETTE_STRENGTH 0.22 // [0.0 0.10 0.22 0.35 0.50 0.70] Edge vignette darkening
//#define CHROMATIC_ABERRATION // Subtle edge chromatic aberration

// -----------------------------------------------------------------------------
// World Animation
// -----------------------------------------------------------------------------
#define WAVING_PLANTS // Wind animation on grass, flowers, crops
#define WAVING_LEAVES // 3D wind animation on tree leaves and vines
#define WAVING_WATER // Subtle vertex wave displacement on water
#define WIND_SPEED 1.0 // [0.5 0.75 1.0 1.25 1.5 2.0] Wind animation speed

// -----------------------------------------------------------------------------
// Performance & Extensions
// -----------------------------------------------------------------------------
#define DH_SUPPORT // Distant Horizons LOD integration (Iris only)
#define DH_FOG_BLEND 1.0 // [0.5 0.75 1.0 1.25 1.5] Distant Horizons horizon fog blend
#define MAX_RAY_STEPS 24 // [12 16 24 32 48] Max raymarch steps for reflections

// -----------------------------------------------------------------------------
// Material ID Constants (matching block.properties)
// -----------------------------------------------------------------------------
#define MAT_DEFAULT      0
#define MAT_WATER        1
#define MAT_FOLIAGE      2
#define MAT_FOLIAGE_TOP  3
#define MAT_LEAVES       4
#define MAT_EMISSIVE_WARM 5
#define MAT_EMISSIVE_COOL 6
#define MAT_EMISSIVE_RED  7
#define MAT_ICE_SNOW     8
#define MAT_METAL        9
#define MAT_POLISHED     10
#define MAT_GLASS        11
#define MAT_PORTAL       12
#define MAT_HAND         13
#define MAT_ENTITY       14

#endif
