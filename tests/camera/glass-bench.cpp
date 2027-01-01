// How much noise glass.cpp takes out, and what of the picture with it: a photo seen by a hand that shakes, with a piece of
// another moving across it, and noise that is known. Without a phone: OpenGL ES on whatever there is, or computed.
// BENCH_MOSAIC=1: as a sensor sees it, one colour a pixel, the others filled in, in square roots.
//     glass-bench <w> <h> <background.rgb> <bw> <bh> <mover.rgb> <mw> <mh> [noise] [frames] [soft] [strength] [out.rgb]
#include "glass.h"
#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <chrono>
#include <cstdio>
#include <cstdlib>
#include <fstream>
#include <iterator>
#include <random>

using namespace rime;
struct Photo { int w, h; std::vector<uint8_t> v; float at(int x, int y, int c) const { return float(v[size_t((std::clamp(y, 0, h - 1) * w + std::clamp(x, 0, w - 1)) * 3 + c)]) / 255; } };
// Cubic, so that what the filter is measured against is not softer between pixels than on them.
static float between(const Photo &p, float x, float y, int c)
{
    const int x0 = int(std::floor(x)), y0 = int(std::floor(y)); const float fx = x - float(x0), fy = y - float(y0);
    const auto w = [](float t, float *o) { o[0] = t * (-0.5f + t * (1 - 0.5f * t)); o[1] = 1 + t * t * (1.5f * t - 2.5f); o[2] = t * (0.5f + t * (2 - 1.5f * t)); o[3] = t * t * (0.5f * t - 0.5f); };
    float a[4], b[4], s = 0; w(fx, a); w(fy, b);
    for (int j = 0; j < 4; j++) for (int i = 0; i < 4; i++) s += a[i] * b[j] * p.at(x0 + i - 1, y0 + j - 1, c);
    return std::clamp(s, 0.f, 1.f);
}

