#version 440
#extension GL_GOOGLE_include_directive : enable
// A film's brightness, or its colour differences (one for four pixels), from a picture that is there already: turned, cut
// and with its noise taken out as the screen's is.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, across, down, wb, m0, m1, m2, tables, part; } u;      // part: 1 for colour
layout(binding = 1) uniform sampler2D light;
#include "tone.glsl"
#include "film.glsl"
void main()
{
    vec2 p = vec2(dot(u.across.xyz, vec3(at, 1.0)), dot(u.down.xyz, vec3(at, 1.0)));
    vec3 v = texture(light, p).rgb, c = filmed(v * v * 1.004 - 0.004, p);
    colour = u.part.x > 0.5 ? vec4(c.gb, 0.0, 1.0) : vec4(c.r, 0.0, 0.0, 1.0);
}
