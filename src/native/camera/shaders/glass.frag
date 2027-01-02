#version 440
// The finished picture to a screen or a film: its look, the marks that are only for the eye, and the card's round corners.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block {
    vec4 flip;
    vec4 across, down;                // a place on the card to a place on the picture
    vec4 card;                        // its size in pixels, its corners, the look's strength
    vec4 beside;                      // the colour round it; w: 1 marks what is too bright, 2 what is sharp, 3 both
    vec4 low, high;                   // the look's range; low.w: its steps, or 0; high.w: how bright all of it is
} u;
layout(binding = 1) uniform highp sampler2D picture;
layout(binding = 2) uniform highp sampler3D look;
float hashed(vec2 p) { highp vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void main()
{
    highp vec2 p = vec2(dot(u.across.xyz, vec3(at, 1.0)), dot(u.down.xyz, vec3(at, 1.0)));
    vec3 c = texture(picture, p).rgb, was = c;
    if (u.low.w > 1.5) {
        // Between four corners of the table's cell, as the saved photo does it: greys stay grey.
        vec3 t = clamp((c - u.low.xyz) / (u.high.xyz - u.low.xyz), 0.0, 1.0) * (u.low.w - 1.0);
        ivec3 i = ivec3(min(floor(t), u.low.w - 2.0)); vec3 f = t - vec3(i);
        ivec3 a, b; vec3 s;
        if (f.r >= f.g) {
            if (f.g >= f.b) { a = ivec3(1, 0, 0); b = ivec3(1, 1, 0); s = f.rgb; }
            else if (f.r >= f.b) { a = ivec3(1, 0, 0); b = ivec3(1, 0, 1); s = f.rbg; }
            else { a = ivec3(0, 0, 1); b = ivec3(1, 0, 1); s = f.brg; }
        } else {
            if (f.b >= f.g) { a = ivec3(0, 0, 1); b = ivec3(0, 1, 1); s = f.bgr; }
            else if (f.b >= f.r) { a = ivec3(0, 1, 0); b = ivec3(0, 1, 1); s = f.gbr; }
            else { a = ivec3(0, 1, 0); b = ivec3(1, 1, 0); s = f.grb; }
        }
        vec3 l = (1.0 - s.x) * texelFetch(look, i, 0).rgb + (s.x - s.y) * texelFetch(look, i + a, 0).rgb + (s.y - s.z) * texelFetch(look, i + b, 0).rgb + s.z * texelFetch(look, i + 1, 0).rgb;
        c = mix(c, l, u.card.w);
    }
    if (u.beside.w > 0.5) {
        if (mod(u.beside.w, 2.0) > 0.5 && max(max(was.r, was.g), was.b) > 0.985 && mod(floor((gl_FragCoord.x + gl_FragCoord.y) / 8.0), 2.0) < 0.5) c = vec3(0.05);
        if (u.beside.w > 1.5) {
            highp vec2 o = 1.0 / vec2(textureSize(picture, 0));
            vec3 dx = texture(picture, p + vec2(o.x, 0.0)).rgb - texture(picture, p - vec2(o.x, 0.0)).rgb, dy = texture(picture, p + vec2(0.0, o.y)).rgb - texture(picture, p - vec2(0.0, o.y)).rgb;
            // Against how bright it is there, and enough of it to be seen at all: in the dark it would be the noise that is marked.
            float edge = length(vec2(dx.g, dy.g));
            c = mix(c, vec3(1.0, 0.706, 0.561), smoothstep(0.20, 0.30, edge / (was.g + 0.1)) * smoothstep(0.06, 0.10, edge));
        }
    }
    c *= u.high.w;
    // A little unevenness, smaller than a step of the screen, so that a clear sky has no steps in it.
    c += (hashed(gl_FragCoord.xy) - 0.5) / 255.0 * 0.9 * u.flip.w;
    if (u.card.z > 0.0) {
        vec2 d = abs(at - 0.5) * u.card.xy - u.card.xy * 0.5 + u.card.z;
        c = mix(c, u.beside.rgb, clamp(length(max(d, 0.0)) + min(max(d.x, d.y), 0.0) - u.card.z + 0.5, 0.0, 1.0));
    }
    colour = vec4(c, 1.0);
}
