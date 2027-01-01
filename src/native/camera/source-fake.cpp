// A camera without a camera, for tests and design: a drawn scene, or a burst from
// disk, seen through a sensor that needs exposing and a lens that needs focusing,
// in a hand that shakes. RIME_CAMERA_FAKE chooses it; nothing else does.
#include "source.h"
#include <atomic>
#include <deque>
#include <ctime>
#include <filesystem>
#include <random>
#include <stdexcept>

namespace rime {
namespace {

int64_t now() { timespec t; ::clock_gettime(CLOCK_MONOTONIC, &t); return int64_t(t.tv_sec) * 1000000000 + t.tv_nsec; }

struct Scene {
    int w = 0, h = 0;                 // one value of each colour for every four pixels
    std::vector<std::array<Rgb, 1>> sharp;      // from sharp to blurred
    std::vector<Rgb> taken;           // the frames of a real burst, when there are several
    double light = 1;                 // full at 1 microsecond and gain 1 if this were 1
    LensInfo info;
    int best = 1800;                  // where this scene is in focus
};

Rgb blurred(const Rgb &in, int r)
{
    Rgb out;
    for (size_t c = 0; c < 3; c++) {
        const Image &s = in[c];
        Image a(s.w, s.h), o(s.w, s.h);
        parallel(s.h, [&](int from, int to) { for (int y = from; y < to; y++) { float sum = 0; for (int i = -r; i <= r; i++) sum += s.clamped(i, y); for (int x = 0; x < s.w; x++) { a.at(x, y) = sum / float(2 * r + 1); sum += s.clamped(x + r + 1, y) - s.clamped(x - r, y); } } });
        parallel(s.w, [&](int from, int to) { for (int x = from; x < to; x++) { float sum = 0; for (int i = -r; i <= r; i++) sum += a.clamped(x, i); for (int y = 0; y < s.h; y++) { o.at(x, y) = sum / float(2 * r + 1); sum += a.clamped(x, y + r + 1) - a.clamped(x, y - r); } } });
        out[c] = std::move(o);
    }
    return out;
}

// A street at dusk made of flat shapes: a sky, a sun, blocks with lit windows, a chart of colours, fine lines to focus on.
Rgb drawn(int w, int h, int variant)
{
    Rgb p{ Image(w, h), Image(w, h), Image(w, h) };
    const float aspect = float(w) / float(h);
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
            // The sensor lies on its side: what is up on the phone is left here.
            const float u = 1 - (float(y) + 0.5f) / float(h), v = (float(x) + 0.5f) / float(w) * aspect;      // u 0..1 across, v 0..aspect down
            std::array<float, 3> c{ 0.10f + 0.35f * v, 0.16f + 0.20f * v, 0.34f - 0.05f * v };
            const float sx = u - 0.68f, sy = v - 0.36f, sun = std::sqrt(sx * sx + sy * sy);
            if (sun < 0.055f) c = { 3.0f, 2.2f, 1.2f }; else { const float g = 0.28f * std::exp(-sun * 7); c[0] += g; c[1] += 0.6f * g; c[2] += 0.2f * g; }
            const int block = int(u * 6); const float top = 0.55f + 0.09f * float((block * 7 + variant * 3) % 5);
            if (v > top) {
                const float shade = 0.035f + 0.02f * float(block % 3);
                c = { shade * 1.1f, shade, shade * 1.15f };
                const float bu = u * 6 - float(block), bv = (v - top) * 12;
                const int wi = int(bu * 4), wj = int(bv);
                if (bu * 4 - wi > 0.3f && bu * 4 - wi < 0.75f && bv - wj > 0.3f && bv - wj < 0.8f && (wi * 5 + wj * 3 + block) % 4 < 2) c = { 0.55f, 0.36f, 0.14f };
            }
            if (v > 1.02f) {
                static constexpr float chart[8][3] = { { 0.45f, 0.10f, 0.08f }, { 0.10f, 0.30f, 0.12f }, { 0.08f, 0.12f, 0.42f }, { 0.60f, 0.50f, 0.08f }, { 0.36f, 0.18f, 0.12f }, { 0.55f, 0.55f, 0.55f }, { 0.18f, 0.18f, 0.18f }, { 0.04f, 0.04f, 0.04f } };
                const auto &q = chart[size_t(std::clamp(int(u * 8), 0, 7))]; c = { q[0], q[1], q[2] };
                if (v > 1.16f) { const float line = std::sin(u * float(w) * (0.4f + u)) > 0 ? 0.5f : 0.05f; c = { line, line, line }; }
            }
            p[0].at(x, y) = c[0]; p[1].at(x, y) = c[1]; p[2].at(x, y) = c[2];
        }
    });
    return p;
}

