// Many raw frames into one picture, with colour at every pixel.
//
// After Wronski et al., "Handheld multi-frame super-resolution" (2019). A hand is
// never still, so between frames each colour lands on other parts of the scene.
// Every sample of every frame is laid where it belongs, and each output pixel
// gathers the samples around it, along edges and not across them. That takes the
// place of guessing two colours out of three, brings out detail finer than one
// frame has, and averages the noise away. What does not agree with the reference
// frame, because it moved, is left out.
#include "photo.h"
#include <mutex>

namespace rime {

// Colour of a quad: red, green, blue at half size, in the reference's light.
static Rgb guide(const Burst &b, const Frame &f)
{
    Rgb g{ Image(b.width / 2, b.height / 2), Image(b.width / 2, b.height / 2), Image(b.width / 2, b.height / 2) };
    parallel(b.height / 2, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int i = 0; i < 4; i++) {
            const uint16_t *s = f.raw.row(2 * y + i / 2) + i % 2;
            const float black = b.black[size_t(i)], k = 1 / (b.white - black) / f.scale * (b.cfa[size_t(i)] == 1 ? 0.5f : 1.f);
            float *d = g[size_t(b.cfa[size_t(i)])].row(y);
            for (int x = 0; x < b.width / 2; x++) d[x] += (float(s[2 * x]) - black) * k;
        }
    });
    return g;
}

static Image mean3(const Image &in)
{
    Image out(in.w, in.h);
    parallel(in.h, [&](int from, int to) {
        for (int y = from; y < to; y++) {
            const float *p = in.row(std::max(y - 1, 0)), *q = in.row(y), *r = in.row(std::min(y + 1, in.h - 1));
            float *d = out.row(y);
            for (int x = 1; x < in.w - 1; x++) d[x] = (p[x - 1] + p[x] + p[x + 1] + q[x - 1] + q[x] + q[x + 1] + r[x - 1] + r[x] + r[x + 1]) / 9;
            d[0] = d[1]; d[in.w - 1] = d[in.w - 2];
        }
    });
    return out;
}

Noise measureNoise(const Burst &b, const Frame &ref, const Frame &other, const Flow &flow)
{
    // Two pictures of the same thing differ by twice the noise. Where the scene has detail they differ by more, so of
    // all tiles of one brightness a quieter one is taken.
    constexpr int kBins = 24, side = 8;
    std::array<std::vector<float>, kBins> found;
    std::mutex *lock = new std::mutex;
    parallel(flow.x.h, [&](int from, int to) {
        std::array<std::vector<float>, kBins> mine;
        for (int ty = from; ty < to; ty += 2) for (int tx = 0; tx < flow.x.w; tx += 2) {
            const int dx = 2 * int(std::lround(flow.x.at(tx, ty) / 2)), dy = 2 * int(std::lround(flow.y.at(tx, ty) / 2));
            const int x0 = (tx + 1) * flow.step - side, y0 = (ty + 1) * flow.step - side;
            if (x0 < 0 || y0 < 0 || x0 + dx < 0 || y0 + dy < 0 || x0 + dx + 2 * side > b.width || y0 + dy + 2 * side > b.height || x0 + 2 * side > b.width || y0 + 2 * side > b.height) continue;
            for (int c = 0; c < 4; c++) {
                const float k = 1 / (b.white - b.black[size_t(c)]);
                float sum = 0, mean = 0, square = 0; bool full = false;
                for (int y = c / 2; y < 2 * side; y += 2) for (int x = c % 2; x < 2 * side; x += 2) {
                    const float p = (float(ref.raw.at(x0 + x, y0 + y)) - b.black[size_t(c)]) * k;
                    const float q = (float(other.raw.at(x0 + x + dx, y0 + y + dy)) - b.black[size_t(c)]) * k / other.scale;
                    full |= p > 0.95f || q * other.scale > 0.95f;
                    mean += p + q; sum += p - q; square += (p - q) * (p - q);
                }
                if (full) continue;
                constexpr float n = side * side;
                mean /= 2 * n;
                const float var = (square - sum * sum / n) / (n - 1) / (1 + 1 / other.scale);
                const int bin = std::clamp(int(std::sqrt(std::max(mean, 0.f)) * kBins), 0, kBins - 1);
                mine[size_t(bin)].push_back(var);
            }
        }
        const std::lock_guard held(*lock);
        for (size_t i = 0; i < kBins; i++) found[i].insert(found[i].end(), mine[i].begin(), mine[i].end());
    });
    delete lock;
    // variance = shot * brightness + read, by weighted least squares.
    double s = 0, sx = 0, sy = 0, sxx = 0, sxy = 0;
    for (int i = 0; i < kBins; i++) {
        auto &v = found[size_t(i)];
        if (v.size() < 24) continue;
        const auto at = v.begin() + std::ptrdiff_t(v.size() * 3 / 10);
        std::nth_element(v.begin(), at, v.end());
        const double y = *at * 1.08, m = (i + 0.5) / kBins, x = m * m;
        const double w = std::min<double>(double(v.size()), 2000) / std::pow(y + 1e-7, 2);
        s += w; sx += w * x; sy += w * y; sxx += w * x * x; sxy += w * x * y;
    }
    if (s <= 0) return { 2e-4f, 2e-6f };
    const double det = s * sxx - sx * sx;
    double shot = det > 1e-12 * s * sxx ? (s * sxy - sx * sy) / det : 0;
    shot = std::max(shot, 1e-6);
    double read = (sy - shot * sx) / s;
    if (read < 1e-7) { read = 1e-7; shot = std::max(1e-6, (sxy - read * sx) / sxx); }
    return { float(std::min(shot, 0.2)), float(std::min(read, 0.02)) };
}

