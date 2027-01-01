#version 440
// The last parts of a pixel: how far each square of a picture still is from where it was found in the one before, by what
// its slopes say of the difference (Lucas and Kanade). On all of the picture's pixels, against the one that has its noise
// taken out already.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block {
    vec4 flip;
    vec4 how;                         // what brings the old brightness to the new
} u;
layout(binding = 1) uniform highp sampler2D now;
layout(binding = 2) uniform highp sampler2D before;
layout(binding = 3) uniform highp sampler2D motion;
const vec3 kLight = vec3(0.3, 0.6, 0.1);
void main()
{
    highp vec2 size = vec2(textureSize(now, 0)), one = 1.0 / size, middle = (floor(at * size) + 0.5) * one;
    highp vec4 found = textureLod(motion, at, 0.0);
    if (found.w < 0.5) { colour = vec4(found.xyz, 1.0); return; }      // the hand's own way is known better than this
    highp vec2 by = found.xy;
    vec3 old = kLight * u.how.x;
    for (int round = 0; round < 2; round++) {
        highp float xx = 0.0, xy = 0.0, yy = 0.0, ex = 0.0, ey = 0.0;
        for (int y = -5; y < 5; y++) for (int x = -5; x < 5; x++) {
            // Every second pixel, seen through a small lens that is soft enough for the noise.
            highp vec2 p = middle + (vec2(x, y) * 2.0 + 1.0) * one, q = p + by;
            highp float l = dot(textureLod(before, q - vec2(one.x, 0.0), 0.0).rgb, old), r = dot(textureLod(before, q + vec2(one.x, 0.0), 0.0).rgb, old);
            highp float t = dot(textureLod(before, q - vec2(0.0, one.y), 0.0).rgb, old), b = dot(textureLod(before, q + vec2(0.0, one.y), 0.0).rgb, old);
            highp vec2 h = 0.5 * one;
            highp float n = 0.25 * dot(textureLod(now, p + vec2(one.x, 0.0), 0.0).rgb + textureLod(now, p - vec2(one.x, 0.0), 0.0).rgb + textureLod(now, p + vec2(0.0, one.y), 0.0).rgb + textureLod(now, p - vec2(0.0, one.y), 0.0).rgb, kLight);
            highp float gx = 0.5 * (r - l), gy = 0.5 * (b - t), e = n - 0.25 * (l + r + t + b);
            xx += gx * gx; xy += gx * gy; yy += gy * gy; ex += e * gx; ey += e * gy;
        }
        highp float some = 0.0004 + 0.01 * (xx + yy);
        highp float det = (xx + some) * (yy + some) - xy * xy;
        highp vec2 d = vec2((yy + some) * ex - xy * ey, (xx + some) * ey - xy * ex) / det;
        by += clamp(d, -1.0, 1.0) * one;
    }
    if (any(greaterThan(abs(by - found.xy) * size, vec2(3.0)))) by = found.xy;
    colour = vec4(by, found.z, 1.0);
}
