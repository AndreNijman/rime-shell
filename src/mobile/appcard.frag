#version 440
// ─────────────────────────────────────────────────────────────────────────────
// appcard.frag — an open app as one card, in one pass (AppCard.qml).
//
// The app's picture with its two strips over and under it, on a plain ground,
// cut to round corners. A rounded clip made of layers would draw the whole
// screen twice more, into textures that change their size with every frame.
//
// Built with:  qsb --glsl "100 es,120,150" --hlsl 50 --msl 12 \
//                  -o appcard.frag.qsb appcard.frag
// (tests/check-shaders.sh rebuilds it and fails if the committed .qsb differs.)
// ─────────────────────────────────────────────────────────────────────────────

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float corner;       // on the screen
    float edge;         // half a device pixel
    float zoom;         // the whole screen's width in cards
    float seen;         // of the picture: 0 is the ground alone
    vec2 extent;        // the card
    vec2 shotAt;        // the picture, on the whole screen
    vec2 shotSize;
    vec4 ground;
    vec4 head;          // the strip over the picture
    vec4 foot;          // and what is under it
};
layout(binding = 1) uniform sampler2D shot;

void main() {
    vec2 at = qt_TexCoord0 * extent;
    vec2 on = (at * zoom - shotAt) / shotSize;
    vec4 app = on.y < 0.0 ? head : on.y > 1.0 ? foot : texture(shot, on);
    vec4 c = mix(ground, app, seen);
    vec2 q = abs(at - 0.5 * extent) - 0.5 * extent + corner;
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - corner;
    fragColor = c * (clamp(0.5 - d / (2.0 * edge), 0.0, 1.0) * qt_Opacity);
}
