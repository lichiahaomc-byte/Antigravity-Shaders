<div align="center">

# Antigravity Shaders

**A Cinematic Realistic PBR Shaderpack for Minecraft (Iris & OptiFine)**

[![English](https://img.shields.io/badge/README-English-2563EB?style=for-the-badge)](./README.md)
[![简体中文](https://img.shields.io/badge/README-简体中文-10B981?style=for-the-badge)](./README_zh-CN.md)
[![Release](https://img.shields.io/github/v/release/lichiahaomc-byte/Antigravity-Shaders?style=for-the-badge&color=F59E0B)](https://github.com/lichiahaomc-byte/Antigravity-Shaders/releases)
[![License: MIT](https://img.shields.io/badge/License-MIT-8B5CF6?style=for-the-badge)](./LICENSE)

*Co-created end-to-end with **Antigravity** (Google DeepMind's agentic AI assistant) — from pipeline architecture and GLSL shader engineering to iterative visual tuning and release.*

</div>

---

## Overview

**Antigravity Shaders** is a physically-based, cinematic Minecraft shaderpack built on a full-floating-point `GLSL 330 compatibility` deferred rendering pipeline. It is **Iris-first** with full **OptiFine** compatibility and built-in **Distant Horizons** LOD integration.

## Key Features

### Lighting & Global Illumination
- **PCSS Soft Shadows**: Non-linear near-field shadow distortion with variable-penumbra Percentage-Closer Soft Shadows (High/Ultra) and Vogel Disk PCF (Low/Medium).
- **Colored Stained-Glass Shadows**: Realistic tinted sunlight transmission through stained glass and translucent blocks.
- **Screen-Space Global Illumination (SSGI) & GTAO**: Temporally reprojected and edge-aware spatially denoised SSGI paired with Ground-Truth Ambient Occlusion.
- **Directional Blocklight & Dynamic Handheld Contact Shadows (SSCS)**: Lightmap-gradient directional shading, selective emissive masking (glowing torch tips with natural wooden sticks), and dynamic shadows cast from held torches.

### Atmosphere, Astronomy & Volumetrics
- **Physical Multi-Scattering Sky**: Rayleigh + Mie + Ozone atmospheric scattering with a seamless solar corona and volumetric sunlight godrays.
- **Sculpted 3D Worley Volumetric Clouds**: High-extinction cotton-ball cumulus clouds with bump-to-bump 3D self-shadowing, undulating undersides, and high-altitude feathery cirrus clouds.
- **Astronomically Accurate Moon & Phases**: The Moon orbits relative to the Sun according to Minecraft's lunar cycle (`moonPhase` + continuous `worldTime`) with a realistic 5.14° orbital inclination, 3D sun-lit lunar phases, maria/crater relief, earthshine, and natural daytime visibility.
- **Rotating Celestial Sphere & 3D Aurora**: Blackbody-colored stars and a seamless 3D Milky Way rotating around the tilted celestial pole, paired with 16-slice 3D vertical-curtain Aurora Borealis.

### Water & LabPBR 1.3 Materials
- **Layered Wind-Driven Water**: 5-octave anisotropic elongated lake/river swells, real-time sky & cloud reflections, Screen-Space Reflections (SSR), and crisp sunlit sparkles.
- **Underwater Optics**: Shadow-masked dual-layer Voronoi caustics, Beer-Lambert depth absorption, subtle refraction, and physical **Snell's Window + Total Internal Reflection (TIR)** when looking up from underwater.
- **LabPBR 1.3 + Intelligent Vanilla Auto-PBR**: Full support for LabPBR 1.3 (roughness, hardcoded & custom metals, porosity, subsurface scattering, emission, Parallax Occlusion Mapping) alongside automatic vanilla PBR fallbacks, procedural micro-bump normals, and reflective rain puddles.

### Dimensions, Extensions & Post-Processing
- **All Three Dimensions**: Custom Overworld atmosphere, volcanic Nether haze (`world-1`), and cosmic purple nebula + accretion black hole sky in The End (`world1`).
- **Distant Horizons Support**: Seamless LOD terrain and water integration (`dh_terrain`, `dh_water`, `dh_generic`) under Iris.
- **Cinematic Post-Processing**: **AgX** (Default / Punchy / Golden) & **ACES Filmic** tonemapping, physical auto-exposure, 4-octave Karis-weighted Bloom, unjittered Catmull-Rom YCoCg **TAA**, CAS sharpening, optional Bokeh DoF & sun lens flare.
- **Bilingual Settings UI**: 58 configurable options across 6 categories with 4 quality presets (`Low`, `Medium`, `High`, `Ultra`) in both **English** and **Simplified Chinese**.

## Installation

1. Download the latest `Antigravity-Shaders-v*.zip` from the [Releases](https://github.com/lichiahaomc-byte/Antigravity-Shaders/releases) page.
2. Place the `.zip` file directly into your `.minecraft/shaderpacks/` folder (do not extract).
3. Launch Minecraft with **Iris** (recommended) or **OptiFine**, go to **Video Settings → Shaders**, and select **Antigravity**.

## Credits & Development Note

This shaderpack was **designed, engineered, debugged, and iteratively refined from scratch with full end-to-end participation by Antigravity** (Google DeepMind's agentic AI assistant), guided by in-game visual feedback and testing. All GLSL shaders, pipeline configurations, and localization files are original and released under the [MIT License](./LICENSE).
