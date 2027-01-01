// =============================================================================
// Antigravity Shaderpack - Physically-Based Atmosphere & Celestial Bodies
// Rayleigh + Mie + Ozone Multi-Scattering + Stars + Milky Way + Aurora
// Plus Nether & The End Custom Atmospheres
// =============================================================================

#ifndef ANTIGRAVITY_ATMOSPHERE_GLSL
#define ANTIGRAVITY_ATMOSPHERE_GLSL

// Physical Atmosphere Parameters (Crisp clear-day azure sky, no milky Mie whiteout)
const float PLANET_RADIUS     = 6371e3;
const float ATMO_RADIUS       = 6471e3;
const float H_RAYLEIGH        = 8200.0;
const float H_MIE             = 1200.0;
const vec3  BETA_RAYLEIGH     = vec3(5.2e-6, 13.0e-6, 36.5e-6);
const vec3  BETA_MIE          = vec3(7.5e-6);
const vec3  BETA_OZONE        = vec3(0.65e-6, 1.881e-6, 0.085e-6);

vec2 raySphereIntersect(vec3 ro, vec3 rd, float rad) {
    float b = dot(ro, rd);
    float c = dot(ro, ro) - rad * rad;
    float d = b * b - c;
    if (d < 0.0) return vec2(1e9, -1e9);
    d = sqrt(d);
    return vec2(-b - d, -b + d);
}

float rayleighPhase(float cosTheta) {
    return (3.0 / (16.0 * PI)) * (1.0 + cosTheta * cosTheta);
}

float henyeyGreensteinPhase(float cosTheta, float g) {
    float g2 = g * g;
    float denom = max(1.0 + g2 - 2.0 * g * cosTheta, 1e-4);
    return (1.0 / (4.0 * PI)) * ((1.0 - g2) / pow(denom, 1.5));
}

// Ozone density peaks at 25km altitude (creates authentic golden-hour / twilight blue-hour)
float ozoneDensity(float h) {
    return max(0.0, 1.0 - abs(h - 25000.0) / 15000.0);
}

// Optical depth from point along ray to top of atmosphere (fast 4-step analytical integration)
vec3 opticalDepthToSpace(vec3 pos, vec3 dir) {
    vec2 hit = raySphereIntersect(pos, dir, ATMO_RADIUS);
    float segLen = hit.y / 4.0;
    vec3 od = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        vec3 p = pos + dir * ((float(i) + 0.5) * segLen);
        float h = max(length(p) - PLANET_RADIUS, 0.0);
        od.x += exp(-h / H_RAYLEIGH) * segLen;
        od.y += exp(-h / H_MIE) * segLen;
        od.z += ozoneDensity(h) * segLen;
    }
    return od;
}

vec3 computeTransmittance(vec3 od) {
    return exp(-(BETA_RAYLEIGH * od.x + BETA_MIE * 1.11 * od.y + BETA_OZONE * od.z));
}

// Direct sunlight color arriving at ground level
vec3 getSunColor(vec3 sunDir, float rainStrength) {
    vec3 groundPos = vec3(0.0, PLANET_RADIUS + 100.0, 0.0);
    float elev = max(sunDir.y, -0.02);
    vec3 dir = normalize(vec3(sunDir.x, max(elev, 0.015), sunDir.z));
    vec3 od = opticalDepthToSpace(groundPos, dir);
    vec3 trans = computeTransmittance(od);
    float horizonFade = smoothstep(-0.04, 0.08, sunDir.y);
    vec3 col = trans * 14.5 * SUN_INTENSITY * horizonFade;
    col *= mix(1.0, 0.22, rainStrength);
    return col;
}

