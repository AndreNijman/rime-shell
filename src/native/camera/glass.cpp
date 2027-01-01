#include "glass.h"
#include "glass-shaders.h"
#include <GLES2/gl2ext.h>
#include <cstring>
#include <regex>

namespace rime {
namespace {
constexpr int kAcross = 64, kDown = 36;
constexpr int kBlock = 128;           // bytes of numbers a shader gets

std::string shader(const char *name) { for (const auto &s : kGlassShaders) if (!std::strcmp(s.name, name)) return s.text; return {}; }
// The same shaders go through Qt's compiler on Rime, which wants desktop GLSL's first line and the places of everything.
// ES 3.0 doesn't know those of textures, blocks and what comes from the corners: program() sets them by name.
std::string started(std::string body, const char *more)
{
    body = std::regex_replace(body, std::regex(R"(layout\(binding = \d+\) )"), "");
    body = std::regex_replace(body, std::regex(R"(std140, binding = \d+)"), "std140");
    body = std::regex_replace(body, std::regex(R"(layout\(location = \d+\) in )"), "in ");
    return std::string("#version 300 es\n") + more + "precision highp float;\nprecision highp int;\nprecision highp sampler2D;\nprecision highp sampler3D;\n" + body.substr(body.find('\n') + 1);
}
const char *const kVertex = R"(#version 300 es
out highp vec2 at;
uniform highp float flip;
void main()
{
    vec2 p = vec2(float(gl_VertexID & 1), float(gl_VertexID >> 1)) * 2.0;
    at = flip > 0.5 ? vec2(p.x, 1.0 - p.y) : p;
    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}
)";
const char *const kIn = R"(
layout(location = 0) in vec2 at;
layout(location = 0) out vec4 colour;
layout(std140, binding = 0) uniform Block { vec4 flip, m0, m1; } u;
layout(binding = 1) uniform KIND picture;
void main() { colour = vec4(texture(picture, vec2(dot(u.m0.xyz, vec3(at, 1.0)), dot(u.m1.xyz, vec3(at, 1.0)))).rgb, 1.0); }
)";
}

Glass::~Glass()
{
    for (Target *t : { &now, &last, &still[0], &still[1], &quarter[0], &quarter[1], &tiny[0], &tiny[1], &coarse, &fine, &exact[0], &exact[1], &found, &little }) drop(*t);
    for (GLuint p : { fromCamera, fromPicture, small, motion, polish, hisses, quiet, rest, out }) if (p) glDeleteProgram(p);
    if (table) glDeleteTextures(1, &table);
    for (GLuint b : { uniforms, reader }) if (b) glDeleteBuffers(1, &b);
    if (vertices) glDeleteVertexArrays(1, &vertices);
}

GLuint Glass::program(const char *name, const std::string &body, std::string &wrong, const char *more)
{
    if (!wrong.empty()) return 0;
    const GLuint p = glCreateProgram();
    for (const auto &[kind, text] : { std::pair<GLenum, std::string>{ GL_VERTEX_SHADER, kVertex }, { GL_FRAGMENT_SHADER, started(body, more) } }) {
        const GLuint s = glCreateShader(kind);
        const char *t = text.c_str();
        glShaderSource(s, 1, &t, nullptr); glCompileShader(s);
        GLint good = 0; glGetShaderiv(s, GL_COMPILE_STATUS, &good);
        if (!good) { char log[1024] = ""; glGetShaderInfoLog(s, sizeof log, nullptr, log); wrong = std::string(name) + ": " + log; }
        glAttachShader(p, s); glDeleteShader(s);
    }
    glLinkProgram(p);
    GLint good = 0; glGetProgramiv(p, GL_LINK_STATUS, &good);
    if (!good && wrong.empty()) { char log[1024] = ""; glGetProgramInfoLog(p, sizeof log, nullptr, log); wrong = std::string(name) + ": " + log; }
    glUseProgram(p);
    static const std::regex place(R"(layout\(binding = (\d+)\) uniform [^;]*?(\w+);)");
    for (std::sregex_iterator i(body.begin(), body.end(), place), end; i != end; ++i) glUniform1i(glGetUniformLocation(p, (*i)[2].str().c_str()), std::stoi((*i)[1]));
    return p;
}

