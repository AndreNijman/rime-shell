#version 440
#extension GL_GOOGLE_include_directive : enable
// Every pixel's three colours, for film and for zoom: Malvar, He and Cutler, "High-quality linear interpolation for
// demosaicing of Bayer-patterned color images", 2004.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, size, levels, red; } u;
#include "raw.glsl"
void main()
{
    ivec2 p = ivec2(at * u.size.xy);
    float c = raw(p);
    float n = raw(p + ivec2(0, -1)), s = raw(p + ivec2(0, 1)), w = raw(p + ivec2(-1, 0)), e = raw(p + ivec2(1, 0));
    float nn = raw(p + ivec2(0, -2)), ss = raw(p + ivec2(0, 2)), ww = raw(p + ivec2(-2, 0)), ee = raw(p + ivec2(2, 0));
    float d = raw(p + ivec2(-1, -1)) + raw(p + ivec2(1, -1)) + raw(p + ivec2(-1, 1)) + raw(p + ivec2(1, 1));
    float far = nn + ss + ww + ee;
    ivec2 k = (p + ivec2(u.red.xy)) & 1;      // 0,0 on red, 1,1 on blue
    vec3 o;
    if (k.x == k.y) {
        float g = (4.0 * c + 2.0 * (n + s + w + e) - far) / 8.0, x = (6.0 * c + 2.0 * d - 1.5 * far) / 8.0;
        o = k.x == 0 ? vec3(c, g, x) : vec3(x, g, c);
    } else {
        float across = (5.0 * c + 4.0 * (w + e) - d - (ww + ee) + 0.5 * (nn + ss)) / 8.0, down = (5.0 * c + 4.0 * (n + s) - d - (nn + ss) + 0.5 * (ww + ee)) / 8.0;
        o = k.y == 0 ? vec3(across, c, down) : vec3(down, c, across);
    }
    colour = kept(o);
}
