#version 330 compatibility

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

void main() {
    // Vanilla sun/moon textures are replaced by physical celestial bodies in deferred.fsh
    discard;
}