// How far to believe a frame at each quad, 0 to 1.
static Image agreement(const Rgb &mean, const Rgb &var, const Rgb &other, const Flow &flow, const Noise &noise, float scale)
{
    const int w = mean[0].w, h = mean[0].h;
    Rgb om{ mean3(other[0]), mean3(other[1]), mean3(other[2]) };
    Image r(w, h);
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) {
            float *d = r.row(y);
            for (int x = 0; x < w; x++) {
                const float gx = (2 * x + 1.f) / flow.step - 1, gy = (2 * y + 1.f) / flow.step - 1;
                const float fx = flow.x.bilinear(gx, gy) / 2, fy = flow.y.bilinear(gx, gy) / 2;
                // Where neighbouring tiles went to different places something moves, and less is forgiven.
                const int tx = std::clamp(int(gx), 0, flow.x.w - 2), ty = std::clamp(int(gy), 0, flow.x.h - 2);
                float lo = 1e9f, hi = -1e9f, lo2 = 1e9f, hi2 = -1e9f;
                for (int i = 0; i < 4; i++) {
                    const float a = flow.x.at(tx + i % 2, ty + i / 2), b = flow.y.at(tx + i % 2, ty + i / 2);
                    lo = std::min(lo, a); hi = std::max(hi, a); lo2 = std::min(lo2, b); hi2 = std::max(hi2, b);
                }
                const float s = (hi - lo) * (hi - lo) + (hi2 - lo2) * (hi2 - lo2) > 3.f ? 2.f : 12.f;
                float ratio = 0;
                bool full = false;
                const float px = x + fx, py = y + fy;
                if (px < 0 || py < 0 || px > w - 1 || py > h - 1) { d[x] = 0; continue; }
                for (size_t c = 0; c < 3; c++) {
                    const float m = mean[c].at(x, y), o = om[c].bilinear(px, py);
                    const float n = noise.at(m) * (c == 1 ? 0.5f : 1.f);
                    const float dn = n * (1 + 1 / scale) / 9;            // what noise alone makes of the difference of two means
                    const float dd = (m - o) * (m - o);
                    const float less = dd * dd / (dd + 3 * dn);
                    ratio += less / std::max(var[c].at(x, y), n * 0.5f);
                    full |= o * scale > 0.94f && scale > 1.01f;
                }
                d[x] = full ? 0 : std::clamp(s * std::exp(-ratio) - 0.12f, 0.f, 1.f);
            }
        }
    });
    // The worst of the neighbourhood, so that no rim of something moving is left behind.
    Image wide(w, h), out(w, h);
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
            float v = 1;
            for (int i = -2; i <= 2; i++) v = std::min(v, r.row(y)[std::clamp(x + i, 0, w - 1)]);
            wide.at(x, y) = v;
        }
    });
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
            float v = 1;
            for (int i = -2; i <= 2; i++) v = std::min(v, wide.row(std::clamp(y + i, 0, h - 1))[x]);
            out.at(x, y) = v;
        }
    });
    return out;
}

struct Spread { Image a, b, c; };      // covariance of the gathering window at each quad, in raw pixels

