#include "live.h"

namespace rime {

static float smooth(float a, float b, float v) { const float t = std::clamp((v - a) / (b - a), 0.f, 1.f); return t * t * (3 - 2 * t); }

std::array<float, 3> coloured(std::array<float, 3> v, const Live &l)
{
    const float full = std::max({ v[0], v[1], v[2] });
    for (size_t c = 0; c < 3; c++) v[c] = std::max(v[c], 0.f) * l.wb[c];
    const float blind = smooth(0.86f, 0.985f, full), top = std::max({ v[0], v[1], v[2] }), low = std::min({ l.wb[0], l.wb[1], l.wb[2] });
    for (float &c : v) c += blind * (std::max(top * 0.96f, low) - c);
    std::array<float, 3> o;
    for (size_t c = 0; c < 3; c++) o[c] = l.ccm[c * 3] * v[0] + l.ccm[c * 3 + 1] * v[1] + l.ccm[c * 3 + 2] * v[2];
    const float lum = std::max(0.2126f * o[0] + 0.7152f * o[1] + 0.0722f * o[2], 1e-6f), least = std::min({ o[0], o[1], o[2] });
    if (least < 0) { const float k = lum / (lum - least); for (float &c : o) c = lum + (c - lum) * k; }
    return o;
}

void look(const Measured &m, float ev, Live &l, const Live *before)
{
    std::array<uint32_t, 256> histogram{};
    constexpr int w = Measured::kW, h = Measured::kH;
    std::array<float, size_t(w) * h> lum;
    for (size_t i = 0; i < m.cells.size(); i++) {
        const auto o = coloured({ m.cells[i].r, m.cells[i].g, m.cells[i].b }, l);
        lum[i] = std::max(0.2126f * o[0] + 0.7152f * o[1] + 0.0722f * o[2], 0.f);
        histogram[size_t(std::clamp(int(std::sqrt(std::max({ o[0], o[1], o[2], 0.f }) * 0.6f + lum[i] * 0.4f) * 255), 0, 255))]++;
    }
    l.tone = autoTone(histogram, ev);
    for (int pass = 0; pass < 2; pass++) {
        std::array<float, size_t(w) * h> out;
        for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
            float sum = 0, all = 0;
            for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
                if (x + i < 0 || x + i >= w || y + j < 0 || y + j >= h) continue;
                const float k = float((2 - std::abs(i)) * (2 - std::abs(j)));
                sum += k * lum[size_t((y + j) * w + x + i)]; all += k;
            }
            out[size_t(y * w + x)] = sum / all;
        }
        lum = out;
    }
    l.around = lum;
    if (!before) return;
    const auto near = [](float from, float to, float go) { return from + go * (to - from); };
    l.tone.gain = near(before->tone.gain, l.tone.gain, 0.2f); l.tone.lift = near(before->tone.lift, l.tone.lift, 0.2f); l.tone.black = near(before->tone.black, l.tone.black, 0.2f);
    for (size_t i = 0; i < l.around.size(); i++) l.around[i] = near(before->around[i], l.around[i], 0.5f);
}

std::array<float, 3> shown(const std::array<float, 3> &light, float around, const Live &l)
{
    const Tone &t = l.tone;
    const float lum = std::max(0.2126f * light[0] + 0.7152f * light[1] + 0.0722f * light[2], 1e-6f), here = std::max(around + 0.25f * (lum - around), 0.f);
    // finish.cpp's fuse(), with the weights of the surroundings instead of a pyramid.
    float e = 0, all = 0;
    for (int i = 0; i < 3; i++) {
        const float g = t.gain * std::pow(t.lift, float(i) / 2), off = (encode(shoulder(here * g)) - 0.52f) / 0.23f, k = std::exp(-0.5f * off * off) + 1e-4f;
        e += k * encode(shoulder(lum * g)); all += k;
    }
    e = std::clamp((e / all - t.black) / (1 - t.black), 0.f, 1.2f);
    const float bright = decode(e), k = bright / lum;
    std::array<float, 3> c{ light[0] * k, light[1] * k, light[2] * k };
    const float hi = std::max({ c[0], c[1], c[2] });
    if (hi > 0.8f) {
        const float s = std::max((shoulder((hi - 0.8f) / 0.8f * 0.6f + 0.6f) - 0.6f) / 0.4f * 0.2f + 0.8f, 0.8f), f = hi > bright + 1e-4f ? std::clamp((s - bright) / (hi - bright), 0.f, 1.f) : 1.f;
        for (float &v : c) v = bright + (v - bright) * f;
    }
    for (float &v : c) v = contrast(std::clamp(encode(std::max(v, 0.f)), 0.f, 1.f));
    const float y = 0.2126f * c[0] + 0.7152f * c[1] + 0.0722f * c[2];
    for (float &v : c) v = std::clamp(y + kVivid * (v - y), 0.f, 1.f);
    if (l.look && l.look->cube.n) {
        std::array<float, 3> q = c;
        l.look->cube.apply(q[0], q[1], q[2]);
        for (size_t i = 0; i < 3; i++) c[i] = std::clamp(c[i] + l.strength * (q[i] - c[i]), 0.f, 1.f);
    }
    return c;
}

