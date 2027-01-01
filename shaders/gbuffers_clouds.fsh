#version 330 compatibility

/* RENDERTARGETS: 0 */
layout(location = 0) out vec4 outColor;

void main() {
    // Completely discard vanilla Minecraft blocky clouds (replaced by our 3D volumetric clouds)
    discard;
}
