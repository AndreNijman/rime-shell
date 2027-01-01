#version 440
// How much of a picture is noise: 64 x 36 places, each the mean square of what changed since the picture before, beside
// how bright it is there. Most of a picture is flat or well followed, so the quiet ones among these places tell.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(binding = 1) uniform highp sampler2D now;
layout(binding = 2) uniform highp sampler2D before;
layout(binding = 3) uniform highp sampler2D motion;
void main()
{
    highp vec2 one = 1.0 / vec2(textureSize(now, 0)), by = textureLod(motion, at, 0.0).xy;
    by = floor(by / one + 0.5) * one;      // whole steps: between them noise would be averaged away
    highp vec2 here = (floor(at / one) + 0.5) * one;
    highp float sum = 0.0, square = 0.0, light = 0.0;
    for (int y = 0; y < 8; y++) for (int x = 0; x < 8; x++) {
        highp vec2 p = here + vec2(x - 4, y - 4) * one;
        vec3 a = textureLod(now, p, 0.0).rgb, d = a - textureLod(before, p + by, 0.0).rgb;
        highp float v = dot(d, vec3(1.0 / 3.0));
        sum += v; square += dot(d, d) / 3.0; light += dot(a, vec3(0.3, 0.6, 0.1));
    }
    // As much of it as a picture of eight bits can hold, in square roots.
    colour = vec4(sqrt(sqrt(max(square / 64.0 - sum * sum / 4096.0, 0.0) * 0.5)), light / 64.0, 0.0, 1.0);
}
