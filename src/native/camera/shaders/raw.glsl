// Packed 10 bit raw: four high bytes, then a byte with the low bits of all four.
layout(binding = 1) uniform highp sampler2D frame;
float raw(ivec2 p)
{
    p = clamp(p, ivec2(0), ivec2(u.size.xy) - 1);
    int group = p.x >> 2, i = p.x & 3;
    float high = texelFetch(frame, ivec2(group * 5 + i, p.y), 0).r * 255.0;
    int low = int(texelFetch(frame, ivec2(group * 5 + 4, p.y), 0).r * 255.0 + 0.5);
    return (floor(high + 0.5) * 4.0 + float((low >> (i * 2)) & 3) - u.levels.x) * u.levels.y;
}
// Kept as square roots: noise is even in them, and ten bits are enough. A little under black is kept too.
vec4 kept(vec3 v) { return vec4(sqrt(clamp((v + 0.004) / 1.004, 0.0, 1.0)), 1.0); }
