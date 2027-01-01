#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"
#include "/lib/waving.glsl"

attribute vec4 mc_Entity;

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
flat out int vMatId;

int mapBlockId(float id) {
    int i = int(id + 0.5);
    if (i >= 10001 && i <= 10012) return i - 10000;
    return MAT_GLASS;
}

void main() {
    vTexCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vLmCoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    vColor    = gl_Color;
    vMatId    = mapBlockId(mc_Entity.x);

    vec4 viewPos = gl_ModelViewMatrix * gl_Vertex;
    vec4 playerPos = gbufferModelViewInverse * viewPos;
    vec3 worldPos = playerPos.xyz + cameraPosition;

    if (vMatId == MAT_WATER) {
        playerPos.xyz += computeVertexWaveOffset(worldPos, vMatId, 1.0, frameTimeCounter, rainStrength);
        viewPos = gbufferModelView * playerPos;
    }

    vec3 normalView = normalize(gl_NormalMatrix * gl_Normal);
    vNormalWorld = normalize(mat3(gbufferModelViewInverse) * normalView);

    gl_Position = gl_ProjectionMatrix * viewPos;

#ifdef TAA_ENABLED
    vec2 jitter = halton23(frameCounter) / vec2(viewWidth, viewHeight) * 1.2;
    gl_Position.xy += jitter * gl_Position.w;
#endif
}
