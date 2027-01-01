#version 440
// Noise taken out of films and of the live picture, also where things move. Each pixel is averaged with what it was in the
// pictures before, followed to where it was then, for as long as it still looks the same. Where it doesn't, it is averaged
// with those neighbours that differ by no more than noise.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block {
    vec4 flip;
    vec4 how;                         // at most so many pictures, how strongly, whether there is one before, what brings its brightness to this one's
    vec4 hiss0, hiss1;                // noise's variance at eight brightnesses from dark to light
    vec4 from;                        // neighbours so many pixels apart: where colours were filled in, those beside a pixel share its noise; 1: noise goes by each colour's brightness, not by all three's
} u;
layout(binding = 1) uniform highp sampler2D now;
layout(binding = 2) uniform highp sampler2D before;       // alpha: how many pictures it is made of, in sixty-fourths
layout(binding = 3) uniform highp sampler2D motion;
const vec3 kLight = vec3(0.3, 0.6, 0.1);

float hiss(float v)
{
    float p = clamp(v, 0.0, 1.0) * 7.0; int i = int(min(p, 6.0)); float f = p - float(i);
    float a = i < 4 ? u.hiss0[i] : u.hiss1[i - 4], b = i < 3 ? u.hiss0[i + 1] : u.hiss1[i - 3];
    return mix(a, b, f);
}
// Sharper than the two nearest pixels' mean: what is taken from the last picture thirty times over must not get softer each
// time. Catmull and Rom's curve in nine looks.
vec4 sharp(vec2 p, vec2 size)
{
    highp vec2 q = p * size, c = floor(q - 0.5) + 0.5, f = q - c;
    vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f)), w1 = 1.0 + f * f * (1.5 * f - 2.5), w2 = f * (0.5 + f * (2.0 - 1.5 * f)), w3 = f * f * (0.5 * f - 0.5), w12 = w1 + w2;
    highp vec2 a = (c - 1.0) / size, b = (c + w2 / w12) / size, d = (c + 2.0) / size;
    return texture(before, vec2(b.x, a.y)) * (w12.x * w0.y) + texture(before, vec2(a.x, b.y)) * (w0.x * w12.y) + texture(before, b) * (w12.x * w12.y)
        + texture(before, vec2(d.x, b.y)) * (w3.x * w12.y) + texture(before, vec2(b.x, d.y)) * (w12.x * w3.y)
        + texture(before, a) * (w0.x * w0.y) + texture(before, vec2(d.x, a.y)) * (w3.x * w0.y) + texture(before, vec2(a.x, d.y)) * (w0.x * w3.y) + texture(before, d) * (w3.x * w3.y);
}
void main()
{
    ivec2 whole = textureSize(now, 0), p = clamp(ivec2(at * vec2(whole)), ivec2(0), whole - 1), last = whole - 1;
    highp vec2 size = vec2(whole), one = 1.0 / size;
    int apart = int(u.from.x);
    vec3 c = texelFetch(now, p, 0).rgb, mean = c, nine[9];
    for (int i = 0; i < 9; i++) nine[i] = texelFetch(now, clamp(p + apart * ivec2(i % 3 - 1, i / 3 - 1), ivec2(0), last), 0).rgb;
    for (int i = 0; i < 9; i++) if (i != 4) mean += nine[i];
    mean /= 9.0;
    float var = (u.from.y < 0.5 ? hiss(dot(mean, kLight)) : (hiss(mean.r) + hiss(mean.g) + hiss(mean.b)) / 3.0) * u.how.y;
    // One picture alone: the neighbours' mean, and back towards the pixel by as much as they differ more than noise does.
    vec3 sum = c, square = c * c;
    float weight = 1.0;
    for (int i = 0; i < 16; i++) {
        ivec2 o = i < 9 ? ivec2(i % 3 - 1, i / 3 - 1) : i < 13 ? ivec2(i == 9 ? -2 : i == 10 ? 2 : 0, i == 11 ? -2 : i == 12 ? 2 : 0) : ivec2(0);
        if (o == ivec2(0)) continue;
        vec3 v = i < 9 ? nine[i] : texelFetch(now, clamp(p + apart * o, ivec2(0), last), 0).rgb, d = v - c;
        float w = exp(-max(dot(d, d) / (6.0 * var + 1e-9) - 1.0, 0.0));
        sum += w * v; square += w * v * v; weight += w;
    }
    sum /= weight;
    vec3 spread = max(square / weight - sum * sum, 0.0);
    float much = dot(spread, vec3(1.0 / 3.0)) * weight / max(weight - 1.0, 1.0);
    vec3 near = mix(sum, c, clamp(1.0 - 1.1 * var / max(much, 1e-9), 1.0 / weight, 1.0));

    // Squares meet where things do: of the nearest two answers the one that fits this very place is taken.
    highp vec2 m = vec2(textureSize(motion, 0)), g = at * m - 0.5, f = fract(g);
    highp vec2 v0 = textureLod(motion, at, 0.0).xy;
    highp vec2 v1 = textureLod(motion, at + vec2(f.x < 0.5 ? 0.6 : -0.6, 0.0) / m, 0.0).xy;
    highp vec2 v2 = textureLod(motion, at + vec2(0.0, f.y < 0.5 ? 0.6 : -0.6) / m, 0.0).xy;
    highp vec2 q = at + v0;
    vec3 olds = vec3(0.0);
    highp float best = 1e9;
    for (int i = 0; i < 3; i++) {
        highp vec2 t = at + (i == 0 ? v0 : i == 1 ? v1 : v2);
        if (i > 0 && all(lessThan(abs(t - q) * size, vec2(0.25)))) continue;
        vec3 o = vec3(0.0);
        for (int k = 0; k < 4; k++) o += 0.25 * texture(before, t + u.from.x * one * vec2(k % 2 == 0 ? -0.75 : 0.75, k < 2 ? -0.75 : 0.75)).rgb;
        o *= u.how.w;
        vec3 d = o - mean;
        highp float e = dot(d, d);
        if (e < best) { best = e; q = t; olds = o; }
    }
    if (u.how.z < 0.5 || any(lessThan(q, vec2(0.0))) || any(greaterThan(q, vec2(1.0)))) { colour = vec4(near, 1.0 / 64.0); return; }
    vec3 old = sharp(q, size).rgb * u.how.w;
    // Not beyond what is there: the sharp curve swings past an edge.
    float n0 = texture(before, q).a * 64.0;
    // How far the old picture is off beyond what noise explains: by the nine pixels' mean, which shows a changed light, and
    // pixel by pixel, which shows detail that isn't where it was. That and the noise still in it say what it is worth.
    highp float left = 1.0 / max(n0, 1.0), each = 0.0;
    for (int i = 0; i < 9; i++) { vec3 d = nine[i] - texture(before, q + u.from.x * vec2(i % 3 - 1, i / 3 - 1) * one).rgb * u.how.w; each += dot(d, d); }
    highp float off = max(best / 3.0 - var * (1.0 / 9.0 + 0.35 * left) * 2.0, each / 27.0 - var * 1.2 * (1.0 + 0.6 * left));
    float n = min(var / (var * left + max(off, 0.0) * 1.3 + 1e-9), u.how.x);
    vec3 fresh = mix(near, c, clamp(n / 4.0, 0.0, 1.0));
    colour = vec4(clamp(mix(old, fresh, 1.0 / (1.0 + n)), 0.0, 1.0), (n + 1.0) / 64.0);
}
