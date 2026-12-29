#version 440
#extension GL_GOOGLE_include_directive : enable
// A film's table of colours, made when the look changes: from toned light (square roots of up to 4, blue from tile to
// tile) to brightness and colour differences as a film keeps them, with the look in it. So a look costs a film nothing.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, tone, table, cube, cubeScale; } u;      // table: tiles' size
layout(binding = 1) uniform sampler2D look;
#include "tone.glsl"
vec3 through(vec3 c)
{
    float n = u.cube.x;
    vec3 p = clamp((c - u.cube.yzw) * u.cubeScale.xyz, 0.0, 1.0) * (n - 1.0);
    float b = min(floor(p.b), n - 2.0);
    vec2 q = vec2((p.r + 0.5) / (n * n), (p.g + 0.5) / n);
    return mix(texture(look, q + vec2(b / n, 0.0)).rgb, texture(look, q + vec2((b + 1.0) / n, 0.0)).rgb, p.b - b);
}
void main()
{
    float n = u.table.x;
    vec2 p = floor(at * vec2(n * n, n));
    vec3 c = vec3(mod(p.x, n), p.y, floor(p.x / n)) / (n - 1.0);
    c *= 4.0 * c;
    c = finished(c, dot(c, kLum));
    if (u.cube.x > 1.5) c = clamp(mix(c, through(c), u.tone.w), 0.0, 1.0);
    float y = dot(c, kLum);
    colour = vec4(vec3(16.0 + 219.0 * y, 128.0 + 224.0 * vec2((c.b - y) / 1.8556, (c.r - y) / 1.5748)) / 255.0, 1.0);
}