// Compute astronomically accurate Moon direction from Sun direction, moonPhase (0..7),
// continuous worldTime (0..24000), and sunPathRotation (with real 5.14 deg lunar inclination)
vec3 computeRealMoonDir(vec3 sunDir, int moonPhase, int worldTime) {
    // Continuous lunar cycle: 0.0 = Full Moon, 0.25 = Last Quarter, 0.5 = New Moon, 0.75 = First Quarter
    float cycle = fract((float(moonPhase) + float(worldTime) / 24000.0) / 8.0);
    float elongation = PI - cycle * TAU;

    // Ecliptic orbital plane normal matching sunPathRotation
    float rotRad = radians(sunPathRotation);
    vec3 orbitAxis = vec3(0.0, sin(rotRad), cos(rotRad));
    orbitAxis = normalize(orbitAxis - sunDir * dot(orbitAxis, sunDir));
    vec3 orbitTangent = normalize(cross(orbitAxis, sunDir));

    // Position Moon at true elongation from Sun + 5.14 deg (0.0897 rad) orbital inclination
    vec3 baseDir = cos(elongation) * sunDir + sin(elongation) * orbitTangent;
    float inclination = 0.0897 * sin(elongation + 1.15);
    return normalize(baseDir + orbitAxis * inclination);
}

// Illuminated phase fraction (0.0 = New Moon, 0.5 = Quarter, 1.0 = Full Moon)
float getMoonPhaseFraction(vec3 sunDir, vec3 realMoonDir) {
    return saturate(0.5 - 0.5 * dot(sunDir, realMoonDir));
}

// Direct moonlight color arriving at ground level (scaled by real elevation & lunar phase)
vec3 getMoonColor(vec3 moonDir, float rainStrength) {
    float horizonFade = smoothstep(-0.04, 0.12, moonDir.y);
    vec3 col = vec3(0.32, 0.45, 0.72) * 0.42 * MOON_INTENSITY * horizonFade;
    col *= mix(1.0, 0.30, rainStrength);
    return col;
}

