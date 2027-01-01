#version 440
// A quarter of a picture's size each way, brightness only, in which movement is looked for.
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(binding = 1) uniform highp sampler2D picture;
void main()
{
    vec2 s = 1.0 / vec2(textureSize(picture, 0));
    vec3 c = texture(picture, at + s * vec2(-1.0, -1.0)).rgb + texture(picture, at + s * vec2(1.0, -1.0)).rgb + texture(picture, at + s * vec2(-1.0, 1.0)).rgb + texture(picture, at + s).rgb;
    colour = vec4(dot(c, vec3(0.075, 0.15, 0.025)), 0.0, 0.0, 1.0);
}
