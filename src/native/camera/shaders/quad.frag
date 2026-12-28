#version 440
#extension GL_GOOGLE_include_directive : enable
// One colour for every four pixels: enough for a screen, and cheap.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, size, levels, red; } u;
#include "raw.glsl"
void main()
{
    ivec2 q = ivec2(at * floor(u.size.xy * 0.5)) * 2, r = ivec2(u.red.xy);
    colour = kept(vec3(raw(q + r), 0.5 * (raw(q + ivec2(1 - r.x, r.y)) + raw(q + ivec2(r.x, 1 - r.y))), raw(q + 1 - r)));
}
