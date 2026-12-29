#version 440
// Four pixels' brightness in one: every GPU can give back a picture with four channels, few one with a single channel.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(binding = 1) uniform sampler2D bright;
void main()
{
    ivec2 s = textureSize(bright, 0), p = ivec2(at * vec2(float(s.x) * 0.25, float(s.y)));
    for (int i = 0; i < 4; i++) colour[i] = texelFetch(bright, ivec2(p.x * 4 + i, p.y), 0).r;
}
