// What live.frag and the film's tables share: live.cpp's numbers, step for step.
const vec3 kLum = vec3(0.2126, 0.7152, 0.0722);
float encode(float v) { return v <= 0.0031308 ? 12.92 * v : 1.055 * pow(v, 1.0 / 2.4) - 0.055; }
float decode(float v) { return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4); }
float shoulder(float v) { return v <= 0.6 ? v : 0.6 + 0.4 * (1.0 - exp(-(v - 0.6) / 0.4)); }
// Light of its own brightness and the brightness round about, to the brightness shown. tone: gain, lift, black
float toned(float lum, float near, vec3 tone)
{
    float here = max(near + 0.25 * (lum - near), 0.0), e = 0.0, all = 0.0;
    for (int i = 0; i < 3; i++) {
        float g = tone.x * pow(tone.y, float(i) * 0.5), off = (encode(shoulder(here * g)) - 0.52) / 0.23, k = exp(-0.5 * off * off) + 1e-4;
        e += k * encode(shoulder(lum * g)); all += k;
    }
    return decode(clamp((e / all - tone.z) / (1.0 - tone.z), 0.0, 1.2));
}
// Toned light to the screen's numbers, before a look.
vec3 finished(vec3 c, float bright)
{
    float hi = max(max(c.r, c.g), c.b);
    if (hi > 0.8) {
        float to = max((shoulder((hi - 0.8) * 0.75 + 0.6) - 0.6) * 0.5 + 0.8, 0.8);
        c = bright + (c - bright) * (hi > bright + 1e-4 ? clamp((to - bright) / (hi - bright), 0.0, 1.0) : 1.0);
    }
    c = clamp(vec3(encode(max(c.r, 0.0)), encode(max(c.g, 0.0)), encode(max(c.b, 0.0))), 0.0, 1.0);
    c += 0.95 * c * (1.0 - c) * (c - 0.41);
    return clamp(mix(vec3(dot(c, kLum)), c, 1.16), 0.0, 1.0);
}
// The sensor's light to a picture's, before its tone.
vec3 lit(vec3 s, vec3 wb, vec3 m0, vec3 m1, vec3 m2, out float lum)
{
    vec3 v = s * wb;
    float full = max(max(s.r, s.g), s.b), blind = smoothstep(0.86, 0.985, full), top = max(max(v.r, v.g), v.b), low = min(min(wb.r, wb.g), wb.b);
    v = mix(v, vec3(max(top * 0.96, low)), blind);
    vec3 o = vec3(dot(m0, v), dot(m1, v), dot(m2, v));
    lum = max(dot(o, kLum), 1e-6);
    float least = min(min(o.r, o.g), o.b);
    if (least < 0.0) o = lum + (o - lum) * (lum / (lum - least));
    return o;
}
