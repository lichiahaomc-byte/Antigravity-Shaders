#version 330 compatibility

#include "/lib/settings.glsl"
#include "/lib/util.glsl"

uniform mat4 gbufferModelViewInverse;
uniform float viewWidth;
uniform float viewHeight;
uniform int frameCounter;

out vec2 vTexCoord;
out vec2 vLmCoord;
out vec4 vColor;
out vec3 vNormalWorld;

void main() {
    vTexCoord = (gl_TextureMatrix[0] * gl_MultiTexCoord0).xy;
    vLmCoord  = (gl_TextureMatrix[1] * gl_MultiTexCoord1).xy;
    vColor    = gl_Color;

    vec3 normalView = normalize(gl_NormalMatrix * gl_Normal);
    vNormalWorld = normalize(mat3(gbufferModelViewInverse) * normalView);

    gl_Position = ftransform();

#ifdef TAA_ENABLED
    vec2 jitter = halton23(frameCounter) / vec2(viewWidth, viewHeight) * 1.2;
    gl_Position.xy += jitter * gl_Position.w;
#endif
}
