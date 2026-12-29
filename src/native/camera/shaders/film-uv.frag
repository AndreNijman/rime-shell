#version 440
#extension GL_GOOGLE_include_directive : enable
// A film's colour differences, one for four pixels, from the picture quad.frag has made for the screen.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, size, levels, red, wb, m0, m1, m2, tables; } u;
layout(binding = 1) uniform sampler2D light;
#include "tone.glsl"
#include "film.glsl"
void main() { vec3 v = texture(light, at).rgb; colour = vec4(filmed(v * v * 1.004 - 0.004).gb, 0.0, 1.0); }
