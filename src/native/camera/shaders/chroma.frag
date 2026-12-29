#version 440
// Two pairs of colour differences in one, for the same reason.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(binding = 1) uniform sampler2D differences;
void main()
{
    ivec2 s = textureSize(differences, 0), p = ivec2(at * vec2(float(s.x) * 0.5, float(s.y)));
    colour = vec4(texelFetch(differences, ivec2(p.x * 2, p.y), 0).rg, texelFetch(differences, ivec2(p.x * 2 + 1, p.y), 0).rg);
}
