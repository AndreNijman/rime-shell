#version 440
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(binding = 1) uniform sampler2D picture;
void main() { colour = vec4((16.0 + 219.0 * dot(texture(picture, at).rgb, vec3(0.2126, 0.7152, 0.0722))) / 255.0, 0.0, 0.0, 1.0); }