static Spread windows(const Rgb &g, const Noise &noise)
{
    const int w = g[0].w, h = g[0].h;
    // Brightness with even noise: 1 is one frame's noise in it.
    Image l(w, h);
    const float a = noise.shot / 6, r = noise.read / 6 + 1e-9f;       // the mean of four samples weighted 1 2 1
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
            const float v = std::max(0.25f * g[0].at(x, y) + 0.5f * g[1].at(x, y) + 0.25f * g[2].at(x, y), 0.f);
            l.at(x, y) = a > 1e-9f ? 2 / a * std::sqrt(a * v + r) : v / std::sqrt(r);
        }
    });
    Spread s{ Image(w, h), Image(w, h), Image(w, h) };
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
            float xx = 0, xy = 0, yy = 0;
            for (int j = -1; j <= 1; j++) for (int i = -1; i <= 1; i++) {
                const float dx = l.clamped(x + i + 1, y + j) - l.clamped(x + i - 1, y + j) + 0.5f * (l.clamped(x + i + 1, y + j + 1) - l.clamped(x + i - 1, y + j + 1) + l.clamped(x + i + 1, y + j - 1) - l.clamped(x + i - 1, y + j - 1));
                const float dy = l.clamped(x + i, y + j + 1) - l.clamped(x + i, y + j - 1) + 0.5f * (l.clamped(x + i + 1, y + j + 1) - l.clamped(x + i + 1, y + j - 1) + l.clamped(x + i - 1, y + j + 1) - l.clamped(x + i - 1, y + j - 1));
                const float k = (i ? 1.f : 2.f) * (j ? 1.f : 2.f) / 16;
                xx += k * dx * dx; xy += k * dx * dy; yy += k * dy * dy;
            }
            const float half = (xx + yy) / 2, root = std::sqrt((xx - yy) * (xx - yy) / 4 + xy * xy);
            const float l1 = half + root, l2 = std::max(half - root, 0.f);
            // Noise alone gives each direction 3 (the filter's own squares: 2 * (1 + 1/4 + 1/4)).
            const float strength = std::sqrt(std::max(l1, 0.f) / 3);
            const float flat = std::clamp(1.6f - strength * 0.35f, 0.f, 1.f);
            const float line = l1 > 0 ? std::sqrt((l1 - l2) / (l1 + l2 + 3)) : 0;
            constexpr float fine = 0.33f, wide = 1.05f;
            const float across = fine * (1 - flat) / (1 + 0.4f * line) + wide * flat, along = fine * (1 - flat) * (1 + 2.2f * line) + wide * flat;
            // The direction of the strongest change is across the edge.
            float ex = xy, ey = l1 - xx;
            if (std::fabs(ex) + std::fabs(ey) < 1e-6f) { ex = xx >= yy ? 1 : 0; ey = 1 - ex; }
            const float n = 1 / std::sqrt(ex * ex + ey * ey);
            ex *= n; ey *= n;
            const float k1 = across * across, k2 = along * along;
            s.a.at(x, y) = k1 * ex * ex + k2 * ey * ey;
            s.b.at(x, y) = (k1 - k2) * ex * ey;
            s.c.at(x, y) = k1 * ey * ey + k2 * ex * ex;
        }
    });
    return s;
}