std::string Glass::begin(bool phone)
{
    std::string wrong;
    const std::string in = std::string("\n") + kIn;
    const auto kind = [&](const char *k) { std::string s = in; s.replace(s.find("KIND"), 4, k); return s; };
    const char *const extensions = reinterpret_cast<const char *>(glGetString(GL_EXTENSIONS));
    if (extensions && std::strstr(extensions, "GL_OES_EGL_image_external_essl3"))
        fromCamera = program("camera", kind("samplerExternalOES"), wrong, "#extension GL_OES_EGL_image_external_essl3 : require\n");
    else wrong = "this graphics chip can't read a camera's pictures (GL_OES_EGL_image_external_essl3)";
    if (!phone) { wrong.clear(); fromPicture = program("picture", kind("sampler2D"), wrong); }
    out = program("glass", shader("glass"), wrong);
    if (!wrong.empty()) return wrong;
    upside = glGetUniformLocation(out, "flip");
    glGenVertexArrays(1, &vertices);
    glGenBuffers(1, &uniforms); glBindBuffer(GL_UNIFORM_BUFFER, uniforms); glBufferData(GL_UNIFORM_BUFFER, kBlock, nullptr, GL_STREAM_DRAW);
    glGenBuffers(1, &reader); glBindBuffer(GL_PIXEL_PACK_BUFFER, reader); glBufferData(GL_PIXEL_PACK_BUFFER, kAcross * kDown * 4, nullptr, GL_STREAM_READ);
    glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
    // A chip that can't take the noise out can still show the picture.
    small = program("small", shader("small"), lacks_);
    motion = program("motion", shader("motion"), lacks_);
    polish = program("polish", shader("polish"), lacks_);
    hisses = program("hiss", shader("hiss"), lacks_);
    quiet = program("quiet", shader("quiet"), lacks_);
    rest = program("rest", shader("rest"), lacks_);
    // Half floats can be drawn into on every phone with ES 3.2, and on most before it.
    Target probe; size(probe, 8, 8, GL_RGBA16F, GL_NEAREST);
    glBindFramebuffer(GL_FRAMEBUFFER, probe.buffer);
    if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE && lacks_.empty()) lacks_ = "this graphics chip can't keep pictures finely enough";
    drop(probe);
    while (glGetError() != GL_NO_ERROR) { }
    return {};
}

void Glass::drop(Target &t)
{
    if (t.texture) glDeleteTextures(1, &t.texture);
    if (t.buffer) glDeleteFramebuffers(1, &t.buffer);
    t = {};
}

void Glass::size(Target &t, int w, int h, GLenum format, GLenum filter)
{
    if (t.w == w && t.h == h) return;
    drop(t);
    t.w = w; t.h = h;
    glGenTextures(1, &t.texture); glBindTexture(GL_TEXTURE_2D, t.texture);
    glTexStorage2D(GL_TEXTURE_2D, 1, format, w, h);
    for (GLenum p : { GL_TEXTURE_MIN_FILTER, GL_TEXTURE_MAG_FILTER }) glTexParameteri(GL_TEXTURE_2D, p, GLint(filter));
    for (GLenum p : { GL_TEXTURE_WRAP_S, GL_TEXTURE_WRAP_T }) glTexParameteri(GL_TEXTURE_2D, p, GL_CLAMP_TO_EDGE);
    glGenFramebuffers(1, &t.buffer); glBindFramebuffer(GL_FRAMEBUFFER, t.buffer);
    glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, t.texture, 0);
    glClearColor(0, 0, 0, 0); glClear(GL_COLOR_BUFFER_BIT);
}