// Physical multi-scattering sky evaluation for any view direction
vec3 computePhysicalSky(
    vec3 viewDir,
    vec3 sunDir,
    vec3 moonDir,
    float rainStrength,
    float wetness,
    bool includeCelestials,
    float frameTimeCounter
) {
#ifdef DIMENSION_NETHER
    // Warm volcanic ash & ember sky for The Nether
    float up = viewDir.y;
    vec3 horizonCol = vec3(0.34, 0.09, 0.04);
    vec3 zenithCol  = vec3(0.11, 0.025, 0.018);
    vec3 nadirCol   = vec3(0.16, 0.04, 0.02);
    vec3 sky = mix(horizonCol, zenithCol, smoothstep(0.0, 0.7, max(up, 0.0)));
    sky = mix(sky, nadirCol, smoothstep(0.0, 0.6, max(-up, 0.0)));
    return sky;
#elif defined(DIMENSION_END)
    // Cosmic purple nebula + accretion black hole sky for The End
    vec3 rd = normalize(viewDir);
    vec3 baseSky = mix(vec3(0.035, 0.018, 0.065), vec3(0.008, 0.004, 0.018), saturate(abs(rd.y) * 1.4));

    // Swirling cosmic nebula bands
    vec2 nebUV = rd.xz / (abs(rd.y) + 0.35);
    float neb1 = fbm2D(nebUV * 1.6 + vec2(frameTimeCounter * 0.005, 0.0), 4);
    float neb2 = fbm2D(nebUV * 3.2 - vec2(0.0, frameTimeCounter * 0.008), 3);
    float nebMask = smoothstep(0.32, 0.78, neb1) * smoothstep(0.25, 0.85, neb2);
    vec3 nebColor = mix(vec3(0.26, 0.08, 0.42), vec3(0.10, 0.30, 0.45), neb2);
    baseSky += nebColor * nebMask * 0.55;

    // Distant End Black Hole / Gargantua Accretion Ring
    vec3 bhDir = normalize(vec3(0.35, 0.52, -0.78));
    float cosA = dot(rd, bhDir);
    float angle = acos(clamp(cosA, -1.0, 1.0));
    float core = smoothstep(0.055, 0.048, angle);
    float photonRing = exp(-pow((angle - 0.058) / 0.009, 2.0)) * 2.4;
    float outerGlow = exp(-angle * 7.5) * 0.45;

    // Tilted accretion disk
    vec3 bhRight = normalize(cross(vec3(0.0, 1.0, 0.0), bhDir));
    vec3 bhUp    = normalize(cross(bhDir, bhRight));
    vec2 bhLocal = vec2(dot(rd - bhDir * cosA, bhRight), dot(rd - bhDir * cosA, bhUp));
    float diskDist = length(vec2(bhLocal.x * 0.42, bhLocal.y * 3.4));
    float disk = exp(-pow((diskDist - 0.095) / 0.032, 2.0)) * smoothstep(0.045, 0.065, angle);

    baseSky += vec3(0.65, 0.32, 0.95) * (photonRing + outerGlow) + vec3(0.90, 0.55, 1.0) * disk * 1.3;
    baseSky *= (1.0 - core * 0.98);

    // End stars
    vec3 starGrid = floor(rd * 260.0);
    float sh = hash13(starGrid);
    if (sh > 0.992) {
        float twinkle = 0.65 + 0.35 * sin(frameTimeCounter * 2.5 + sh * 100.0);
        baseSky += vec3(0.75, 0.65, 1.0) * pow((sh - 0.992) / 0.008, 2.0) * twinkle * 1.8 * (1.0 - core);
    }
    return baseSky;
#else
    // Overworld Physical Multi-Scattering Atmosphere
    vec3 rd = normalize(viewDir);
    vec3 ro = vec3(0.0, PLANET_RADIUS + 200.0, 0.0);
    // Smoothly lift grazing/below-horizon rays to 0.055 so midday horizon stays airy sky-blue (zero muddy yellow band!)
    float safeY = max(rd.y, 0.055);
    vec3 rayDir = normalize(vec3(rd.x, safeY, rd.z));

    vec2 hitAtmo = raySphereIntersect(ro, rayDir, ATMO_RADIUS);
    float rayLen = hitAtmo.y;

    const int STEPS = 8;
    float stepSize = rayLen / float(STEPS);

    float cosSun = dot(rd, sunDir);
    float phaseR = rayleighPhase(cosSun);
    float phaseM = henyeyGreensteinPhase(cosSun, 0.88);
    float phaseMBack = henyeyGreensteinPhase(cosSun, -0.35);
    float miePhaseCombined = mix(phaseM, phaseMBack, 0.08);

    vec3 totalR = vec3(0.0);
    vec3 totalM = vec3(0.0);
    vec3 totalMS = vec3(0.0); // Multi-scattering approximation
    vec3 optDepth = vec3(0.0);

    float sunVis = smoothstep(-0.14, 0.04, sunDir.y);

    for (int i = 0; i < STEPS; i++) {
        float t = (float(i) + 0.5) * stepSize;
        vec3 p = ro + rayDir * t;
        float h = max(length(p) - PLANET_RADIUS, 0.0);

        float dR = exp(-h / H_RAYLEIGH) * stepSize;
        float dM = exp(-h / H_MIE) * stepSize;
        float dO = ozoneDensity(h) * stepSize;
        optDepth += vec3(dR, dM, dO);

        vec3 sunOD = opticalDepthToSpace(p, normalize(vec3(sunDir.x, max(sunDir.y, -0.02), sunDir.z)));
        vec3 attn = computeTransmittance(optDepth + sunOD);

        totalR += dR * attn;
        totalM += dM * attn;

        // Isotropic 2nd-order multiple scattering term (prevents dark horizon at sunset)
        vec3 viewTrans = computeTransmittance(optDepth);
        totalMS += (dR * BETA_RAYLEIGH + dM * BETA_MIE * 0.5) * viewTrans * 0.22;
    }

    vec3 sunRadiance = vec3(18.0) * SUN_INTENSITY * sunVis;
    vec3 sky = (totalR * BETA_RAYLEIGH * phaseR + totalM * BETA_MIE * miePhaseCombined) * sunRadiance;

    // Multi-scattering fill (gives rich twilight blue & warm horizon bounce)
    vec3 msColor = mix(vec3(0.28, 0.48, 0.92), vec3(0.95, 0.55, 0.32), smoothstep(0.22, -0.02, sunDir.y));
    sky += totalMS * msColor * 3.8 * smoothstep(-0.18, 0.15, sunDir.y);

    // Night sky Rayleigh airglow & subtle phase-accurate lunar atmospheric halo
    float nightFactor = smoothstep(0.06, -0.14, sunDir.y);
    float moonPhaseLit = getMoonPhaseFraction(sunDir, moonDir);
    float cosMoon = dot(rd, moonDir);
    // Soft, realistic lunar corona (scales with phase so crescents don't have a huge glow!)
    float moonHaloWide  = henyeyGreensteinPhase(cosMoon, 0.68) * 0.14;
    float moonHaloTight = pow(saturate(cosMoon), 64.0) * 0.18;
    vec3 nightBase = mix(vec3(0.010, 0.018, 0.038), vec3(0.004, 0.008, 0.020), saturate(rd.y * 1.5));
    vec3 moonGlow = vec3(0.18, 0.27, 0.46) * (moonHaloWide + moonHaloTight)
                  * smoothstep(-0.04, 0.16, moonDir.y) * (0.12 + 0.88 * moonPhaseLit) * MOON_INTENSITY;
    sky += (nightBase + moonGlow) * (0.30 + 0.70 * nightFactor);

    // Rain / overcast atmospheric desaturation & darkening
    float skyLuma = luminance(sky);
    vec3 overcastCol = mix(vec3(0.26, 0.30, 0.35), vec3(0.012, 0.015, 0.022), nightFactor) * max(skyLuma * 1.4, 0.05);
    sky = mix(sky, overcastCol, rainStrength * 0.78);

    // Seamless misty atmospheric horizon below rd.y = 0 (matches mountain-top distance fog cleanly!)
    if (rd.y < 0.0) {
        float dayF = smoothstep(-0.10, 0.25, sunDir.y);
        float duskF = smoothstep(-0.10, 0.05, sunDir.y) * smoothstep(0.25, 0.05, sunDir.y);
        vec3 mistyHorizon = mix(vec3(0.012, 0.020, 0.042), vec3(0.38, 0.56, 0.80), dayF);
        mistyHorizon = mix(mistyHorizon, vec3(0.55, 0.34, 0.26), duskF * 0.55);
        mistyHorizon = mix(mistyHorizon, overcastCol, rainStrength * 0.78);
        float below = smoothstep(0.0, -0.18, rd.y);
        sky = mix(sky, mistyHorizon, below * 0.82);
    }

    if (includeCelestials && rd.y > -0.05) {
        float clearSky = (1.0 - rainStrength * 0.92) * smoothstep(-0.02, 0.08, rd.y);
        vec3 viewTrans = computeTransmittance(optDepth);

        // Compute Moon disc occlusion mask early so stars behind the Moon are properly occluded
        const float MOON_ANGULAR_RAD = 0.0245; // Natural ~1.4 deg visual radius
        float moonAngle = acos(clamp(dot(rd, moonDir), -1.0, 1.0));
        float moonDisc = smoothstep(MOON_ANGULAR_RAD, MOON_ANGULAR_RAD * 0.94, moonAngle);

        // Physical Solar Disc + Seamless Multi-Scale Inner Solar Corona (no hard pasted-on sticker edge!)
        float sunCos = dot(rd, sunDir);
        float sunAngle = acos(clamp(sunCos, -1.0, 1.0));
        float sunCore   = smoothstep(0.022, 0.008, sunAngle);
        float sunInner  = exp(-sunAngle * 52.0) * 14.0;
        float sunCorona = exp(-sunAngle * 16.0) * 1.45;
        vec3 sunWarmth  = mix(vec3(1.0, 0.95, 0.86), vec3(1.0, 0.62, 0.30), smoothstep(0.25, 0.0, sunDir.y));
        sky += (sunCore * 95.0 + sunInner + sunCorona) * sunWarmth * viewTrans * SUN_INTENSITY * clearSky;

        // Stars, Milky Way & Aurora at night (only appear after sunset, occluded behind Moon disc)
        float starNightMask = smoothstep(-0.02, -0.15, sunDir.y);
        if (starNightMask > 0.01) {
            float starVis = starNightMask * clearSky * smoothstep(0.02, 0.25, rd.y) * (1.0 - moonDisc);

            // Smoothly rotating celestial sphere frame (locked to Earth's tilted rotation pole & Sun's continuous orbit)
            float rotRad = radians(sunPathRotation);
            vec3 celPole = normalize(vec3(0.0, sin(rotRad), cos(rotRad)));
            vec3 celX    = normalize(sunDir - celPole * dot(sunDir, celPole));
            vec3 celY    = normalize(cross(celPole, celX));
            vec3 celestialDir = normalize(vec3(dot(rd, celX), dot(rd, celY), dot(rd, celPole)));

#ifdef STARS_ENABLED
            vec3 starDir = celestialDir;
            vec3 cell = floor(starDir * 290.0);
            float rnd = hash13(cell);
            if (rnd > 0.991) {
                vec3 cellCenter = normalize(cell + 0.5 + (hash33(cell) - 0.5) * 0.65);
                float d = length(starDir - cellCenter) * 290.0;
                float starCore = exp(-d * d * 8.5);
                float mag = pow((rnd - 0.991) / 0.009, 2.6);
                float twinkle = 0.72 + 0.28 * sin(frameTimeCounter * 2.8 + rnd * 250.0);
                vec3 starTemp = blackbodyColor(mix(3800.0, 11000.0, hash13(cell + 19.3)));
                sky += starTemp * starCore * mag * twinkle * 3.2 * starVis;
            }
#endif

#ifdef MILKY_WAY
            // Seamless 3D Galactic Plane Milky Way rotating with the celestial sphere!
            vec3 galNormal = normalize(vec3(0.45, 0.58, 0.68));
            float galDist = abs(dot(celestialDir, galNormal));
            float band = exp(-galDist * galDist * 14.0);
            if (band > 0.01) {
                float dust1 = fbm3D(celestialDir * 3.8 + vec3(1.7, 4.2, 2.9), 4);
                float dust2 = fbm3D(celestialDir * 8.5 + vec3(6.1, 1.3, 8.4), 3);
                float rift = exp(-galDist * galDist * 85.0) * smoothstep(0.32, 0.68, dust2);
                vec3 mwCore = mix(vec3(0.08, 0.11, 0.22), vec3(0.22, 0.18, 0.28), dust1);
                float mwIntensity = band * smoothstep(0.28, 0.78, dust1) * (1.0 - rift * 0.72);
                sky += mwCore * mwIntensity * 0.14 * starVis;
            }
#endif

#ifdef AURORA_ENABLED
            // True 3D Volumetric Vertical-Curtain Aurora Borealis (16 altitude slices)
            if (rd.y > 0.04) {
                float t = frameTimeCounter * 0.045;
                vec3 auroraAccum = vec3(0.0);
                float horizonMask = smoothstep(0.04, 0.20, rd.y) * smoothstep(0.92, 0.30, rd.y);

                const int AU_SLICES = 16;
                const mat2 auRot = mat2(0.848, -0.530, 0.530, 0.848);

                for (int i = 0; i < AU_SLICES; i++) {
                    float h = (float(i) + 0.5) / float(AU_SLICES);
                    float altScale = 1.0 + h * 0.95;
                    vec2 p = (rd.xz / (rd.y + 0.25)) * altScale;

                    vec2 q = auRot * p * 0.48;
                    float bend = fbm2D(q * 0.65 + vec2(t * 0.5, -t * 0.25), 3) * 3.2;
                    float wave1 = sin(q.x * 1.25 + t * 1.2 + bend);
                    float ribbon1 = exp(-pow(abs(wave1 + q.y * 0.55) * 4.8, 1.8));

                    float wave2 = sin(q.x * 1.85 - t * 0.8 + bend * 0.75 + 2.4);
                    float ribbon2 = exp(-pow(abs(wave2 + q.y * 0.45 - 0.95) * 5.2, 1.8)) * 0.55;
                    float ribbon = saturate(ribbon1 + ribbon2);

                    float rays = 0.35 + 0.65 * valueNoise2D(vec2(q.x * 18.0 + t * 2.2, q.y * 2.5));
                    rays *= 0.60 + 0.40 * sin(q.x * 30.0 + bend * 2.0 + t * 3.0);

                    float verticalProfile = smoothstep(0.0, 0.10, h) * pow(1.0 - h, 2.1);

                    vec3 lowCol  = vec3(0.05, 1.00, 0.48);
                    vec3 midCol  = vec3(0.06, 0.68, 0.82);
                    vec3 highCol = vec3(0.58, 0.14, 0.85);
                    vec3 sliceCol = mix(lowCol, midCol, smoothstep(0.08, 0.42, h));
                    sliceCol = mix(sliceCol, highCol, smoothstep(0.40, 0.88, h));

                    auroraAccum += sliceCol * ribbon * rays * verticalProfile;
                }

                vec2 macroUV = rd.xz / (rd.y + 0.28);
                float curtainPatch = smoothstep(0.28, 0.72, fbm2D(macroUV * 0.38 + vec2(t * 0.15, 0.0), 3));
                sky += (auroraAccum / float(AU_SLICES)) * 3.8 * curtainPatch * horizonMask * starVis;
            }
#endif
        }

        // =====================================================================
        // Physical 3D Spherical Moon with Real Sun-Lit Lunar Phases & Earthshine
        // Visible naturally both at night AND in the daytime blue sky!
        // =====================================================================
        if (moonDisc > 0.001) {
            vec3 mUpRef = abs(moonDir.y) < 0.99 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0);
            vec3 mRight = normalize(cross(mUpRef, moonDir));
            vec3 mUp    = normalize(cross(moonDir, mRight));

            vec3 offsetVec = rd - moonDir * dot(rd, moonDir);
            vec2 localXY = vec2(dot(offsetVec, mRight), dot(offsetVec, mUp)) / MOON_ANGULAR_RAD;
            float r2 = dot(localXY, localXY);
            float localZ = sqrt(max(1.0 - r2, 0.0));

            // 3D outward surface normal on the lunar sphere (in world space)
            vec3 moonNormal = normalize(mRight * localXY.x + mUp * localXY.y - moonDir * localZ);

            // Procedural lunar topography: dark basalt Maria + bright cratered highlands
            vec3 sphereCoord = vec3(localXY, localZ);
            float mariaMask = fbm3D(sphereCoord * 2.1 + vec3(1.4, 2.7, 0.8), 4);
            float highlands = fbm3D(sphereCoord * 6.5 + vec3(5.2, 1.1, 3.9), 4);
            float craters   = fbm3D(sphereCoord * 15.0 + vec3(2.8, 7.3, 4.1), 3);

            // Procedural circular lunar craters (bowl-shaped depressions + raised mountain rims)
            vec2 cUV = localXY * 4.2;
            float craterHeight = 0.0;
            for (int cLayer = 0; cLayer < 2; cLayer++) {
                float cScale = (cLayer == 0) ? 1.0 : 2.3;
                float cAmp   = (cLayer == 0) ? 0.65 : 0.35;
                vec2 pC = cUV * cScale + float(cLayer) * vec2(3.7, 5.1);
                vec2 iC = floor(pC);
                vec2 fC = fract(pC);
                for (int cy = -1; cy <= 1; cy++) {
                    for (int cx = -1; cx <= 1; cx++) {
                        vec2 g = vec2(float(cx), float(cy));
                        vec2 r = hash22(iC + g);
                        if (r.x > 0.42) {
                            vec2 center = g + 0.2 + 0.6 * r;
                            float rad = mix(0.16, 0.34, fract(r.x * 9.3));
                            float d = length(fC - center) / rad;
                            // Bowl depression inside + subtle raised ring rim around d ~ 1.0
                            float bowl = -smoothstep(1.0, 0.35, d) * 0.55;
                            float rim  = exp(-pow((d - 0.96) / 0.16, 2.0)) * 0.45;
                            craterHeight += (bowl + rim) * cAmp;
                        }
                    }
                }
            }

            // Subtle terminator relief from circular craters & mountain rings (keeps crescent arc clean!)
            vec3 litNormal = normalize(moonNormal + (mRight * dFdx(craterHeight) + mUp * dFdy(craterHeight)) * 5.5);
            // Clamp normal perturbation gently so the outer crescent curve never looks chewed-up
            litNormal = normalize(mix(moonNormal, litNormal, 0.38));

            vec3 mariaCol    = vec3(0.44, 0.45, 0.49);
            vec3 highlandCol = vec3(0.92, 0.91, 0.88);
            vec3 moonAlbedo  = mix(mariaCol, highlandCol, smoothstep(0.36, 0.66, mariaMask));
            moonAlbedo *= 0.92 + 0.12 * highlands + craterHeight * 0.08;

            // Real physical Sun illumination with delicate crater shadows right along the terminator!
            float baseNdotL = dot(moonNormal, sunDir);
            float litNdotL  = max(dot(litNormal, sunDir), 0.0);
            float NdotV = max(localZ, 0.08);
            float lommelSeeliger = pow(litNdotL, 0.88) / max(litNdotL + NdotV * 0.55, 0.001);
            lommelSeeliger *= smoothstep(-0.02, 0.04, baseNdotL);
            float limbSoft = smoothstep(0.0, 0.35, localZ);

            // Ultra-subtle whisper of Earthshine on the unlit dark side (melts naturally into the night sky!)
            vec3 earthshine = vec3(0.0035, 0.0055, 0.011) * nightFactor * limbSoft;

            // Radiant creamy-silver sunlit crescent (catches gentle lens bloom just like real night photography!)
            vec3 moonLit = moonAlbedo * (lommelSeeliger * vec3(1.06, 1.02, 0.94) * 3.6 * MOON_INTENSITY + earthshine);

            // Atmospheric transmittance naturally blends daytime Moon into the blue sky!
            sky += moonDisc * moonLit * viewTrans * clearSky;
        }
    }

    return max(sky, vec3(0.0));