Rgb demosaic(const Burst &b, const Frame &f)
{
    const int w = b.width, h = b.height;
    Image s(w, h);
    // Even colours first, so that an edge in brightness is one in every colour.
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
            const size_t i = size_t((y & 1) * 2 + (x & 1));
            s.at(x, y) = (float(f.raw.at(x, y)) - b.black[i]) / (b.white - b.black[i]) / f.scale * b.wb[size_t(b.cfa[i])];
        }
    });
    const auto at = [&](int x, int y) { if (x < 0) x = -x; if (y < 0) y = -y; if (x >= w) x = 2 * w - 2 - x; if (y >= h) y = 2 * h - 2 - y; return s.at(x, y); };
    Image green(w, h);
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
            if (b.colour(x, y) == 1) { green.at(x, y) = s.at(x, y); continue; }
            const float c = at(x, y);
            const float gn = at(x, y - 1), gs = at(x, y + 1), gw = at(x - 1, y), ge = at(x + 1, y);
            const float cn = at(x, y - 2), cs = at(x, y + 2), cw = at(x - 2, y), ce = at(x + 2, y);
            constexpr float eps = 1e-4f;
            const auto weight = [&](float d) { return 1 / (eps + d * d); };
            const float wn = weight(std::fabs(gn - gs) + std::fabs(c - cn) + std::fabs(gn - at(x, y - 3))), ws = weight(std::fabs(gn - gs) + std::fabs(c - cs) + std::fabs(gs - at(x, y + 3)));
            const float ww = weight(std::fabs(gw - ge) + std::fabs(c - cw) + std::fabs(gw - at(x - 3, y))), we = weight(std::fabs(gw - ge) + std::fabs(c - ce) + std::fabs(ge - at(x + 3, y)));
            const float v = wn * (gn + (c - cn) / 2) + ws * (gs + (c - cs) / 2) + ww * (gw + (c - cw) / 2) + we * (ge + (c - ce) / 2);
            const float lo = std::min({ gn, gs, gw, ge }), hi = std::max({ gn, gs, gw, ge }), room = (hi - lo) / 2 + 1e-3f;
            green.at(x, y) = std::clamp(v / (wn + ws + ww + we), lo - room, hi + room);
        }
    });
    Rgb out{ Image(w, h), Image(w, h), Image(w, h) };
    const auto diff = [&](int x, int y) { if (x < 0) x = -x; if (y < 0) y = -y; if (x >= w) x = 2 * w - 2 - x; if (y >= h) y = 2 * h - 2 - y; return s.at(x, y) - green.at(x, y); };
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int x = 0; x < w; x++) {
            const int c = b.colour(x, y);
            const float g = green.at(x, y);
            float red, blue;
            if (c == 1) {
                const float across = (diff(x - 1, y) + diff(x + 1, y)) / 2, down = (diff(x, y - 1) + diff(x, y + 1)) / 2;
                const bool redRow = b.colour(x + 1, y) == 0;
                red = redRow ? across : down; blue = redRow ? down : across;
            } else {
                const float own = s.at(x, y) - g, rest = (diff(x - 1, y - 1) + diff(x + 1, y - 1) + diff(x - 1, y + 1) + diff(x + 1, y + 1)) / 4;
                red = c == 0 ? own : rest; blue = c == 0 ? rest : own;
            }
            out[0].at(x, y) = (g + red) / b.wb[0]; out[1].at(x, y) = g / b.wb[1]; out[2].at(x, y) = (g + blue) / b.wb[2];
        }
    });
    return out;
}

struct Taken { const Frame *f; const Flow *flow; const Image *believe; };