class Fake final : public Source {
    std::vector<Scene> scenes;
    size_t which = 0; bool running = false;
    Exposure set{ 10000, 1 };
    int lens = 0;
    uint32_t number = 0;
    int64_t due = 0;
    std::vector<float> hiss;
    struct Pending { uint32_t from; Exposure e; int focus; };
    std::deque<Pending> pending;
    int room = 12; std::shared_ptr<std::atomic<int>> out = std::make_shared<std::atomic<int>>(0);      // frames there is memory for, and those somebody still holds
    int width = 0, height = 0; double step = 0.5;      // step: of a pixel, in the scene's
    bool still = false, moving = false, sharp = false;
    double fps = 30, most = 0;

    static LensInfo info(size_t i)
    {
        LensInfo l;
        static const char *const roles[] = { "main", "wide", "front" }, *const names[] = { "Main", "Ultrawide", "Front" };
        l.role = roles[i]; l.name = names[i];
        static const Lens lenses[] = { { "Rime", "Test camera", 5.51, 26, 1.89, 50 }, { "Rime", "Test camera", 1.69, 12, 2.2, 50 }, { "Rime", "Test camera", 2.69, 20, 2.2, 50 } };
        l.lens = lenses[i]; l.zoom = i == 1 ? 0.48 : 1; l.rotate = i == 2 ? 270 : 90; l.mirror = i == 2; l.focuses = i == 0;
        l.longestUs = 250000;
        return l;
    }
public:
    explicit Fake(const std::string &what)
    {
        if (const char *s = std::getenv("RIME_CAMERA_FAKE_STILL")) still = *s == '1';
        if (const char *s = std::getenv("RIME_CAMERA_FAKE_MOVING")) moving = *s == '1';
        if (const char *s = std::getenv("RIME_CAMERA_FAKE_SHARP")) sharp = *s == '1';      // whatever the lens is told
        if (const char *s = std::getenv("RIME_CAMERA_FAKE_FPS")) fps = std::clamp(std::atof(s), 1.0, 240.0);
        for (size_t i = 0; i < 3; i++) {
            Scene s; s.info = info(i);
            if (what == "scene") {
                s.w = 526; s.h = 384; s.light = 1 / 9000.0;
                if (const char *d = std::getenv("RIME_CAMERA_FAKE_DARK")) s.light /= std::max(std::atof(d), 1.0);
                Rgb p = drawn(s.w, s.h, int(i));
                // Drawn as the back cameras lie; the front one lies the other way up.
                if (s.info.rotate == 270) for (Image &plane : p) std::reverse(plane.v.begin(), plane.v.end());
                // A warm evening, to be found by the white balance.
                for (float &v : p[0].v) v /= 1.95f;
                for (float &v : p[2].v) v /= 1.75f;
                s.sharp.push_back({ std::move(p) });
            } else {
                const std::string dir = what + "/" + s.info.role;
                if (!std::filesystem::exists(dir)) continue;
                Burst b = readBurst(dir);
                s.w = b.width / 2; s.h = b.height / 2;
                // Several pictures are shown one after the other, there and back, with the hand and the noise they have.
                for (Frame &f : b.frames) {
                    readFrame(b, f);
                    Rgb p{ Image(s.w, s.h), Image(s.w, s.h), Image(s.w, s.h) };
                    for (int y = 0; y < s.h; y++) for (int x = 0; x < s.w; x++) for (int q = 0; q < 4; q++) {
                        const int px = x * 2 + q % 2, py = y * 2 + q / 2, c = b.colour(px, py);
                        float v = std::max((float(f.raw.at(px, py)) - b.black[size_t(q)]) / (b.white - b.black[size_t(q)]), 0.f) * (c == 1 ? 0.5f : 1);
                        if (!b.shading.gains.empty()) {
                            const float gx = (float(x) + 0.5f) / float(s.w) * float(b.shading.w - 1), gy = (float(y) + 0.5f) / float(s.h) * float(b.shading.h - 1);
                            const int i2 = std::min(int(gx), b.shading.w - 2), j2 = std::min(int(gy), b.shading.h - 2);
                            const auto at = [&](int i, int j) { return b.shading.gains[size_t((j * b.shading.w + i) * 4 + (c == 0 ? 0 : c == 1 ? 1 : 3))]; };
                            const float tx = gx - float(i2), ty = gy - float(j2);
                            v *= (1 - ty) * ((1 - tx) * at(i2, j2) + tx * at(i2 + 1, j2)) + ty * ((1 - tx) * at(i2, j2 + 1) + tx * at(i2 + 1, j2 + 1));
                        }
                        p[size_t(c)].at(x, y) += v;
                    }
                    s.light = 1 / (f.exposureUs * f.gain);
                    f.raw = {};
                    s.taken.push_back(std::move(p));
                }
                s.info.ccm = b.ccm; s.info.rotate = b.rotate; s.info.mirror = b.mirror;
                // This light, and what others would be on the same sensor.
                for (const Illuminant &l : std::vector<Illuminant>{ { 2600, 0.60f, 1.66f }, { 4000, 0.85f, 1.19f }, { 5000, 1, 1 }, { 6500, 1.14f, 0.85f }, { 8000, 1.23f, 0.77f } })
                    s.info.whites.push_back({ l.kelvin, b.wb[0] * l.r, b.wb[2] * l.b });
                s.sharp.push_back({ s.taken.front() });
                if (s.taken.size() < 2) s.taken.clear();
            }
            for (int r : { 1, 3, 6, 12 }) s.sharp.push_back({ blurred(s.sharp[0][0], r) });
            scenes.push_back(std::move(s));
        }
        if (scenes.empty()) throw std::runtime_error("There is no camera in " + what);
        std::mt19937 rng(7); std::normal_distribution<float> normal;
        hiss.resize(1 << 16);
        for (float &v : hiss) v = normal(rng);
    }
    std::vector<LensInfo> lenses() override { std::vector<LensInfo> l; for (const Scene &s : scenes) l.push_back(s.info); return l; }
    void start(size_t i, int across) override
    {
        if (i >= scenes.size()) throw std::runtime_error("This camera isn't there.");
        which = i; running = true; pending.clear(); set = { 10000, 1 }; number = 0; due = now();
        width = scenes[i].w * 2 & ~3; height = scenes[i].h * 2 & ~1; step = 0.5;
        room = across == 1920 ? 20 : 12; out = std::make_shared<std::atomic<int>>(0);      // as many as the real one asks for
        if (across > width) { step = double(scenes[i].w) / across; width = across & ~3; height = across * 9 / 16 & ~1; }
    }
    void stop() override { running = false; }
    size_t spare() const override { return size_t(room) - 5; }
    void expose(const Exposure &e) override { if (std::fabs(e.us - (pending.empty() ? set : pending.back().e).us) > 0.5 || e.gain != (pending.empty() ? set : pending.back().e).gain) pending.push_back({ number + 2, e, -1 }); }
    void pace(double p) override { most = p; }
    void focus(int p) override { pending.push_back({ number + 1, pending.empty() ? set : pending.back().e, p }); }

