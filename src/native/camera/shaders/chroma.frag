#version 440
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(binding = 1) uniform sampler2D picture;
void main()
{
    vec3 c = texture(picture, at).rgb;
    float y = dot(c, vec3(0.2126, 0.7152, 0.0722));
    colour = vec4((128.0 + 224.0 * vec2((c.b - y) / 1.8556, (c.r - y) / 1.5748)) / 255.0, 0.0, 1.0);
}
