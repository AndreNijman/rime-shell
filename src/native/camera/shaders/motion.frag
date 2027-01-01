#version 440
// Where each part of a picture was in the one before: squares of one brightness picture are looked for in the other, first
// in a very small one all round, then in a larger one about the answers of the first. Gives how far, in parts of the
// picture, and how badly it fits.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block {
    vec4 flip;
    vec4 how;                         // steps looked at each way; 1 with an answer to start from; what brings the old brightness to the new
    vec4 hand;                        // how all of it moved, where that is known, and by how much less another way must fit
} u;
layout(binding = 1) uniform highp sampler2D now;
layout(binding = 2) uniform highp sampler2D before;
layout(binding = 3) uniform highp sampler2D coarse;
layout(binding = 4) uniform highp sampler2D past;      // the answers for the picture before
const int kSide = 3;                  // the square reaches so far from its middle

highp vec2 one;
highp float fit(vec2 by)
{
    highp float sum = 0.0;
    for (int y = -kSide; y < kSide; y++) for (int x = -kSide; x < kSide; x++) {
        vec2 p = at + (vec2(x, y) + 0.5) * one;
        sum += abs(textureLod(now, p, 0.0).r - textureLod(before, p + by, 0.0).r * u.how.z);
    }
    return sum / float(4 * kSide * kSide);
}
vec2 mine;
highp float best;
void about(vec2 start, int r, float less)
{
    for (int y = -r; y <= r; y++) for (int x = -r; x <= r; x++) {
        vec2 v = start + vec2(x, y) * one;
        highp float d = fit(v) + less * float(abs(x) + abs(y));
        if (d < best) { best = d; mine = v; }
    }
}
void main()
{
    one = 1.0 / vec2(textureSize(now, 0));
    mine = vec2(0.0); best = 1e9;
    int r = int(u.how.x);
    if (u.how.y < 0.5) about(vec2(0.0), r, 0.0004);      // between equals the one that moves least wins
    else {
        // From where the last picture had it going, and from where a look all round says it came.
        vec2 c = 1.0 / vec2(textureSize(coarse, 0)), from[2];
        for (int k = 0; k < 2; k++) {
            highp float least = 1e9;
            for (int i = 0; i < 5; i++) {
                vec2 q = at + c * vec2(i == 1 ? 1.0 : i == 2 ? -1.0 : 0.0, i == 3 ? 1.0 : i == 4 ? -1.0 : 0.0);
                vec2 v = k == 0 ? textureLod(past, q, 0.0).xy : textureLod(coarse, q, 0.0).xy;
                highp float d = fit(v);
                if (d < least) { least = d; from[k] = v; }
            }
        }
        // What doesn't move by itself went the way the hand did, and in flat parts noise alone must not say otherwise.
        highp float whole = u.hand.z > 0.0 ? fit(u.hand.xy) : 1e9;
        about(from[0], r, 0.00004);
        if (any(greaterThan(abs(from[1] - from[0]), 0.7 * one))) about(from[1], r, 0.00004);
        if (whole < best + u.hand.z) { colour = vec4(u.hand.xy, whole, 0.0); return; }
        // Between the steps: where a V through the neighbours has its lowest point.
        highp vec2 s = 0.5 * one;
        for (int i = 0; i < 2; i++) {
            highp float l = fit(mine - vec2(s.x, 0.0)), q = fit(mine + vec2(s.x, 0.0)), t = fit(mine - vec2(0.0, s.y)), b = fit(mine + vec2(0.0, s.y)), m = fit(mine);
            highp vec2 d = vec2(l - q, t - b) / max(2.0 * (max(vec2(l, t), vec2(q, b)) - m), vec2(1e-5));
            mine += clamp(d, -1.0, 1.0) * s;
            s *= 0.5;
        }
        best = fit(mine);
    }
    colour = vec4(mine, best, 1.0);
}
