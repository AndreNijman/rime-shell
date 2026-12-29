#version 440
#extension GL_GOOGLE_include_directive : enable
// A film's brightness, straight from the raw frame in one step: the pixel's colours as in full.frag, then the tables.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, size, levels, red, wb, m0, m1, m2, tables; } u;
#include "tone.glsl"
#include "film.glsl"
#include "bayer.glsl"
void main() { colour = vec4(filmed(bayer(ivec2(at * u.size.xy)), at).r, 0.0, 0.0, 1.0); }