static Merged gather(const Burst &b, const std::vector<Taken> &all, const Spread &s, const Rgb &plain, float scale)
{
    Merged m;
    const int ow = int(std::lround(b.width * scale)), oh = int(std::lround(b.height * scale));
    for (auto &p : m.rgb) p = Image(ow, oh);
    // e^-x in steps of a 64th.
    std::array<float, 64 * 16 + 1> fall;
    for (size_t i = 0; i < fall.size(); i++) fall[i] = i == fall.size() - 1 ? 0 : std::exp(-float(i) / 64);
    parallel(oh, [&](int from, int to) {
        const size_t across = size_t(ow);
        std::vector<float> sum(across * 3), weight(across * 3), ia(across), ib(across), ic(across);
        for (int oy = from; oy < to; oy++) {
            const float ly = (oy + 0.5f) / scale - 0.5f;
            std::fill(sum.begin(), sum.end(), 0.f); std::fill(weight.begin(), weight.end(), 0.f);
            for (int ox = 0; ox < ow; ox++) {
                const float hx = ((ox + 0.5f) / scale - 1) / 2, hy = (ly - 0.5f) / 2;
                const float a = s.a.bilinear(hx, hy), bb = s.b.bilinear(hx, hy), c = s.c.bilinear(hx, hy);
                const float d = 64 * 0.5f / std::max(a * c - bb * bb, 1e-6f);
                ia[size_t(ox)] = c * d; ib[size_t(ox)] = -2 * bb * d; ic[size_t(ox)] = a * d;
            }
            for (const Taken &t : all) {
                std::array<float, 4> k, black;
                for (size_t i = 0; i < 4; i++) { black[i] = b.black[i]; k[i] = 1 / (b.white - b.black[i]) / t.f->scale; }
                // A frame that had more light counts for more.
                const float worth = t.f->scale;
                for (int ox = 0; ox < ow; ox++) {
                    const float lx = (ox + 0.5f) / scale - 0.5f;
                    float px = lx, py = ly, r = worth;
                    if (t.flow) {
                        const float believe = t.believe->bilinear((lx - 0.5f) / 2, (ly - 0.5f) / 2);
                        if (believe <= 0.01f) continue;
                        r *= believe;
                        const float gx = (lx + 0.5f) / t.flow->step - 1, gy = (ly + 0.5f) / t.flow->step - 1;
                        px += t.flow->x.bilinear(gx, gy); py += t.flow->y.bilinear(gx, gy);
                    }
                    const int cx = int(std::lround(px)), cy = int(std::lround(py));
                    if (cx < 1 || cy < 1 || cx > b.width - 2 || cy > b.height - 2) continue;
                    const float A = ia[size_t(ox)], B = ib[size_t(ox)], C = ic[size_t(ox)];
                    for (int j = -1; j <= 1; j++) {
                        const uint16_t *line = t.f->raw.row(cy + j);
                        const float dy = cy + j - py;
                        for (int i = -1; i <= 1; i++) {
                            const float dx = cx + i - px;
                            const float e = A * dx * dx + B * dx * dy + C * dy * dy;
                            const float g = r * fall[size_t(std::min(int(e), int(fall.size()) - 1))];
                            const size_t q = size_t(((cy + j) & 1) * 2 + ((cx + i) & 1));
                            const size_t o = size_t(ox) * 3 + size_t(b.cfa[q]);
                            sum[o] += g * (float(line[cx + i]) - black[q]) * k[q];
                            weight[o] += g;
                        }
                    }
                }
            }
            for (size_t c = 0; c < 3; c++) {
                float *d = m.rgb[c].row(oy);
                for (int ox = 0; ox < ow; ox++) {
                    // One frame's own colours, guessed the usual way, for where no other frame could help.
                    constexpr float little = 0.06f;
                    const size_t o = size_t(ox) * 3 + c;
                    const float p = scale == 1 ? plain[c].at(ox, oy) : plain[c].bilinear((ox + 0.5f) / scale - 0.5f, ly);
                    d[ox] = (sum[o] + little * p) / (weight[o] + little);
                }
            }
        }
    });
    return m;
}

static float sharpness(const Image &half)
{
    double sum = 0;
    for (int y = half.h / 8; y < half.h * 7 / 8; y += 2) {
        const float *a = half.row(y), *c = half.row(y + 1);
        for (int x = half.w / 8; x < half.w * 7 / 8; x++) sum += (a[x + 1] - a[x]) * (a[x + 1] - a[x]) + (c[x] - a[x]) * (c[x] - a[x]);
    }
    return float(sum);
}

