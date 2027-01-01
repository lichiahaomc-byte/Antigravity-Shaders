#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/waving.glsl"

attribute vec4 mc_Entity;
attribute vec2 mc_midTexCoord;
attribute vec4 at_tangent;

uniform mat4 gbufferModelView;
uniform mat4 gbufferModelViewInverse;
uniform vec3 cameraPosition;
uniform float frameTimeCounter;
uniform float rainStrength;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

out vec2 vTexCoord;
out vec2 vLmCoord;
out vec4 vColor;
out vec3 vNormalWorld;
out vec3 vTangentWorld;
out vec3 vBitangentWorld;
out vec3 vPlayerPos;
out vec2 vMidTexCoord;
out vec2 vTileHalfSize;
flat out int vMatId;

int mapBlockId(float id) {
    int i = int(id + 0.5);
    if (i >= 10001 && i <= 10012) return i - 10000;
    return MAT_DEFAULT;
}

void main() {
    vTexCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vLmCoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    vColor    = gl_Color;
    vMatId    = mapBlockId(mc_Entity.x);

    vMidTexCoord  = mc_midTexCoord;
    vTileHalfSize = abs(vTexCoord - mc_midTexCoord);

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec4 playerPos = gbufferModelViewInverse * viewPos;
    vec3 worldPos = playerPos.xyz + cameraPosition;

    float isTop = step(gl_MultiTexCoord0.y, mc_midTexCoord.y);
    if (vMatId == MAT_FOLIAGE || vMatId == MAT_FOLIAGE_TOP || vMatId == MAT_LEAVES) {
        playerPos.xyz += computeVertexWaveOffset(worldPos, vMatId, isTop, frameTimeCounter, rainStrength);
        viewPos = gbufferModelView * playerPos;
    }

    vPlayerPos = playerPos.xyz;

    // World-space TBN basis
    mat3 mvInv3 = mat3(gbufferModelViewInverse);
    vec3 normalView  = normalize(gl_NormalMatrix * gl_Normal);
    vec3 tangentView = normalize(gl_NormalMatrix * at_tangent.xyz);
    vec3 bitangentView = cross(normalView, tangentView) * sign(at_tangent.w);

    vNormalWorld    = normalize(mvInv3 * normalView);
    vTangentWorld   = normalize(mvInv3 * tangentView);
    vBitangentWorld = normalize(mvInv3 * bitangentView);

    gl_Position = gl_ProjectionMatrix * viewPos;

#ifdef TAA_ENABLED
    vec2 jitter = halton23(frameCounter) / vec2(viewWidth, viewHeight) * 1.2;
    gl_Position.xy += jitter * gl_Position.w;
#endif
}