std::array<float, 6> placing(const Live &l)
{
    // Upright place to a place in the crop as the sensor lies, the other way round from finish.cpp's.
    std::array<float, 6> p;
    switch (l.rotate) {
    case 90: p = { 0, 1, 0, -1, 0, 1 }; break;
    case 180: p = { -1, 0, 1, 0, -1, 1 }; break;
    case 270: p = { 0, -1, 1, 1, 0, 0 }; break;
    default: p = { 1, 0, 0, 0, 1, 0 };
    }
    if (l.mirror) { p[2] += p[0]; p[0] = -p[0]; p[5] += p[3]; p[3] = -p[3]; }
    return { p[0] * l.crop.w, p[1] * l.crop.w, p[2] * l.crop.w + l.crop.x, p[3] * l.crop.h, p[4] * l.crop.h, p[5] * l.crop.h + l.crop.y };
}

std::vector<uint32_t> small(const RawView &v, const Live &l, int w, int h)
{
    std::vector<uint32_t> out(size_t(w) * size_t(h));
    const auto p = placing(l);
    const float k = 1 / (v.white - v.black);
    for (int y = 0; y < h; y++) for (int x = 0; x < w; x++) {
        std::array<float, 3> sum{};
        // Four quads for each pixel, or the noise of one shows.
        for (int i = 0; i < 4; i++) {
            const float a = (float(x) + 0.25f + 0.5f * float(i % 2)) / float(w), b = (float(y) + 0.25f + 0.5f * float(i / 2)) / float(h);
            const int sx = std::clamp(int((p[0] * a + p[1] * b + p[2]) * float(v.width)), 0, v.width - 2) & ~1, sy = std::clamp(int((p[3] * a + p[4] * b + p[5]) * float(v.height)), 0, v.height - 2) & ~1;
            for (int q = 0; q < 4; q++) {
                const int px = sx + q % 2;
                const uint8_t *g = v.data + size_t(sy + q / 2) * size_t(v.stride) + px / 4 * 5;
                const float raw = (float(g[px % 4] << 2 | (g[4] >> (px % 4 * 2) & 3)) - v.black) * k;
                sum[size_t(v.cfa[size_t(q)])] += raw * (v.cfa[size_t(q)] == 1 ? 0.125f : 0.25f);
            }
        }
        const float a = (float(x) + 0.5f) / float(w), b = (float(y) + 0.5f) / float(h);
        const int cx = std::clamp(int((p[0] * a + p[1] * b + p[2]) * Measured::kW), 0, Measured::kW - 1), cy = std::clamp(int((p[3] * a + p[4] * b + p[5]) * Measured::kH), 0, Measured::kH - 1);
        const auto c = shown(coloured(sum, l), l.around[size_t(cy * Measured::kW + cx)], l);
        out[size_t(y * w + x)] = 0xff000000u | uint32_t(c[2] * 255 + 0.5f) << 16 | uint32_t(c[1] * 255 + 0.5f) << 8 | uint32_t(c[0] * 255 + 0.5f);
    }
    return out;
}

std::vector<uint32_t> atlas(const Cube &c)
{
    const int n = c.n;
    std::vector<uint32_t> out(size_t(n) * size_t(n) * size_t(n));
    for (int b = 0; b < n; b++) for (int g = 0; g < n; g++) for (int r = 0; r < n; r++) {
        const float *v = &c.rgb[(size_t(b) * size_t(n) * size_t(n) + size_t(g) * size_t(n) + size_t(r)) * 3];
        const auto byte = [&](int i) { return uint32_t(std::clamp(v[i], 0.f, 1.f) * 255 + 0.5f); };
        out[size_t(g) * size_t(n) * size_t(n) + size_t(b) * size_t(n) + size_t(r)] = 0xff000000u | byte(2) << 16 | byte(1) << 8 | byte(0);
    }
    return out;
}

}
