// Raw as the receiver writes it. RAW8: a byte for each pixel. Otherwise packed 10 bit: four high bytes, then a byte with
// the low bits of all four.
layout(binding = 1) uniform highp sampler2D frame;
#ifdef RAW8
float raw(ivec2 p) { return (texelFetch(frame, clamp(p, ivec2(0), ivec2(u.size.xy) - 1), 0).r * 255.0 - u.levels.x) * u.levels.y; }
#else
float raw(ivec2 p)
{
    p = clamp(p, ivec2(0), ivec2(u.size.xy) - 1);
    int group = p.x >> 2, i = p.x & 3;
    float high = texelFetch(frame, ivec2(group * 5 + i, p.y), 0).r * 255.0;
    int low = int(texelFetch(frame, ivec2(group * 5 + 4, p.y), 0).r * 255.0 + 0.5);
    return (floor(high + 0.5) * 4.0 + float((low >> (i * 2)) & 3) - u.levels.x) * u.levels.y;
}
#endif
// For pixels further off, where the two low bits are lost in the noise: one look less.
#if defined(LEAN) && !defined(RAW8)
float faint(ivec2 p)
{
    p = clamp(p, ivec2(0), ivec2(u.size.xy) - 1);
    return (texelFetch(frame, ivec2((p.x >> 2) * 5 + (p.x & 3), p.y), 0).r * 1020.0 + 1.5 - u.levels.x) * u.levels.y;
}
#else
#define faint raw
#endif
// Kept as square roots: noise is even in them, and ten bits are enough. A little under black is kept too.
vec4 kept(vec3 v) { return vec4(sqrt(clamp((v + 0.004) / 1.004, 0.0, 1.0)), 1.0); }
