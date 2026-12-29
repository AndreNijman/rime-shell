#version 440
#extension GL_GOOGLE_include_directive : enable
// A film's table of tones, made once a frame: from a pixel's brightness (across) and that round about (down), both as
// square roots of up to 2, to what its light is multiplied by. live.frag works this out for every pixel, which is too
// much for 4K.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, tone, table; } u;
#include "tone.glsl"
void main()
{
    vec2 p = floor(at * u.table.xy) / (u.table.xy - 1.0), v = max(2.0 * p * p, 1e-6);
    colour = vec4(toned(v.x, v.y, u.tone.xyz) / v.x, 0.0, 0.0, 1.0);
}
