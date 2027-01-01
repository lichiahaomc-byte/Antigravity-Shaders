#version 330 compatibility

#include "/lib/settings.glsl"

uniform sampler2D tex;

in vec2 vTexCoord;
in vec4 vColor;
flat in int vMatId;

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 shadowColorOut;

void main() {
    // Do not let water cast opaque shadows (allows underwater sunlight & caustics)
    if (vMatId == MAT_WATER) discard;

    vec4 albedo = texture2D(tex, vTexCoord) * vec4(vColor.rgb, 1.0);
    if (albedo.a < 0.1) discard;

    shadowColorOut = vec4(albedo.rgb, albedo.a);
}
