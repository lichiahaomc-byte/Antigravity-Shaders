#version 330 compatibility

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

void main() {
    // Discard Distant Horizons generic clouds so they never clip beneath our volumetric clouds
    discard;
}
