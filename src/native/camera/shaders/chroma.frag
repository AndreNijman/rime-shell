#version 440
// Two pairs of colour differences in one, each for a square of four pixels.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(binding = 1) uniform sampler2D picture;
vec2 pair(float x)
{
    vec3 c = texture(picture, vec2(x, at.y)).rgb;
    float y = dot(c, vec3(0.2126, 0.7152, 0.0722));
    return vec2((c.b - y) / 1.8556, (c.r - y) / 1.5748);
}
void main()
{
    float w = float(textureSize(picture, 0).x), x = floor(at.x * w * 0.25) * 4.0;
    colour = (128.0 + 224.0 * vec4(pair((x + 1.0) / w), pair((x + 3.0) / w))) / 255.0;
}