void Glass::block(const std::vector<float> &v) const
{
    std::array<float, kBlock / 4> b{};
    std::copy_n(v.begin(), std::min(v.size(), b.size()), b.begin());
    glBindBuffer(GL_UNIFORM_BUFFER, uniforms);
    glBufferData(GL_UNIFORM_BUFFER, kBlock, b.data(), GL_STREAM_DRAW);
    glBindBufferBase(GL_UNIFORM_BUFFER, 0, uniforms);
}

void Glass::draw(GLuint p, const Target &into, std::initializer_list<GLuint> textures, const std::vector<float> &numbers)
{
    glBindFramebuffer(GL_FRAMEBUFFER, into.buffer);
    const GLenum all = GL_COLOR_ATTACHMENT0;
    glInvalidateFramebuffer(GL_FRAMEBUFFER, 1, &all);      // nothing of before is to be loaded
    glViewport(0, 0, into.w, into.h);
    glUseProgram(p);
    GLenum unit = GL_TEXTURE1;
    for (GLuint t : textures) { glActiveTexture(unit++); glBindTexture(GL_TEXTURE_2D, t); }
    block(numbers);
    glBindVertexArray(vertices);
    glDrawArrays(GL_TRIANGLES, 0, 3);
}

void Glass::picture(const Input &in, float strength, int most)
{
    glDisable(GL_BLEND); glDisable(GL_SCISSOR_TEST); glDisable(GL_DITHER);
    if (in.w != now.w || in.h != now.h) have = 0;
    std::swap(now, last);
    size(now, in.w, in.h, GL_RGB10_A2, GL_LINEAR);
    const auto &m = in.place;
    const std::vector<float> place{ 1, 0, 0, 0, m[0], m[4], m[12], 0, m[1], m[5], m[13], 0 };
    if (in.external) { glActiveTexture(GL_TEXTURE1); glBindTexture(GL_TEXTURE_2D, 0); glBindTexture(GL_TEXTURE_EXTERNAL_OES, in.texture); draw(fromCamera, now, {}, place); glActiveTexture(GL_TEXTURE1); glBindTexture(GL_TEXTURE_EXTERNAL_OES, 0); }
    else draw(fromPicture, now, { in.texture }, place);
    calmed = strength > 0 && lacks_.empty();
    if (!calmed) { have = 0; return; }

    flip ^= 1;
    Target &q = quarter[flip], &q0 = quarter[flip ^ 1], &t = tiny[flip], &t0 = tiny[flip ^ 1], &s = still[flip], &s0 = still[flip ^ 1];
    const int qw = (in.w + 3) / 4, qh = (in.h + 3) / 4, tw = (qw + 3) / 4, th = (qh + 3) / 4;
    for (Target *i : { &q, &q0 }) size(*i, qw, qh, GL_RGBA16F, GL_LINEAR);
    for (Target *i : { &t, &t0 }) size(*i, tw, th, GL_RGBA16F, GL_LINEAR);
    for (Target *i : { &coarse, &fine, &exact[0], &exact[1] }) size(*i, tw, th, GL_RGBA16F, GL_NEAREST);
    for (Target *i : { &s, &s0 }) size(*i, in.w, in.h, GL_RGBA16F, GL_LINEAR);
    size(found, kAcross, kDown, GL_RGBA8, GL_NEAREST);
    draw(small, q, { now.texture }, { 1 });
    draw(small, t, { q.texture }, { 1 });
    if (have) {
        draw(motion, coarse, { t.texture, t0.texture }, { 1, 0, 0, 0, 4, 0, 1 });
        draw(motion, fine, { q.texture, q0.texture, coarse.texture, exact[flip ^ 1].texture }, { 1, 0, 0, 0, 2, 1, 1, 0, in.hand[0], in.hand[1], in.hand[2], 0 });
        draw(polish, exact[flip], { now.texture, s0.texture, fine.texture }, { 1, 0, 0, 0, 1 });
        measure();
    }
    std::vector<float> n{ 1, 0, 0, 0, float(most), strength, have && measured ? 1.f : 0.f, 1 };
    for (float v : hiss) n.push_back(std::max(v, 2e-7f));
    n.push_back(float(in.apart));
    draw(quiet, s, { now.texture, s0.texture, exact[flip].texture }, n);
    size(clean, in.w, in.h, GL_RGB10_A2, GL_LINEAR);
    std::vector<float> r{ 1, 0, 0, 0, strength, 0, 0, 0 };
    r.insert(r.end(), n.begin() + 8, n.begin() + 16);
    draw(rest, clean, { s.texture }, r);
    have++;
}

