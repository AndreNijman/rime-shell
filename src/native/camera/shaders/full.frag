#version 440
#extension GL_GOOGLE_include_directive : enable
// Every pixel's three colours, for zoom and for noisy films.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, size, levels, red; } u;
#include "bayer.glsl"
void main()
{
    colour = kept(bayer(ivec2(at * u.size.xy)));
}