Merged merge(Burst &b, float scale)
{
    constexpr size_t kKept = 16;       // frames whose every sample is used; long exposures have more
    const double light = b.frames[0].exposureUs * b.frames[0].gain;
    for (Frame &f : b.frames) f.scale = float(f.exposureUs * f.gain / light);

    // The sharpest of the first few is the one the others are laid on.
    size_t ref = 0;
    std::vector<std::vector<Image>> early;
    const size_t looked = b.mode == Mode::Photo ? std::min<size_t>(3, b.frames.size()) : 1;
    float best = -1;
    for (size_t i = 0; i < looked; i++) {
        readFrame(b, b.frames[i]);
        early.push_back(pyramid(b, b.frames[i]));
        const float s = std::fabs(b.frames[i].scale - 1) < 0.02f ? sharpness(early.back()[0]) : 0;
        if (s > best * 1.03f) { best = s; ref = i; }
    }
    const std::vector<Image> refPyramid = early[ref];
    const Frame &reference = b.frames[ref];
    const Rgb g = guide(b, reference);

    std::vector<Flow> flows(b.frames.size());
    std::vector<Image> believe(b.frames.size());
    std::vector<Taken> all{ { &reference, nullptr, nullptr } };
    Rgb mean, var, all_mean = g, brightest;
    Image moved;
    if (b.mode == Mode::Trails) brightest = g;
    for (size_t c = 0; c < 3; c++) {
        mean[c] = mean3(g[c]);
        Image sq(g[c].w, g[c].h);
        for (size_t i = 0; i < sq.v.size(); i++) sq.v[i] = g[c].v[i] * g[c].v[i];
        var[c] = mean3(sq);
        for (size_t i = 0; i < sq.v.size(); i++) var[c].v[i] = std::max(var[c].v[i] - mean[c].v[i] * mean[c].v[i], 0.f);
    }
    float count = 1;
    for (size_t i = 0; i < b.frames.size(); i++) {
        if (i == ref) continue;
        Frame &f = b.frames[i];
        if (f.raw.empty()) readFrame(b, f);
        flows[i] = align(refPyramid, i < early.size() ? early[i] : pyramid(b, f));
        if (i < early.size()) early[i].clear();
        if (b.noise.shot <= 0 && b.noise.read <= 0 && std::fabs(f.scale - 1) < 0.02f) b.noise = measureNoise(b, reference, f, flows[i]);
        const Rgb o = guide(b, f);
        const Noise n = b.noise.shot > 0 || b.noise.read > 0 ? b.noise : Noise{ 1e-3f, 1e-5f };
        believe[i] = agreement(mean, var, o, flows[i], n, f.scale);
        if (b.mode != Mode::Photo) {
            // The whole picture moves as one here: water and lights have no place of their own to be followed to.
            std::vector<float> x = flows[i].x.v, y = flows[i].y.v;
            std::nth_element(x.begin(), x.begin() + std::ptrdiff_t(x.size() / 2), x.end()); std::nth_element(y.begin(), y.begin() + std::ptrdiff_t(y.size() / 2), y.end());
            const float fx = x[x.size() / 2] / 2, fy = y[y.size() / 2] / 2;
            count++;
            for (size_t c = 0; c < 3; c++) parallel(o[c].h, [&](int from, int to) {
                for (int yy = from; yy < to; yy++) for (int xx = 0; xx < o[c].w; xx++) {
                    const float v = o[c].bilinear(xx + fx, yy + fy);
                    all_mean[c].at(xx, yy) += v;
                    if (b.mode == Mode::Trails) brightest[c].at(xx, yy) = std::max(brightest[c].at(xx, yy), v);
                }
            });
            if (moved.empty()) moved = Image(o[0].w, o[0].h);
            for (size_t k = 0; k < moved.v.size(); k++) moved.v[k] += 1 - believe[i].v[k];
        }
        if (all.size() < kKept) all.push_back({ &f, &flows[i], &believe[i] });
        else { f.raw = {}; believe[i] = {}; flows[i] = {}; }
    }
    early.clear();
    if (b.noise.shot <= 0 && b.noise.read <= 0) {
        // One frame can't be compared with another. A sensor's noise grows with its gain.
        const float gain = float(reference.gain);
        b.noise = { 1.2e-4f * gain, 1.2e-6f * gain * gain + 1e-6f };
    }

    const Spread s = windows(g, b.noise);
    Merged m = gather(b, all, s, demosaic(b, reference), scale);
    m.noise = b.noise;
    m.reference = int(ref);
    m.frames = Image(g[0].w, g[0].h, 1.f);
    for (size_t i = 1; i < all.size(); i++) for (size_t k = 0; k < m.frames.v.size(); k++) m.frames.v[k] += all[i].believe->v[k] * all[i].f->scale;
    double total = 0;
    for (float v : m.frames.v) total += v;
    m.used = float(total / double(m.frames.v.size()));

    if (b.mode != Mode::Photo && count > 1) {
        for (float &v : moved.v) v = std::clamp((v / (count - 1) - 0.12f) * 1.8f, 0.f, 1.f);
        for (int i = 0; i < 4; i++) moved = mean3(moved);
        for (size_t c = 0; c < 3; c++) {
            for (float &v : all_mean[c].v) v /= count;
            parallel(m.rgb[c].h, [&](int from, int to) {
                for (int y = from; y < to; y++) for (int x = 0; x < m.rgb[c].w; x++) {
                    const float hx = ((x + 0.5f) / scale - 1) / 2, hy = ((y + 0.5f) / scale - 1) / 2;
                    float &v = m.rgb[c].at(x, y);
                    if (b.mode == Mode::Silk) v += moved.bilinear(hx, hy) * (all_mean[c].bilinear(hx, hy) - v);
                    else {
                        const float top = brightest[c].bilinear(hx, hy), usual = all_mean[c].bilinear(hx, hy);
                        const float over = top - usual - 5 * std::sqrt(b.noise.at(usual));
                        if (over > 0) v = std::max(v, usual + over);
                    }
                }
            });
        }
        for (size_t k = 0; k < m.frames.v.size(); k++) m.frames.v[k] = std::max(m.frames.v[k], 1 + moved.v[k] * (count - 1));
    }
    for (Frame &f : b.frames) f.raw = {};
    return m;
}

}