std::vector<float> Glass::followed(int &w, int &h) const
{
    w = exact[flip].w; h = exact[flip].h;
    std::vector<float> v(size_t(w) * size_t(h) * 4), o;
    glBindFramebuffer(GL_FRAMEBUFFER, exact[flip].buffer); glReadPixels(0, 0, w, h, GL_RGBA, GL_FLOAT, v.data());
    for (size_t i = 0; i < v.size(); i += 4) { o.push_back(v[i] * float(now.w)); o.push_back(v[i + 1] * float(now.h)); }
    return o;
}

// What was asked of the last picture is there now: waiting for this one would hold everything up.
void Glass::measure()
{
    glBindBuffer(GL_PIXEL_PACK_BUFFER, reader);
    if (asked) {
        if (const auto *p = static_cast<const uint8_t *>(glMapBufferRange(GL_PIXEL_PACK_BUFFER, 0, kAcross * kDown * 4, GL_MAP_READ_BIT))) {
            std::array<std::vector<float>, 8> at;
            for (int i = 0; i < kAcross * kDown; i++) {
                const float light = float(p[i * 4 + 1]) / 255, r = float(p[i * 4]) / 255;
                if (light > 0.02f && light < 0.97f) at[size_t(std::min(int(light * 8), 7))].push_back(r * r * r * r);
            }
            std::array<float, 8> v{}, weight{};
            for (size_t i = 0; i < 8; i++) {
                auto &a = at[i];
                if (a.size() < 24) continue;
                // Places with detail or movement say too much: of all of them one among the quieter.
                const auto one = a.begin() + std::ptrdiff_t(a.size() * 3 / 10);
                std::nth_element(a.begin(), one, a.end());
                v[i] = *one * 1.08f; weight[i] = float(a.size());
            }
            // A brightness that is hardly there is guessed from those beside it.
            std::array<float, 8> full{}; bool any = false;
            for (size_t i = 0; i < 8; i++) {
                float sum = 0, all = 0;
                for (size_t k = 0; k < 8; k++) { const float d = float(i) - float(k), w = weight[k] * std::exp(-d * d * 1.5f); sum += w * v[k]; all += w; }
                if (all > 0.01f) { full[i] = sum / all; any = true; } else full[i] = -1;
            }
            if (any) {
                for (size_t i = 0; i < 8; i++) if (full[i] < 0) { float best = 1e9f; for (size_t k = 0; k < 8; k++) if (full[k] >= 0 && std::fabs(float(i) - float(k)) < best) { best = std::fabs(float(i) - float(k)); v[i] = full[k]; } } else v[i] = full[i];
                for (size_t i = 0; i < 8; i++) hiss[i] = measured ? hiss[i] + 0.15f * (v[i] - hiss[i]) : v[i];
                measured = true;
            }
            glUnmapBuffer(GL_PIXEL_PACK_BUFFER);
        }
        asked = false;
    }
    // Often at first, then now and then.
    if (have < 8 || have % 4 == 0) {
        draw(hisses, found, { now.texture, last.texture, fine.texture }, { 1 });
        glBindBuffer(GL_PIXEL_PACK_BUFFER, reader);
        glReadPixels(0, 0, kAcross, kDown, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
        asked = true;
    }
    glBindBuffer(GL_PIXEL_PACK_BUFFER, 0);
}

void Glass::look(const Cube &c)
{
    if (table) { glDeleteTextures(1, &table); table = 0; }
    size_ = c.n;
    if (c.n < 2) return;
    low = c.low; high = c.high;
    std::vector<uint32_t> v; v.reserve(c.rgb.size() / 3);
    const auto ten = [](float f) { return uint32_t(std::clamp(f, 0.f, 1.f) * 1023 + 0.5f); };
    for (size_t i = 0; i + 2 < c.rgb.size(); i += 3) v.push_back(ten(c.rgb[i]) | ten(c.rgb[i + 1]) << 10 | ten(c.rgb[i + 2]) << 20 | 3u << 30);
    glGenTextures(1, &table); glActiveTexture(GL_TEXTURE2); glBindTexture(GL_TEXTURE_3D, table);
    glPixelStorei(GL_UNPACK_ALIGNMENT, 4);
    glTexStorage3D(GL_TEXTURE_3D, 1, GL_RGB10_A2, c.n, c.n, c.n);
    glTexSubImage3D(GL_TEXTURE_3D, 0, 0, 0, 0, c.n, c.n, c.n, GL_RGBA, GL_UNSIGNED_INT_2_10_10_10_REV, v.data());
    for (GLenum p : { GL_TEXTURE_MIN_FILTER, GL_TEXTURE_MAG_FILTER }) glTexParameteri(GL_TEXTURE_3D, p, GL_NEAREST);
    for (GLenum p : { GL_TEXTURE_WRAP_S, GL_TEXTURE_WRAP_T, GL_TEXTURE_WRAP_R }) glTexParameteri(GL_TEXTURE_3D, p, GL_CLAMP_TO_EDGE);
}

void Glass::show(const Show &s) const
{
    if (!now.texture) return;
    glViewport(s.x, s.y, s.w, s.h);
    glUseProgram(out); glUniform1f(upside, s.flip ? 1.f : 0.f);
    glActiveTexture(GL_TEXTURE1); glBindTexture(GL_TEXTURE_2D, calmed ? clean.texture : now.texture);
    glActiveTexture(GL_TEXTURE2); glBindTexture(GL_TEXTURE_3D, table);
    // The card turned back to how the picture lies.
    float a = 1, b = 0, c = 0, d = 0, e = 1, f = 0;
    if (s.turn == 90) { a = 0; b = 1; c = 0; d = -1; e = 0; f = 1; }
    else if (s.turn == 180) { a = -1; b = 0; c = 1; d = 0; e = -1; f = 1; }
    else if (s.turn == 270) { a = 0; b = -1; c = 1; d = 1; e = 0; f = 0; }
    if (s.mirror) { c += a; a = -a; f += d; d = -d; }
    const auto &p = s.part;
    block({ s.flip ? -1.f : 1.f, 0, 0, 1, a * p[2], b * p[2], c * p[2] + p[0], 0, d * p[3], e * p[3], f * p[3] + p[1], 0,
            float(s.w), float(s.h), s.corner, s.strength, s.round[0], s.round[1], s.round[2], (s.zebra ? 1.f : 0.f) + (s.peaking ? 2.f : 0.f),
            low[0], low[1], low[2], table ? float(size_) : 0.f, high[0], high[1], high[2], s.dim });
    glBindVertexArray(vertices);
    glDrawArrays(GL_TRIANGLES, 0, 3);
}

void Glass::read(Show s, int w, int h, uint8_t *to)
{
    size(little, w, h, GL_RGBA8, GL_LINEAR);
    glBindFramebuffer(GL_FRAMEBUFFER, little.buffer);
    s.x = s.y = 0; s.w = w; s.h = h; s.corner = 0; s.flip = false;
    show(s);
    glReadPixels(0, 0, w, h, GL_RGBA, GL_UNSIGNED_BYTE, to);
}

}
