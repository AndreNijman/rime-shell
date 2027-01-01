#version 440
// What averaging over time leaves of the noise, for the eye only: nothing of this is averaged again, so it never gets softer
// from picture to picture. Neighbours that differ by no more than the noise still there are taken together, and where they
// differ by more, each pixel is left nearly as it was.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block {
    vec4 flip;
    vec4 how;                         // how strongly; 1: noise goes by each colour's brightness; 1: brightness too, and everywhere
    vec4 hiss0, hiss1;                // noise's variance at eight brightnesses from dark to light
} u;
layout(binding = 1) uniform highp sampler2D picture;      // alpha: how many pictures it is made of, in sixty-fourths
const vec3 kLight = vec3(0.3, 0.6, 0.1);

float hiss(float v)
{
    float p = clamp(v, 0.0, 1.0) * 7.0; int i = int(min(p, 6.0)); float f = p - float(i);
    float a = i < 4 ? u.hiss0[i] : u.hiss1[i - 4], b = i < 3 ? u.hiss0[i + 1] : u.hiss1[i - 3];
    return mix(a, b, f);
}
void main()
{
    ivec2 whole = textureSize(picture, 0), p = clamp(ivec2(at * vec2(whole)), ivec2(0), whole - 1), last = whole - 1;
    highp vec4 c = texelFetch(picture, p, 0);
    highp vec3 sum = c.rgb, square = c.rgb * c.rgb;
    highp float var = (u.how.y < 0.5 ? hiss(dot(c.rgb, kLight)) : (hiss(c.r) + hiss(c.g) + hiss(c.b)) / 3.0) * u.how.x / max(c.a * 64.0, 1.0) + 1e-9;
    float weight = 1.0;
    for (int i = 0; i < 20; i++) {
        // Two rings of eight, two and four pixels out, and the four beside it.
        ivec2 o = i < 8 ? ivec2(i < 3 ? i - 1 : i < 6 ? i - 4 : i == 6 ? -1 : 1, i < 3 ? -1 : i < 6 ? 1 : 0) * 2
            : i < 16 ? ivec2(i < 11 ? i - 9 : i < 14 ? i - 12 : i == 14 ? -1 : 1, i < 11 ? -1 : i < 14 ? 1 : 0) * 4
            : ivec2(i == 16 ? -1 : i == 17 ? 1 : 0, i == 18 ? -1 : i == 19 ? 1 : 0);
        highp vec3 v = texelFetch(picture, clamp(p + o, ivec2(0), last), 0).rgb, d = v - c.rgb;
        float w = exp(-max(dot(d, d) / (6.0 * var) - 1.0, 0.0));
        sum += w * v; square += w * v * v; weight += w;
    }
    sum /= weight;
    highp vec3 spread = max(square / weight - sum * sum, 0.0);
    highp float much = dot(spread, vec3(1.0 / 3.0)) * weight / max(weight - 1.0, 1.0);
    highp vec3 by = (sum - c.rgb) * (1.0 - clamp(1.0 - 1.1 * var / max(much, 1e-9), 1.0 / weight, 1.0));
    // Detail is in the brightness, and the specks that catch the eye are in the colours. Where many pictures agree there is
    // nothing left to do.
    by -= dot(by, kLight) * (1.0 - u.how.z);
    colour = vec4(c.rgb + by * clamp(u.how.z + (9.0 - c.a * 64.0) / 6.0, 0.0, 1.0), 1.0);
}
