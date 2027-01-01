#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/shadows.glsl"
#include "/lib/waving.glsl"

attribute vec4 mc_Entity;
attribute vec2 mc_midTexCoord;

uniform mat4 shadowModelView;
uniform mat4 shadowModelViewInverse;
uniform mat4 shadowProjection;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float rainStrength;

out vec2 vTexCoord;
out vec4 vColor;
flat out int vMatId;

int mapBlockId(float id) {
    int i = int(id + 0.5);
    if (i >= 10001 && i <= 10012) return i - 10000;
    return MAT_DEFAULT;
}

void main() {
    vTexCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vColor = gl_Color;
    vMatId = mapBlockId(mc_Entity.x);

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec4 playerPos = shadowModelViewInverse * viewPos;
    vec3 worldPos = playerPos.xyz + cameraPosition;

    float isTop = step(gl_MultiTexCoord0.y, mc_midTexCoord.y);
    if (vMatId == MAT_FOLIAGE || vMatId == MAT_FOLIAGE_TOP || vMatId == MAT_LEAVES) {
        playerPos.xyz += computeVertexWaveOffset(worldPos, vMatId, isTop, frameTimeCounter, rainStrength);
    }

    vec4 clipPos = gl_ProjectionMatrix * (shadowModelView * playerPos);
    float distort = getShadowDistortFactor(clipPos.xy / clipPos.w);
    clipPos.xy /= distort;
    clipPos.z *= 0.2;

    gl_Position = clipPos;
}