#endif
}

// Fast hemisphere ambient irradiance from physical sky
vec3 computeSkyAmbient(vec3 normal, vec3 sunDir, vec3 moonDir, float rainStrength) {
#ifdef DIMENSION_NETHER
    return mix(vec3(0.14, 0.04, 0.025), vec3(0.24, 0.07, 0.035), normal.y * 0.5 + 0.5);
#elif defined(DIMENSION_END)
    return mix(vec3(0.045, 0.025, 0.085), vec3(0.11, 0.06, 0.19), normal.y * 0.5 + 0.5);
#else
    float dayFactor = smoothstep(-0.10, 0.25, sunDir.y);
    float twilight  = smoothstep(-0.12, 0.04, sunDir.y) * smoothstep(0.28, 0.04, sunDir.y);

    vec3 dayZenith   = vec3(0.20, 0.42, 0.88);
    vec3 dayHorizon  = vec3(0.48, 0.64, 0.88);
    vec3 duskHorizon = vec3(0.68, 0.34, 0.20);
    vec3 nightSky    = vec3(0.018, 0.030, 0.065);

    vec3 zenith  = mix(nightSky, dayZenith, dayFactor);
    vec3 horizon = mix(nightSky * 1.4, dayHorizon, dayFactor);
    horizon = mix(horizon, duskHorizon, twilight * 0.75);

    vec3 groundBounce = mix(horizon * 0.22, vec3(0.12, 0.14, 0.10) * dayFactor + nightSky * 0.3, 0.5);

    float upMask = saturate(normal.y * 0.5 + 0.5);
    vec3 amb = mix(groundBounce, mix(horizon, zenith, saturate(normal.y)), upMask);

    // Rain desaturation
    vec3 rainAmb = vec3(luminance(amb)) * vec3(0.88, 0.93, 1.0) * 0.65;
    return mix(amb, rainAmb, rainStrength * 0.75);
#endif
}

#endif
