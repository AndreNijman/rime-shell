// The sensor's light to a film's numbers by the two tables.
layout(binding = 2) uniform highp sampler2D around;
layout(binding = 3) uniform highp sampler2D tones;
layout(binding = 4) uniform sampler2D colours;
vec3 filmed(vec3 s, vec2 p)      // p: its place on the sensor
{
    float lum;
    vec3 o = lit(max(s, 0.0), u.wb.rgb, u.m0.xyz, u.m1.xyz, u.m2.xyz, lum);
    vec2 t = sqrt(clamp(vec2(lum, texture(around, p).r) * 0.5, 0.0, 1.0));
    vec3 c = sqrt(clamp(o * texture(tones, (t * (u.tables.xy - 1.0) + 0.5) / u.tables.xy).r * 0.25, 0.0, 1.0));
    float n = u.tables.z;
    c *= n - 1.0;
    float b = min(floor(c.b), n - 2.0);
    vec2 q = vec2((c.r + 0.5) / (n * n), (c.g + 0.5) / n);
    return mix(texture(colours, q + vec2(b / n, 0.0)).rgb, texture(colours, q + vec2((b + 1.0) / n, 0.0)).rgb, c.b - b);
}
