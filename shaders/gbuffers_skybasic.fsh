#version 330 compatibility

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

void main() {
    // Physical sky, stars, Milky Way, aurora, sun & moon are rendered procedurally in deferred.fsh
    outColor = vec4(0.0);
}