    Raw next(int ms) override
    {
        if (!running) return {};
        // No room, no picture: a receiver has only so much memory, and waits for some of it to come back.
        if (out->load() >= room) { timespec d{ ms / 1000, ms % 1000 * 1000000L }; ::nanosleep(&d, nullptr); return {}; }
        const int64_t t = now();
        const int64_t each = int64_t(std::max(1e9 / (most > 0 ? std::min(most, fps) : fps), set.us * 1000));
        if (due > t) { const int64_t wait = std::min(due - t, int64_t(ms) * 1000000); timespec d{ wait / 1000000000, wait % 1000000000 }; ::nanosleep(&d, nullptr); if (due > now()) return {}; }
        due = std::max(due + each, now() - each);
        while (!pending.empty() && pending.front().from <= number) { set = pending.front().e; if (pending.front().focus >= 0) lens = pending.front().focus; pending.pop_front(); }
        const Scene &s = scenes[which];
        const double blur = s.info.focuses && !sharp ? std::fabs(lens - s.best) / 180.0 : 0;
        const size_t soft = blur < 0.5 ? 0 : blur < 1.6 ? 1 : blur < 4 ? 2 : blur < 8 ? 3 : 4;
        const bool real = soft == 0 && !s.taken.empty();
        const size_t there = real ? number % std::max<size_t>(2 * s.taken.size() - 2, 1) : 0;
        const Rgb &p = real ? s.taken[std::min(there, 2 * s.taken.size() - 2 - there)] : s.sharp[soft][0];
        const bool still = this->still || real;
        // A hand: slow drifts and a quick tremble.
        const double sec = double(number) / fps;
        const double hx = still ? 0 : 5 * std::sin(sec * 1.7) + 1.3 * std::sin(sec * 9.1), hy = still ? 0 : 4 * std::sin(sec * 1.3 + 1) + 1.1 * std::sin(sec * 8.3);
        const int stride = ((width / 4 * 5) + 63) / 64 * 64;
        out->fetch_add(1);
        std::shared_ptr<uint8_t> data(new uint8_t[size_t(stride) * size_t(height)], [out = out](uint8_t *d) { delete[] d; out->fetch_sub(1); });
        const float k = float(s.light * set.light()), shot = real ? 0 : float(2.2e-4 * set.gain), read = real ? 0 : float(3e-7 * set.gain * set.gain + 1e-7);
        const uint32_t seed = number * 2654435761u;
        parallel(height, [&](int from, int to) {
            std::vector<uint16_t> line(static_cast<size_t>(width));
            for (int y = from; y < to; y++) {
                uint32_t r = seed ^ uint32_t(y) * 40503u;
                const float sy = float((y + 0.5 - height * 0.5) * step + s.h * 0.5 - 0.5 + hy);
                const float cy = std::clamp(sy, 0.f, float(s.h - 1)); const int y0 = int(cy), y1 = std::min(y0 + 1, s.h - 1); const float fy = cy - y0;
                for (int x = 0; x < width; x++) {
                    const Image &c = p[size_t(std::array<int, 4>{ 0, 1, 1, 2 }[size_t((y & 1) * 2 + (x & 1))])];
                    const float cx = std::clamp(float((x + 0.5) * step - 0.5 + hx), 0.f, float(s.w - 1)); const int x0 = int(cx), x1 = std::min(x0 + 1, s.w - 1); const float fx = cx - x0;
                    const float a = c.at(x0, y0) + fx * (c.at(x1, y0) - c.at(x0, y0)), b = c.at(x0, y1) + fx * (c.at(x1, y1) - c.at(x0, y1));
                    float v = (a + fy * (b - a)) * k;
                    r = r * 1664525u + 1013904223u;
                    // Something bright goes by, from top to bottom of the upright picture.
                    if (moving && std::abs(y - height / 2) < 60 && std::abs(x - int(number * 12 % uint32_t(width))) < 40) v = 0.5f * float(set.light() * s.light);
                    v += hiss[r >> 16] * std::sqrt(shot * v + read);
                    line[size_t(x)] = uint16_t(std::clamp(int(v * 959 + 64.5f), 0, 1023));
                }
                uint8_t *d = data.get() + size_t(y) * size_t(stride);
                for (int x = 0; x < width; x += 4, d += 5) {
                    const uint16_t *q = &line[size_t(x)];
                    for (int i = 0; i < 4; i++) d[i] = uint8_t(q[i] >> 2);
                    d[4] = uint8_t((q[0] & 3) | (q[1] & 3) << 2 | (q[2] & 3) << 4 | (q[3] & 3) << 6);
                }
            }
        });
        Raw f;
        f.data = data;
        f.view = { data.get(), width, height, stride, { 0, 1, 1, 2 }, 64, 1023 };
        f.ns = now(); f.number = number++; f.taken = set; f.focus = lens;
        return f;
    }
};

}
std::unique_ptr<Source> makeFakeSource(const std::string &what) { return std::make_unique<Fake>(what); }
}
