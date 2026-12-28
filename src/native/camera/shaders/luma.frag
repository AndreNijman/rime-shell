#version 440
// Four pixels' brightness in one: every GPU can give back a picture with four channels, few one with a single channel.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(binding = 1) uniform sampler2D picture;
void main()
{
    float w = float(textureSize(picture, 0).x), x = floor(at.x * w * 0.25) * 4.0;
    vec4 y;
    for (int i = 0; i < 4; i++) y[i] = dot(texture(picture, vec2((x + float(i) + 0.5) / w, at.y)).rgb, vec3(0.2126, 0.7152, 0.0722));
    colour = (16.0 + 219.0 * y) / 255.0;
}
