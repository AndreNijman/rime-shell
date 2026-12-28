#version 440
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
const vec3 kLum = vec3(0.2126, 0.7152, 0.0722);

float encode(float v) { return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1.0 / 2.4) - 0.055; }
float decode(float v) { return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4); }
float shoulder(float v) { return v <= 0.6 ? v : 0.6 + 0.4 * (1.0 - exp(-(v - 0.6) / 0.4)); }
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
    float full = max(max(s.r, s.g), s.b);
    vec3 v = s * u.wb.rgb;
    float blind = smoothstep(0.86, 0.985, full), top = max(max(v.r, v.g), v.b), low = min(min(u.wb.r, u.wb.g), u.wb.b);
    v = mix(v, vec3(max(top * 0.96, low)), blind);
    vec3 o = vec3(dot(u.m0.xyz, v), dot(u.m1.xyz, v), dot(u.m2.xyz, v));
    float lum = max(dot(o, kLum), 1e-6), least = min(min(o.r, o.g), o.b);
    if (least < 0.0) o = lum + (o - lum) * (lum / (lum - least));

    float near = texture(around, p).r, here = max(near + 0.25 * (lum - near), 0.0), e = 0.0, all = 0.0;
    for (int i = 0; i < 3; i++) {
        float g = u.tone.x * pow(u.tone.y, float(i) * 0.5), off = (encode(shoulder(here * g)) - 0.52) / 0.23, k = exp(-0.5 * off * off) + 1e-4;
        e += k * encode(shoulder(lum * g)); all += k;
    }
    e = clamp((e / all - u.tone.z) / (1.0 - u.tone.z), 0.0, 1.2);
    float bright = decode(e);
    vec3 c = o * (bright / lum);
    float hi = max(max(c.r, c.g), c.b);
    if (hi > 0.8) {
        float to = max((shoulder((hi - 0.8) * 0.75 + 0.6) - 0.6) * 0.5 + 0.8, 0.8);
        c = bright + (c - bright) * (hi > bright + 1e-4 ? clamp((to - bright) / (hi - bright), 0.0, 1.0) : 1.0);
    }
    c = clamp(vec3(encode(max(c.r, 0.0)), encode(max(c.g, 0.0)), encode(max(c.b, 0.0))), 0.0, 1.0);
    c += 0.95 * c * (1.0 - c) * (c - 0.41);
    c = clamp(mix(vec3(dot(c, kLum)), c, 1.16), 0.0, 1.0);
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
