#version 440
// The screen's picture while filming: the film's own frame, so nothing is worked out twice.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, across, down; } u;
layout(binding = 1) uniform sampler2D bright;
layout(binding = 2) uniform sampler2D differences;
void main()
{
    vec3 q = vec3(at.x, (at.y - 0.5) * u.flip.x + 0.5, 1.0);
    vec2 p = vec2(dot(u.across.xyz, q), dot(u.down.xyz, q)), d = (texture(differences, p).rg * 255.0 - 128.0) / 224.0;
    float y = (texture(bright, p).r * 255.0 - 16.0) / 219.0, b = y + 1.8556 * d.x, r = y + 1.5748 * d.y;
    colour = vec4(clamp(vec3(r, (y - 0.2126 * r - 0.0722 * b) / 0.7152, b), 0.0, 1.0), 1.0);
}
