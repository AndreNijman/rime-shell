#version 440
layout(location = 0) out vec2 at;
layout(std140, binding = 0) uniform Block { vec4 flip; } u;
void main()
{
    // One triangle over everything; `at` runs right and down on the picture.
    vec2 p = vec2(gl_VertexIndex == 1 ? 3.0 : -1.0, gl_VertexIndex == 2 ? 3.0 : -1.0);
    at = vec2(p.x * 0.5 + 0.5, p.y * 0.5 * u.flip.x + 0.5);
    gl_Position = vec4(p, 0.0, 1.0);
}
