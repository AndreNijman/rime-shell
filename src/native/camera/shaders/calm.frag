#version 440
// Noise taken out of the live picture and of films. Each pixel is averaged with what it was in the frames before, moved
// by as much as the hand moved, for as long as its surroundings still look the same. Where they don't, because something
// moves there, it is averaged with those neighbours that differ by no more than noise.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block {
    vec4 flip;
    vec4 size;                        // of the textures, and one step in them
    vec4 hiss;                        // (`noise` is taken in GLSL, and Qt then never fills it in) its variance in `light`, what brings the old brightness to the new, whether there is an old one
    vec4 moved;                       // how far the picture moved, in parts of it
} u;
layout(binding = 1) uniform sampler2D light;
layout(binding = 2) uniform sampler2D before;       // alpha: how many frames it is made of, in sixteenths
const float kMost = 12.0;

void main()
{
    ivec2 p = ivec2(at * u.size.xy), last = ivec2(u.size.xy) - 1;
    vec3 c = texelFetch(light, p, 0).rgb, all = c, near = c;
    float weight = 1.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        if (x == 0 && y == 0) continue;
        // Two apart: a neighbour's colours are partly this pixel's own.
        vec3 v = texelFetch(light, clamp(p + 2 * ivec2(x, y), ivec2(0), last), 0).rgb, d = v - c;
        all += v;
        float w = exp(-dot(d, d) / (18.0 * u.hiss.x));
        near += w * v; weight += w;
    }
    all /= 9.0; near /= weight;

    vec2 q = at - u.moved.xy;
    if (u.hiss.z < 0.5 || any(lessThan(q, vec2(0.0))) || any(greaterThan(q, vec2(1.0)))) { colour = vec4(near, 1.0 / 16.0); return; }
    vec4 old = texture(before, q);
    old.rgb *= u.hiss.y;
    vec2 s = 1.5 * u.size.zw;
    vec3 olds = 0.25 * u.hiss.y * (texture(before, q + s * vec2(1, 1)).rgb + texture(before, q + s * vec2(-1, 1)).rgb + texture(before, q + s * vec2(1, -1)).rgb + texture(before, q + s * vec2(-1, -1)).rgb);
    vec3 d = all - olds;
    float same = exp(-0.8 * max(dot(d, d) / (0.75 * u.hiss.x) - 2.0, 0.0));
    float n = min(old.a * 16.0, kMost) * same;
    vec3 now = mix(near, c, clamp(n / 5.0, 0.0, 1.0));
    colour = vec4(mix(old.rgb, now, 1.0 / (1.0 + n)), (n + 1.0) / 16.0);
}
