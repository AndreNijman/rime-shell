// From merged light to a picture: the lens's dark corners, colour, noise, local
// brightness, sharpness, and the look.
#include "photo.h"
#include <mutex>

namespace rime {

Tone autoTone(const std::array<uint32_t, 256> &histogram, float ev)
{
    double total = 0, logs = 0, body = 0;
    for (size_t i = 0; i < 256; i++) total += histogram[i];
    if (total < 1) return {};
    const auto light = [](size_t i) { const double s = (double(i) + 0.5) / 255; return s * s; };
    const auto share = [&](double p) {
        double seen = 0;
        for (size_t i = 0; i < 256; i++) { seen += histogram[i]; if (seen >= p * total) return light(i); }
        return 1.0;
    };
    // The middle of the picture, without its darkest and brightest parts: neither a lamp nor a black coat decides.
    const double lo = share(0.02), hi = share(0.95), top = share(0.995);
    for (size_t i = 0; i < 256; i++) {
        const double v = light(i);
        if (v < lo * 0.99 || v > hi * 1.01) continue;
        logs += histogram[i] * std::log(v + 1e-4); body += histogram[i];
    }
    const double middle = body > 0 ? std::exp(logs / body) : 0.18;
    // A night stays darker than a day: a dim scene is lifted part of the way only.
    const double wanted = 0.19 * std::pow(std::clamp(middle / 0.02, 0.5, 1.0), 0.25);
    double all = std::clamp(wanted / middle, 1.0, 14.0);
    // The bright parts keep their own exposure as long as they can.
    double gain = std::min(all, std::clamp(0.95 / top, 1.0, 14.0));
    gain = std::max(gain, all / 6);
    Tone t;
    t.gain = float(gain * std::pow(2.0, double(ev)));
    t.lift = float(all / gain);
    t.black = float(std::clamp(0.75 * double(encode(float(share(0.004) * all))), 0.0, 0.09));
    return t;
}

static void eachRow(int h, const std::function<void(int)> &row) { parallel(h, [&](int from, int to) { for (int y = from; y < to; y++) row(y); }); }

// to += much * from, for whole pictures.
static void add(Image &to, const Image &from, float much = 1)
{
    eachRow(to.h, [&](int y) { const float *s = from.row(y); float *d = to.row(y); for (int x = 0; x < to.w; x++) d[x] += much * s[x]; });
}

static Image halved(const Image &in)
{
    static constexpr float k[5] = { 1 / 16.f, 4 / 16.f, 6 / 16.f, 4 / 16.f, 1 / 16.f };
    const int w = (in.w + 1) / 2, h = (in.h + 1) / 2;
    Image a(w, in.h), out(w, h);
    eachRow(in.h, [&](int y) {
        const float *s = in.row(y); float *d = a.row(y);
        for (int x = 0; x < w; x++) {
            const int c = 2 * x;
            if (c >= 2 && c + 2 < in.w) d[x] = k[0] * (s[c - 2] + s[c + 2]) + k[1] * (s[c - 1] + s[c + 1]) + k[2] * s[c];
            else { float v = 0; for (int i = -2; i <= 2; i++) v += k[i + 2] * s[std::clamp(c + i, 0, in.w - 1)]; d[x] = v; }
        }
    });
    eachRow(h, [&](int y) {
        const float *r[5]; for (int i = -2; i <= 2; i++) r[i + 2] = a.row(std::clamp(2 * y + i, 0, in.h - 1));
        float *d = out.row(y);
        for (int x = 0; x < w; x++) d[x] = k[0] * (r[0][x] + r[4][x]) + k[1] * (r[1][x] + r[3][x]) + k[2] * r[2][x];
    });
    return out;
}

static Image doubled(const Image &in, int w, int h)
{
    Image out(w, h);
    eachRow(h, [&](int y) {
        const int c = y / 2;
        const float *p = in.row(std::max(c - 1, 0)), *q = in.row(c), *r = in.row(std::min(c + 1, in.h - 1));
        thread_local std::vector<float> line; line.resize(size_t(in.w));
        if (y % 2) for (int x = 0; x < in.w; x++) line[size_t(x)] = (q[x] + r[x]) / 2;
        else for (int x = 0; x < in.w; x++) line[size_t(x)] = (p[x] + 6 * q[x] + r[x]) / 8;
        float *d = out.row(y);
        for (int x = 0; x < w; x++) {
            const int i = x / 2, l = std::max(i - 1, 0), n = std::min(i + 1, in.w - 1);
            d[x] = x % 2 ? (line[size_t(i)] + line[size_t(n)]) / 2 : (line[size_t(l)] + 6 * line[size_t(i)] + line[size_t(n)]) / 8;
        }
    });
    return out;
}

static float smooth(float a, float b, float v) { const float t = std::clamp((v - a) / (b - a), 0.f, 1.f); return t * t * (3 - 2 * t); }

// Brightness that keeps bright and dark parts both readable: the picture as it would look at several exposures, and of
// each the parts that came out well (Mertens et al., "Exposure fusion", 2007). Returns encoded brightness.
static Image fuse(const Image &light, const Tone &t)
{
    const int shots = t.lift > 1.08f ? (t.lift > 2.5f ? 3 : 2) : 1;
    std::vector<Image> parts, weights;
    for (int i = 0; i < shots; i++) {
        const float g = shots == 1 ? t.gain : t.gain * std::pow(t.lift, float(i) / float(shots - 1));
        Image p(light.w, light.h), k(light.w, light.h);
        eachRow(light.h, [&](int y) {
            const float *s = light.row(y); float *d = p.row(y), *q = k.row(y);
            for (int x = 0; x < light.w; x++) {
                d[x] = encode(shoulder(s[x] * g));
                const float off = (d[x] - 0.52f) / 0.23f;
                q[x] = std::exp(-0.5f * off * off) + 1e-4f;
            }
        });
        parts.push_back(std::move(p)); weights.push_back(std::move(k));
    }
    if (shots == 1) return std::move(parts[0]);
    eachRow(light.h, [&](int y) {
        for (int x = 0; x < light.w; x++) {
            float sum = 0;
            for (auto &k : weights) sum += k.at(x, y);
            for (auto &k : weights) k.at(x, y) /= sum;
        }
    });
    int levels = 1;
    for (int s = std::min(light.w, light.h); s > 24; s /= 2) levels++;
    std::vector<Image> out(static_cast<size_t>(levels));
    for (int i = 0; i < shots; i++) {
        Image p = std::move(parts[size_t(i)]), k = std::move(weights[size_t(i)]);
        for (int l = 0; l < levels; l++) {
            Image &o = out[size_t(l)];
            if (o.empty()) o = Image(p.w, p.h);
            Image p2, up, k2;
            const bool last = l == levels - 1;
            if (!last) { p2 = halved(p); up = doubled(p2, p.w, p.h); k2 = halved(k); }
            eachRow(o.h, [&](int y) {
                float *d = o.row(y); const float *g = k.row(y), *s = p.row(y), *u = last ? nullptr : up.row(y);
                for (int x = 0; x < o.w; x++) d[x] += g[x] * (u ? s[x] - u[x] : s[x]);
            });
            p = std::move(p2); k = std::move(k2);
        }
    }
    for (int l = levels - 2; l >= 0; l--) {
        const Image up = doubled(out[size_t(l + 1)], out[size_t(l)].w, out[size_t(l)].h);
        add(out[size_t(l)], up);
        out[size_t(l + 1)] = {};
    }
    return std::move(out[0]);
}

// Noise, taken out coarse and fine. Colour noise is what looks worst and is missed least, so it goes further.
// `y` is brightness and `cb`, `cr` colour differences, all square roots of light; `sigma` the noise in y.
static void quiet(Image &y, Image &cb, Image &cr, const Image &sigma, float colour)
{
    const int w = y.w, h = y.h;
    // Colour, at half and quarter size, following edges in brightness.
    const auto smoothColour = [&](Image &c, const Image &yy, const Image &sg, int step, float much) {
        Image out(c.w, c.h);
        eachRow(c.h, [&](int py) {
            for (int px = 0; px < c.w; px++) {
                const float s = sg.at(px, py) * much * colour + 1e-5f, y0 = yy.at(px, py), c0 = c.at(px, py);
                float sum = 0, all = 0;
                for (int j = -2; j <= 2; j++) for (int i = -2; i <= 2; i++) {
                    const float dy = (yy.clamped(px + i * step, py + j * step) - y0) / s, v = c.clamped(px + i * step, py + j * step), dc = (v - c0) / (s * 1.6f);
                    const float k = 1 / (1 + dy * dy * 0.35f + dc * dc * 0.07f) / float(1 + std::abs(i) + std::abs(j));
                    sum += k * k * v; all += k * k;
                }
                out.at(px, py) = sum / all;
            }
        });
        c = std::move(out);
    };
    const Image y2 = halved(y), s2 = halved(sigma), y4 = halved(y2), s4 = halved(s2);
    for (Image *c : { &cb, &cr }) {
        Image c2 = halved(*c);
        const Image c2was = c2;
        Image c4 = halved(c2);
        const Image c4was = c4;
        smoothColour(c4, y4, s4, 1, 1.6f);
        smoothColour(c4, y4, s4, 2, 1.2f);
        Image d4 = c4; add(d4, c4was, -1);
        const Image u4 = doubled(d4, c2.w, c2.h);
        add(c2, u4);
        smoothColour(c2, y2, s2, 1, 1.8f);
        Image d2 = c2; add(d2, c2was, -1);
        const Image u2 = doubled(d2, w, h);
        add(*c, u2);
        // The finest colour is mostly noise: what is left of it is drawn towards its surroundings.
        smoothColour(*c, y, sigma, 1, 2.2f);
    }
    // Brightness: three sizes of detail, each keeping what stands out of its noise.
    static constexpr float share[3] = { 0.72f, 0.32f, 0.16f };      // of white noise, in each size
    static constexpr float force[3] = { 1.05f, 0.9f, 0.7f };
    Image rest = std::move(y), sum(w, h);
    for (int l = 0; l < 3; l++) {
        const int step = 1 << l;
        Image a(w, h), soft(w, h);
        eachRow(h, [&](int py) {
            const float *s = rest.row(py); float *d = a.row(py);
            for (int x = 0; x < w; x++) {
                const auto at = [&](int i) { return s[i < 0 ? -i : i >= w ? 2 * w - 2 - i : i]; };
                d[x] = 0.375f * s[x] + 0.25f * (at(x - step) + at(x + step)) + 0.0625f * (at(x - 2 * step) + at(x + 2 * step));
            }
        });
        eachRow(h, [&](int py) {
            const auto line = [&](int i) { return a.row(i < 0 ? -i : i >= h ? 2 * h - 2 - i : i); };
            const float *p = line(py - 2 * step), *q = line(py - step), *r = line(py), *s = line(py + step), *t = line(py + 2 * step);
            float *d = soft.row(py);
            for (int x = 0; x < w; x++) d[x] = 0.375f * r[x] + 0.25f * (q[x] + s[x]) + 0.0625f * (p[x] + t[x]);
        });
        eachRow(h, [&](int py) {
            const float *r = rest.row(py), *s = soft.row(py), *g = sigma.row(py); float *o = sum.row(py);
            for (int x = 0; x < w; x++) {
                const float d = r[x] - s[x], n = g[x] * share[l] * force[l];
                o[x] += d * (d * d / (d * d + 2.2f * n * n));      // less of it the closer to noise; never all, or skin turns to wax
            }
        });
        rest = std::move(soft);
    }
    add(sum, rest);
    y = std::move(sum);
}

static float chance(uint32_t x, uint32_t y, uint32_t s)
{
    uint32_t h = x * 374761393u + y * 668265263u + s * 2246822519u;
    h = (h ^ (h >> 13)) * 1274126177u;
    return float((h ^ (h >> 16)) & 0xffffff) / float(0x1000000);
}

Finished finish(const Burst &b, Merged &m, const Look &look, bool deep, bool hdr)
{
    const int w = m.rgb[0].w, h = m.rgb[0].h;
    const float scale = float(w) / float(b.width);

    // White balance, the lens's shading, highlights and colour.
    const auto shade = [&](size_t c, float x, float y) {
        const Shading &s = b.shading;
        const float fx = std::clamp(x * float(s.w - 1), 0.f, float(s.w - 1)), fy = std::clamp(y * float(s.h - 1), 0.f, float(s.h - 1));
        const int x0 = std::min(int(fx), s.w - 2), y0 = std::min(int(fy), s.h - 2);
        const auto g = [&](int i, int j) { const size_t o = size_t(j * s.w + i) * 4; return c == 0 ? s.gains[o] : c == 2 ? s.gains[o + 3] : (s.gains[o + 1] + s.gains[o + 2]) / 2; };
        const float tx = fx - x0, ty = fy - y0;
        return (1 - ty) * ((1 - tx) * g(x0, y0) + tx * g(x0 + 1, y0)) + ty * ((1 - tx) * g(x0, y0 + 1) + tx * g(x0 + 1, y0 + 1));
    };
    std::array<uint32_t, 256> histogram{};
    std::mutex lock;
    Image sigma(w, h);
    // The gathering has averaged neighbours too: one sample's noise is less than one frame's by about this much.
    const float gathered = 0.42f;
    parallel(h, [&](int from, int to) {
        std::array<uint32_t, 256> mine{};
        for (int y = from; y < to; y++) {
            float *r = m.rgb[0].row(y), *g = m.rgb[1].row(y), *bl = m.rgb[2].row(y), *sg = sigma.row(y);
            std::array<float, 3> gain{ 1, 1, 1 };
            for (int x = 0; x < w; x++) {
                if (!b.shading.gains.empty() && x % 8 == 0) for (size_t c = 0; c < 3; c++) gain[c] = shade(c, (x + 4.f) / w, (y + 0.5f) / h);
                std::array<float, 3> v{ r[x], g[x], bl[x] };
                const float full = std::max({ v[0], v[1], v[2] });
                float low = 1e9f, var = 0;
                for (size_t c = 0; c < 3; c++) {
                    const float k = b.wb[c] * gain[c];
                    var += b.noise.at(v[c]) * k * k * (c == 1 ? 0.35f : 0.12f);
                    v[c] = std::max(v[c], 0.f) * k; low = std::min(low, k);
                }
                // Where the sensor is full its colour is not known: it goes to white and not to pink.
                const float blind = smooth(0.86f, 0.985f, full);
                if (blind > 0) {
                    const float top = std::max({ v[0], v[1], v[2] });
                    for (float &c : v) c += blind * (std::max(top * 0.96f, low) - c);
                }
                std::array<float, 3> o;
                for (size_t c = 0; c < 3; c++) o[c] = b.ccm[c * 3] * v[0] + b.ccm[c * 3 + 1] * v[1] + b.ccm[c * 3 + 2] * v[2];
                const float lum = std::max(0.2126f * o[0] + 0.7152f * o[1] + 0.0722f * o[2], 1e-6f);
                // Colours a screen can't show keep their brightness and give up some strength.
                const float least = std::min({ o[0], o[1], o[2] });
                if (least < 0) { const float k = lum / (lum - least); for (float &c : o) c = lum + (c - lum) * k; }
                r[x] = o[0]; g[x] = o[1]; bl[x] = o[2];
                const float used = m.frames.bilinear((x + 0.5f) / scale / 2 - 0.5f, (y + 0.5f) / scale / 2 - 0.5f);
                sg[x] = std::sqrt(var / std::max(used, 1.f)) * gathered / (2 * std::sqrt(lum + 1e-4f));
                if ((x & 3) == 0 && (y & 3) == 0) mine[size_t(std::clamp(int(std::sqrt(std::max({ o[0], o[1], o[2], 0.f }) * 0.6f + lum * 0.4f) * 255), 0, 255))]++;
            }
        }
        const std::lock_guard held(lock);
        for (size_t i = 0; i < 256; i++) histogram[i] += mine[i];
    });
    const Tone tone = autoTone(histogram, b.ev);

    // Square roots of light from here: noise is even in them.
    Image &R = m.rgb[0], &G = m.rgb[1], &B = m.rgb[2];
    Image y(w, h);
    eachRow(h, [&](int py) {
        float *r = R.row(py), *g = G.row(py), *bl = B.row(py), *l = y.row(py);
        for (int x = 0; x < w; x++) {
            const float sr = std::sqrt(std::max(r[x], 0.f)), s = std::sqrt(std::max(g[x], 0.f)), sb = std::sqrt(std::max(bl[x], 0.f));
            l[x] = 0.25f * sr + 0.62f * s + 0.13f * sb;
            r[x] = sr - l[x]; bl[x] = sb - l[x];
        }
    });
    // Red and blue were made brighter for the white balance, and their noise with them.
    quiet(y, B, R, sigma, 1.8f * std::sqrt((b.wb[0] * b.wb[0] + b.wb[2] * b.wb[2]) / 2));

    // Light again, for the tone.
    Image light(w, h);
    eachRow(h, [&](int py) {
        float *r = R.row(py), *g = G.row(py), *bl = B.row(py), *l = y.row(py), *t = light.row(py);
        for (int x = 0; x < w; x++) {
            const float sr = std::max(l[x] + r[x], 0.f), sb = std::max(l[x] + bl[x], 0.f), sg = std::max((l[x] - 0.25f * sr - 0.13f * sb) / 0.62f, 0.f);
            r[x] = sr * sr; g[x] = sg * sg; bl[x] = sb * sb;
            t[x] = 0.2126f * r[x] + 0.7152f * g[x] + 0.0722f * bl[x];
        }
    });
    y = {};
    Image bright = fuse(light, tone);

    // Sharpness, on brightness alone: what the lens and the gathering softened, and not the noise.
    {
        Image near(w, h), far(w, h);
        const int r1 = scale > 1.4f ? 2 : 1;
        const auto blur = [&](const Image &in, Image &out, int step) {
            Image a(w, h);
            eachRow(h, [&](int py) { const float *s = in.row(py); float *d = a.row(py); for (int x = 0; x < w; x++) d[x] = 0.5f * s[x] + 0.25f * (s[std::max(x - step, 0)] + s[std::min(x + step, w - 1)]); });
            eachRow(h, [&](int py) { const float *p = a.row(std::max(py - step, 0)), *q = a.row(py), *s = a.row(std::min(py + step, h - 1)); float *d = out.row(py); for (int x = 0; x < w; x++) d[x] = 0.5f * q[x] + 0.25f * (p[x] + s[x]); });
        };
        blur(bright, near, r1); blur(near, far, r1 * 2);
        eachRow(h, [&](int py) {
            float *v = bright.row(py); const float *n = near.row(py), *f = far.row(py), *s = sigma.row(py), *t = light.row(py);
            for (int x = 0; x < w; x++) {
                const float push = std::sqrt(std::max(decode(std::clamp(v[x], 0.f, 1.f)) / std::max(t[x], 1e-5f), 1.f));
                const float noise = s[x] * push * 0.6f + 0.0015f;
                const auto keep = [&](float d, float a) { const float e = a * d * (d * d / (d * d + 5 * noise * noise)); return std::clamp(e, -0.055f, 0.055f); };
                v[x] += keep(v[x] - n[x], 0.85f) + keep(n[x] - f[x], 0.45f);
            }
        });
    }

    // Light that bleeds in film, red first.
    Image glow;
    if (look.halation > 0 && b.strength > 0) {
        Image g(w, h);
        eachRow(h, [&](int py) { const float *v = bright.row(py); float *d = g.row(py); for (int x = 0; x < w; x++) d[x] = smooth(0.82f, 1.f, v[x]); });
        const int levels = std::clamp(int(std::log2(float(std::max(w, h)) / 500)) + 1, 1, 6);
        std::vector<std::pair<int, int>> sizes;
        for (int l = 0; l < levels; l++) { sizes.push_back({ g.w, g.h }); g = halved(g); }
        g = halved(g); g = doubled(g, (sizes.back().first + 1) / 2, (sizes.back().second + 1) / 2);
        while (!sizes.empty()) { g = doubled(g, sizes.back().first, sizes.back().second); sizes.pop_back(); }
        glow = std::move(g);
    }

    // What is kept, upright.
    const int cx = std::clamp(int(std::lround(b.crop[0] * w)), 0, w - 16), cy = std::clamp(int(std::lround(b.crop[1] * h)), 0, h - 16);
    const int cw = std::clamp(int(std::lround(b.crop[2] * w)), 16, w - cx) & ~1, ch = std::clamp(int(std::lround(b.crop[3] * h)), 16, h - cy) & ~1;
    const bool lying = b.rotate == 90 || b.rotate == 270;
    Finished out;
    out.tone = tone;
    out.picture.w = lying ? ch : cw; out.picture.h = lying ? cw : ch;
    out.picture.rgb.resize(size_t(out.picture.w) * size_t(out.picture.h) * 3);
    if (deep) out.deep.resize(out.picture.rgb.size());
    // What the picture had to press into white, in stops, by quarters of a picture.
    std::vector<std::atomic<uint32_t>> spare;
    if (hdr) { out.hw = (out.picture.w + 3) / 4; out.hh = (out.picture.h + 3) / 4; spare = std::vector<std::atomic<uint32_t>>(size_t(out.hw) * size_t(out.hh)); }
    // Grain has a size on the picture, not on the pixels.
    const float grainSize = std::max(1.f, float(std::max(cw, ch)) / 3400);
    eachRow(ch, [&](int py) {
        for (int px = 0; px < cw; px++) {
            const int x = px + cx, yy = py + cy;
            const float e = std::clamp((bright.at(x, yy) - tone.black) / (1 - tone.black), 0.f, 1.2f), t = std::max(light.at(x, yy), 1e-6f);
            const float k = decode(e) / t;
            std::array<float, 3> c{ R.at(x, yy) * k, G.at(x, yy) * k, B.at(x, yy) * k };
            // The brightest colours lose strength on their way to white.
            const float hi = std::max({ c[0], c[1], c[2] }), l = decode(e);
            if (hi > 0.8f) { const float s = std::max((shoulder((hi - 0.8f) / 0.8f * 0.6f + 0.6f) - 0.6f) / 0.4f * 0.2f + 0.8f, 0.8f); const float f = hi > l + 1e-4f ? std::clamp((s - l) / (hi - l), 0.f, 1.f) : 1.f; for (float &v : c) v = l + (v - l) * f; }
            for (float &v : c) v = contrast(std::clamp(encode(std::max(v, 0.f)), 0.f, 1.f));
            const float y1 = 0.2126f * c[0] + 0.7152f * c[1] + 0.0722f * c[2];
            for (float &v : c) v = std::clamp(y1 + kVivid * (v - y1), 0.f, 1.f);
            const std::array<float, 3> plain = c;
            if (look.cube.n) {
                if (!glow.empty()) { const float g = glow.at(x, yy) * look.halation; const float add[3] = { 0.30f, 0.10f, 0.03f }; for (size_t i = 0; i < 3; i++) c[i] = 1 - (1 - c[i]) * (1 - add[i] * g); }
                look.cube.apply(c[0], c[1], c[2]);
                if (look.grain > 0) {
                    // Three octaves between the grain's own corners; most in the middle tones, as film has it.
                    const float gx = px / grainSize, gy = py / grainSize;
                    const auto value = [&](float fx, float fy, uint32_t s) {
                        const uint32_t ix = uint32_t(fx), iy = uint32_t(fy); const float tx = fx - ix, ty = fy - iy;
                        return (1 - ty) * ((1 - tx) * chance(ix, iy, s) + tx * chance(ix + 1, iy, s)) + ty * ((1 - tx) * chance(ix, iy + 1, s) + tx * chance(ix + 1, iy + 1, s)) - 0.5f;
                    };
                    const float n = value(gx, gy, 1) + 0.8f * value(gx / 2.1f, gy / 2.1f, 2) + 0.4f * value(gx / 4.3f, gy / 4.3f, 3);
                    const float much = look.grain * 0.13f * (0.25f + 3 * y1 * (1 - y1));
                    for (float &v : c) v += n * much;
                }
                for (size_t i = 0; i < 3; i++) c[i] = plain[i] + b.strength * (c[i] - plain[i]);
            }
            int ox = px, oy = py;
            switch (b.rotate) {
            case 90: ox = ch - 1 - py; oy = px; break;
            case 180: ox = cw - 1 - px; oy = ch - 1 - py; break;
            case 270: ox = py; oy = cw - 1 - px; break;
            default: break;
            }
            if (b.mirror) ox = out.picture.w - 1 - ox;
            if (hdr) {
                const float real = light.at(x, yy) * tone.gain, stops = real > 0.6f ? std::clamp(std::log2(real / shoulder(real)), 0.f, 2.3f) : 0;
                spare[size_t(oy / 4) * size_t(out.hw) + size_t(ox / 4)].fetch_add(uint32_t(stops * 4096), std::memory_order_relaxed);
            }
            if (deep) for (size_t i = 0; i < 3; i++) out.deep[(size_t(oy) * size_t(out.picture.w) + size_t(ox)) * 3 + i] = uint16_t(std::lround(std::clamp(c[i], 0.f, 1.f) * 65535));
            uint8_t *d = &out.picture.rgb[(size_t(oy) * size_t(out.picture.w) + size_t(ox)) * 3];
            // Half a step of noise hides the steps in a clear sky.
            const float dither = chance(uint32_t(ox), uint32_t(oy), 7) - 0.5f;
            for (size_t i = 0; i < 3; i++) d[i] = uint8_t(std::clamp(int(std::lround(std::clamp(c[i], 0.f, 1.f) * 255 + dither)), 0, 255));
        }
    });
    if (hdr) {
        const auto part = [&](size_t i) {
            const int x = int(i % size_t(out.hw)), yy = int(i / size_t(out.hw));
            return float(spare[i].load()) / 4096 / float(std::max(1, std::min(4, out.picture.w - x * 4) * std::min(4, out.picture.h - yy * 4)));
        };
        for (size_t i = 0; i < spare.size(); i++) out.most = std::max(out.most, part(i));
        // Less than this nobody sees.
        if (out.most < 0.2f) { out.most = 0; out.hw = out.hh = 0; }
        else { out.brighter.resize(spare.size()); for (size_t i = 0; i < spare.size(); i++) out.brighter[i] = uint8_t(std::lround(part(i) / out.most * 255)); }
    }
    return out;
}

Picture shrink(const Picture &p, int side)
{
    const int most = std::max(p.w, p.h);
    if (most <= side) return p;
    Picture o; o.w = std::max(1, int(int64_t(p.w) * side / most)); o.h = std::max(1, int(int64_t(p.h) * side / most));
    o.rgb.resize(size_t(o.w) * size_t(o.h) * 3);
    parallel(o.h, [&](int from, int to) {
        for (int y = from; y < to; y++) {
            const int y0 = int(int64_t(y) * p.h / o.h), y1 = std::max(y0 + 1, int(int64_t(y + 1) * p.h / o.h));
            for (int x = 0; x < o.w; x++) {
                const int x0 = int(int64_t(x) * p.w / o.w), x1 = std::max(x0 + 1, int(int64_t(x + 1) * p.w / o.w));
                uint32_t sum[3] = { 0, 0, 0 };
                for (int sy = y0; sy < y1; sy++) for (int sx = x0; sx < x1; sx++) for (size_t c = 0; c < 3; c++) sum[c] += p.rgb[(size_t(sy) * size_t(p.w) + size_t(sx)) * 3 + c];
                const uint32_t n = uint32_t((x1 - x0) * (y1 - y0));
                for (size_t c = 0; c < 3; c++) o.rgb[(size_t(y) * size_t(o.w) + size_t(x)) * 3 + c] = uint8_t((sum[c] + n / 2) / n);
            }
        }
    });
    return o;
}

}