int main(int n, char **v)
{
    if (n < 9) return 2;
    const auto arg = [&](int i, double d) { return n > i ? std::atof(v[i]) : d; };
    const int w = std::atoi(v[1]), h = std::atoi(v[2]), frames = int(arg(10, 24));
    const auto open = [](const char *f, int w, int h) { std::ifstream i(f, std::ios::binary); Photo p{ w, h, std::vector<uint8_t>(std::istreambuf_iterator<char>(i), {}) }; if (p.v.size() != size_t(w) * size_t(h) * 3) { std::fprintf(stderr, "%s has the wrong size\n", f); std::exit(2); } return p; };
    const Photo back = open(v[3], std::atoi(v[4]), std::atoi(v[5])), mover = open(v[6], std::atoi(v[7]), std::atoi(v[8]));
    const float noise = float(arg(9, 0.04)), soft = float(arg(11, 0)), strength = float(arg(12, 1));
    const auto get = reinterpret_cast<PFNEGLGETPLATFORMDISPLAYEXTPROC>(eglGetProcAddress("eglGetPlatformDisplayEXT"));
    const EGLDisplay d = get(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, nullptr);
    eglInitialize(d, nullptr, nullptr); eglBindAPI(EGL_OPENGL_ES_API);
    const EGLint wants[] = { EGL_CONTEXT_MAJOR_VERSION, 3, EGL_CONTEXT_MINOR_VERSION, 1, EGL_NONE };
    const EGLContext c = eglCreateContext(d, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, wants);
    if (!eglMakeCurrent(d, EGL_NO_SURFACE, EGL_NO_SURFACE, c)) { std::fprintf(stderr, "no OpenGL ES\n"); return 1; }
    Glass g;
    if (const std::string e = g.begin() + g.lacks(); !e.empty()) { std::fprintf(stderr, "%s\n", e.c_str()); return 1; }
    GLuint t[3]; glGenTextures(3, t);
    for (GLuint i : t) { glBindTexture(GL_TEXTURE_2D, i); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); }
    GLuint f; glGenFramebuffers(1, &f); glBindTexture(GL_TEXTURE_2D, t[1]); glTexStorage2D(GL_TEXTURE_2D, 1, GL_RGBA16F, w, h);
    glBindFramebuffer(GL_FRAMEBUFFER, f); glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, t[1], 0);
    const bool mosaic = std::getenv("BENCH_MOSAIC") != nullptr;
    const float bonus = std::getenv("BONUS") ? float(std::atof(std::getenv("BONUS"))) : 0.06f;
    std::mt19937 r(7); std::normal_distribution<float> one;
    float shakeX = 0, shakeY = 0, vx = 0, vy = 0;
    const int mw = w / 4, mh = h / 2;
    std::ofstream film; if (n > 13) film.open(v[13], std::ios::binary);
    std::ofstream raw; if (n > 14) raw.open(v[14], std::ios::binary);
    double late[4]{}; int lates = 0;
    for (int i = 0; i < frames; i++) {
        const float wasX = shakeX, wasY = shakeY, was = 9 * std::sin(float(i - 1) * 0.3f);
        vx = 0.85f * vx + 0.6f * one(r); vy = 0.85f * vy + 0.6f * one(r); shakeX += vx; shakeY += vy;
        const float ox = 60 + shakeX, oy = 60 + shakeY, px = float(w) * 0.1f + float(i) * 7.3f, py = float(h) * 0.25f + 9 * std::sin(float(i) * 0.3f);
        std::vector<float> clean(size_t(w) * size_t(h) * 3), dirty(clean.size()), hiss(clean.size());
        for (float &x : hiss) x = one(r);
        if (soft > 0) for (int k = 0; k < 2; k++) {      // as a phone's own processing leaves it
            std::vector<float> o = hiss;
            for (size_t j = 3; j + 3 < o.size(); j++) { const size_t s = k ? size_t(w) * 3 : 3; if (j >= s && j + s < o.size()) hiss[j] = (o[j] + soft * (o[j - s] + o[j + s])) / std::sqrt(1 + 2 * soft * soft); }
        }
        std::vector<char> moving(size_t(w) * size_t(h));
        parallel(h, [&](int from, int to) { for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
            const float mx = float(x) - px, my = float(y) - py; const bool in = mx >= 0 && my >= 0 && mx < float(mw) && my < float(mh);
            moving[size_t(y * w + x)] = in;
            for (int k = 0; k < 3; k++) {
                const float q = in ? between(mover, mx + 20, my + 20, k) : between(back, float(x) + ox, float(y) + oy, k);
                const size_t o = size_t(y * w + x) * 3 + size_t(k);
                clean[o] = q; dirty[o] = std::clamp(q + noise * (0.5f + std::sqrt(q)) * hiss[o], 0.f, 1.f);
            }
        } });
        if (mosaic) {
            std::vector<float> one(size_t(w) * size_t(h));
            const auto at = [&](int x, int y) { return one[size_t((std::clamp(y, 0, h - 1) ^ ((y < 0 || y >= h) ? 1 : 0)) * w + (std::clamp(x, 0, w - 1) ^ ((x < 0 || x >= w) ? 1 : 0)))]; };
            for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) { const size_t i = size_t(y * w + x); const float q = clean[i * 3 + size_t((x & 1) + (y & 1))]; one[i] = q * q + 2 * q * noise * hiss[i * 3]; }
            parallel(h, [&](int from, int to) { for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
                const float c = at(x, y), n = at(x, y - 1), s = at(x, y + 1), a = at(x - 1, y), e = at(x + 1, y), ns = at(x, y - 2) + at(x, y + 2), ew = at(x - 2, y) + at(x + 2, y), far = ns + ew;
                const float d = at(x - 1, y - 1) + at(x + 1, y - 1) + at(x - 1, y + 1) + at(x + 1, y + 1); const bool kx = x & 1, ky = y & 1; float o[3];
                if (kx == ky) { const float g = (4 * c + 2 * (n + s + a + e) - far) / 8, z = (6 * c + 2 * d - 1.5f * far) / 8; o[0] = kx ? z : c; o[1] = g; o[2] = kx ? c : z; }
                else { const float across = (5 * c + 4 * (a + e) - d - ew + 0.5f * ns) / 8, down = (5 * c + 4 * (n + s) - d - ns + 0.5f * ew) / 8; o[0] = ky ? down : across; o[1] = c; o[2] = ky ? across : down; }
                for (int k = 0; k < 3; k++) dirty[size_t(y * w + x) * 3 + size_t(k)] = std::sqrt(std::clamp(o[k], 0.f, 1.f));
            } });
        }
        std::vector<uint8_t> eight(size_t(w) * size_t(h) * 4, 255);
        for (size_t p = 0; p < size_t(w) * size_t(h); p++) for (size_t k = 0; k < 3; k++) eight[p * 4 + k] = uint8_t(std::lround(dirty[p * 3 + k] * 255));
        glBindTexture(GL_TEXTURE_2D, t[0]); glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, eight.data());
        glFinish(); const auto start = std::chrono::steady_clock::now();
        Glass::Input in; in.texture = t[0]; in.w = w; in.h = h; in.apart = mosaic ? 2 : 1;
        if (mosaic) in.hand = { (wasX - shakeX) * -1 / float(w), (wasY - shakeY) * -1 / float(h), noise * bonus };
        g.picture(in, strength);
        glFinish(); const double ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - start).count();
        int fw = 0, fh = 0; std::vector<float> off[2]; const auto way = g.followed(fw, fh);
        for (int y = 2; y < fh - 2; y++) for (int x = 2; x < fw - 2; x++) {
            const int cx = x * 16 + 8, cy = y * 16 + 8; const char m = moving[size_t(cy * w + cx)];
            bool same = true; for (int k : { -24, 24 }) same &= moving[size_t(cy * w + cx + k)] == m && moving[size_t((cy + k) * w + cx)] == m;
            if (!same) continue;
            const float tx = m ? -7.3f : shakeX - wasX, ty = m ? was - 9 * std::sin(float(i) * 0.3f) : shakeY - wasY;
            off[size_t(m)].push_back(std::hypot(way[size_t(y * fw + x) * 2] - tx, way[size_t(y * fw + x) * 2 + 1] - ty));
        }
        const auto part = [](std::vector<float> &v, double p) { if (v.empty()) return 0.f; std::sort(v.begin(), v.end()); return v[size_t(double(v.size() - 1) * p)]; };
        glBindFramebuffer(GL_FRAMEBUFFER, f);
        Glass::Show s; s.w = w; s.h = h; g.show(s);
        std::vector<float> got(size_t(w) * size_t(h) * 4); glReadPixels(0, 0, w, h, GL_RGBA, GL_FLOAT, got.data());
        double e[4]{}; size_t count[2]{};
        for (size_t p = 0; p < moving.size(); p++) { const size_t m = size_t(moving[p]); count[m]++; for (size_t k = 0; k < 3; k++) { const double a = double(got[p * 4 + k] - clean[p * 3 + k]), b = double(eight[p * 4 + k]) / 255 - double(clean[p * 3 + k]); e[m] += a * a; e[2 + m] += b * b; } }
        const auto db = [&](double s, size_t n) { return 10 * std::log10(1 / std::max(s / double(n * 3), 1e-12)); };
        const double all[4] = { db(e[2], count[0]), db(e[0], count[0]), db(e[3], count[1]), db(e[1], count[1]) };
        if (i >= frames / 2) { for (int k = 0; k < 4; k++) late[k] += all[k]; lates++; }
        if (i < 3 || i == frames - 1) std::printf("%3d  still %.2f -> %.2f dB   moving %.2f -> %.2f dB   noise said %.4f   %.0f ms   off by %.2f %.2f, %.2f %.2f px\n", i, all[0], all[1], all[2], all[3], double(std::sqrt(g.noise()[3])), ms, double(part(off[0], 0.5)), double(part(off[0], 0.9)), double(part(off[1], 0.5)), double(part(off[1], 0.9)));
        if (film.is_open()) for (size_t p = 0; p < moving.size(); p++) for (size_t k = 0; k < 3; k++) film.put(char(std::lround(std::clamp(got[p * 4 + k], 0.f, 1.f) * 255)));
        if (raw.is_open()) for (size_t p = 0; p < moving.size(); p++) raw.write(reinterpret_cast<char *>(&eight[p * 4]), 3);
    }
    if (const GLenum e = glGetError()) { std::printf("GL error %x\n", e); return 1; }
    std::printf("second half: still %+.2f dB, moving %+.2f dB (%.2f, %.2f)\n", (late[1] - late[0]) / lates, (late[3] - late[2]) / lates, late[1] / lates, late[3] / lates);
}
