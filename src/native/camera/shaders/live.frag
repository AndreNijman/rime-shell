#version 440
#extension GL_GOOGLE_include_directive : enable
// From the sensor's light to the picture: live.cpp's coloured() and shown(), step for step.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block {
    vec4 flip;                        // -1 where up is up in the frame, 1 where it is down
    vec4 across, down;                // a place on the picture to a place on the sensor
    vec4 wb;
    vec4 m0, m1, m2;
    vec4 tone;                        // gain, lift, black, the look's strength
    vec4 cube;                        // its size, or 0; low
    vec4 cubeScale;                   // 1 / (high - low); w: 1 marks what is too bright, 2 what is sharp, 3 both
    vec4 texel;                       // one step in `light`
} u;
layout(binding = 1) uniform sampler2D light;
layout(binding = 2) uniform highp sampler2D around;
layout(binding = 3) uniform sampler2D look;
#include "tone.glsl"
vec3 sensor(vec2 p) { vec3 v = texture(light, p).rgb; return max(v * v * 1.004 - 0.004, 0.0); }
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
    vec3 q = vec3(at.x, (at.y - 0.5) * u.flip.x + 0.5, 1.0);
    vec2 p = vec2(dot(u.across.xyz, q), dot(u.down.xyz, q));
    vec3 s = sensor(p);
    float full = max(max(s.r, s.g), s.b), lum;
    vec3 o = lit(s, u.wb.rgb, u.m0.xyz, u.m1.xyz, u.m2.xyz, lum);
    float bright = toned(lum, texture(around, p).r, u.tone.xyz);
    vec3 c = finished(o * (bright / lum), bright);
    if (u.cube.x > 1.5) c = clamp(mix(c, through(c), u.tone.w), 0.0, 1.0);

    if (u.cubeScale.w > 0.5) {
        // Drawn over the picture only on the screen, never in what is saved.
        if (mod(u.cubeScale.w, 2.0) > 0.5 && full > 0.95 && mod(floor((gl_FragCoord.x + gl_FragCoord.y) / 8.0), 2.0) < 0.5) c = vec3(0.05);
        if (u.cubeScale.w > 1.5) {
            vec3 dx = texture(light, p + vec2(u.texel.x, 0.0)).rgb - texture(light, p - vec2(u.texel.x, 0.0)).rgb, dy = texture(light, p + vec2(0.0, u.texel.y)).rgb - texture(light, p - vec2(0.0, u.texel.y)).rgb;
            float edge = length(vec2(dx.g, dy.g)) / (texture(light, p).g + 0.05);
            c = mix(c, vec3(1.0, 0.706, 0.561), smoothstep(0.22, 0.32, edge));
        }
    }
    colour = vec4(c, 1.0);
}
