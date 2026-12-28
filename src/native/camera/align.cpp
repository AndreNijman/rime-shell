// Where each part of a picture went between two frames of a burst.
//
// Square tiles are looked for coarse to fine, as in Hasinoff et al., "Burst
// photography for high dynamic range and low-light imaging on mobile cameras"
// (2016); a few steps of Lucas and Kanade then give parts of a pixel.
#include "photo.h"
#include <limits>

namespace rime {

static Image shrink(const Image &in, int by)
{
    // A soft average before the pixels are dropped, or fine patterns turn into false ones.
    const int w = in.w / by, h = in.h / by;
    const int r = by;                                // a triangle 2*by wide
    std::vector<float> k;
    float sum = 0;
    for (int i = -r; i < r; i++) { const float v = r - std::abs(i + 0.5f); k.push_back(v); sum += v; }
    for (float &v : k) v /= sum;
    Image wide(w, in.h), out(w, h);
    parallel(in.h, [&](int from, int to) {
        for (int y = from; y < to; y++) {
            const float *s = in.row(y); float *d = wide.row(y);
            for (int x = 0; x < w; x++) {
                const int c = x * by + by / 2;
                float v = 0;
                for (int i = -r; i < r; i++) v += k[size_t(i + r)] * s[std::clamp(c + i, 0, in.w - 1)];
                d[x] = v;
            }
        }
    });
    parallel(h, [&](int from, int to) {
        for (int y = from; y < to; y++) {
            const int c = y * by + by / 2;
            float *d = out.row(y);
            for (int i = -r; i < r; i++) {
                const float *s = wide.row(std::clamp(c + i, 0, in.h - 1)), f = k[size_t(i + r)];
                for (int x = 0; x < w; x++) d[x] += f * s[x];
            }
        }
    });
    return out;
}

static constexpr int kDown[] = { 2, 4, 4 };
static constexpr int kTile = 16, kStep = 8;

std::vector<Image> pyramid(const Burst &b, const Frame &f)
{
    Image half(b.width / 2, b.height / 2);
    const float range = 1 / (b.white - (b.black[0] + b.black[1] + b.black[2] + b.black[3]) / 4) / f.scale / 4;
    const float black = b.black[0] + b.black[1] + b.black[2] + b.black[3];
    parallel(half.h, [&](int from, int to) {
        for (int y = from; y < to; y++) {
            const uint16_t *a = f.raw.row(2 * y), *c = f.raw.row(2 * y + 1);
            float *d = half.row(y);
            for (int x = 0; x < half.w; x++) {
                const float v = (float(a[2 * x] + a[2 * x + 1] + c[2 * x] + c[2 * x + 1]) - black) * range;
                d[x] = std::sqrt(std::max(v, 0.f) + 0.002f);
            }
        }
    });
    std::vector<Image> p;
    p.push_back(std::move(half));
    for (int by : kDown) {
        if (p.back().w / by < 2 * kTile || p.back().h / by < 2 * kTile) break;
        p.push_back(shrink(p.back(), by));
    }
    return p;
}

static float difference(const Image &a, int ax, int ay, const Image &b, int bx, int by, bool squares, float enough)
{
    float sum = 0;
    for (int y = 0; y < kTile; y++) {
        const float *p = a.row(ay + y) + ax;
        float line = 0;
        if (bx >= 0 && by + y >= 0 && by + y < b.h && bx + kTile <= b.w) {
            const float *q = b.row(by + y) + bx;
            if (squares) for (int x = 0; x < kTile; x++) line += (p[x] - q[x]) * (p[x] - q[x]);
            else for (int x = 0; x < kTile; x++) line += std::fabs(p[x] - q[x]);
        } else {
            for (int x = 0; x < kTile; x++) { const float d = p[x] - b.clamped(bx + x, by + y); line += squares ? d * d : std::fabs(d); }
        }
        sum += line;
        if (sum >= enough) return sum;
    }
    return sum;
}

Flow align(const std::vector<Image> &ref, const std::vector<Image> &other)
{
    Image fx, fy;
    for (int l = int(ref.size()) - 1; l >= 0; l--) {
        const Image &a = ref[size_t(l)], &b = other[size_t(l)];
        const int gw = std::max(1, (a.w - kTile) / kStep + 1), gh = std::max(1, (a.h - kTile) / kStep + 1);
        const bool top = l == int(ref.size()) - 1;
        const int down = top ? 1 : kDown[l];
        const int reach = top ? 6 : l == 0 ? 2 : 4;
        const bool squares = l > 0;
        Image nx(gw, gh), ny(gw, gh);
        parallel(gh, [&](int from, int to) {
            for (int ty = from; ty < to; ty++) for (int tx = 0; tx < gw; tx++) {
                const int ax = tx * kStep, ay = ty * kStep;
                int sx = 0, sy = 0;
                if (!top) {
                    // The coarser tile's own answer, and its two nearest neighbours', so that an edge between two movements lands on one of them.
                    const float cx = (ax + kTile / 2.f) / down / kStep - 1, cy = (ay + kTile / 2.f) / down / kStep - 1;
                    const int ix = int(std::lround(cx)), iy = int(std::lround(cy));
                    const int ox = cx > ix ? 1 : -1, oy = cy > iy ? 1 : -1;
                    const int from3[3][2] = { { ix, iy }, { ix + ox, iy }, { ix, iy + oy } };
                    float best = std::numeric_limits<float>::max();
                    for (const auto &c : from3) {
                        const int px = int(fx.clamped(c[0], c[1])) * down, py = int(fy.clamped(c[0], c[1])) * down;
                        const float d = difference(a, ax, ay, b, ax + px, ay + py, squares, best);
                        if (d < best) { best = d; sx = px; sy = py; }
                    }
                }
                // Between equals the one that moves least wins: in a clear sky every place looks the same.
                float best = std::numeric_limits<float>::max(); int bx = sx, by = sy;
                for (int dy = -reach; dy <= reach; dy++) for (int dx = -reach; dx <= reach; dx++) {
                    const float away = 1 + 0.01f * std::sqrt(float(dx * dx + dy * dy));
                    const float d = away * difference(a, ax, ay, b, ax + sx + dx, ay + sy + dy, squares, best / away);
                    if (d < best) { best = d; bx = sx + dx; by = sy + dy; }
                }
                nx.at(tx, ty) = float(bx); ny.at(tx, ty) = float(by);
            }
        });
        fx = std::move(nx); fy = std::move(ny);
    }

    // Parts of a pixel.
    const Image &a = ref[0], &b = other[0];
    parallel(fx.h, [&](int from, int to) {
        for (int ty = from; ty < to; ty++) for (int tx = 0; tx < fx.w; tx++) {
            const int ax = tx * kStep, ay = ty * kStep;
            const float ox = fx.at(tx, ty), oy = fy.at(tx, ty);
            float ux = ox, uy = oy, xx = 0, xy = 0, yy = 0;
            float gx[kTile * kTile], gy[kTile * kTile];
            for (int y = 0, i = 0; y < kTile; y++) for (int x = 0; x < kTile; x++, i++) {
                gx[i] = (a.clamped(ax + x + 1, ay + y) - a.clamped(ax + x - 1, ay + y)) / 2;
                gy[i] = (a.clamped(ax + x, ay + y + 1) - a.clamped(ax + x, ay + y - 1)) / 2;
                xx += gx[i] * gx[i]; xy += gx[i] * gy[i]; yy += gy[i] * gy[i];
            }
            // A tile with nothing in it, or an edge in one direction only, has no answer of its own there.
            const float soft = 1e-3f + 0.02f * (xx + yy);
            const float det = (xx + soft) * (yy + soft) - xy * xy;
            for (int n = 0; n < 3; n++) {
                float ex = 0, ey = 0;
                const int bx = int(std::floor(ux)), by = int(std::floor(uy));
                const float px = ux - bx, py = uy - by;
                for (int y = 0, i = 0; y < kTile; y++) for (int x = 0; x < kTile; x++, i++) {
                    const int qx = ax + x + bx, qy = ay + y + by;
                    const float v = (1 - py) * ((1 - px) * b.clamped(qx, qy) + px * b.clamped(qx + 1, qy))
                        + py * ((1 - px) * b.clamped(qx, qy + 1) + px * b.clamped(qx + 1, qy + 1));
                    const float e = a.row(ay + y)[ax + x] - v;
                    ex += e * gx[i]; ey += e * gy[i];
                }
                ux += ((yy + soft) * ex - xy * ey) / det;
                uy += ((xx + soft) * ey - xy * ex) / det;
                if (std::fabs(ux - ox) > 1 || std::fabs(uy - oy) > 1) { ux = ox; uy = oy; break; }
            }
            fx.at(tx, ty) = ux; fy.at(tx, ty) = uy;
        }
    });

    // One tile gone astray among neighbours that agree.
    Flow out;
    out.step = 2 * kStep;
    out.x = Image(fx.w, fx.h); out.y = Image(fx.w, fx.h);
    parallel(fx.h, [&](int from, int to) {
        for (int y = from; y < to; y++) for (int x = 0; x < fx.w; x++) {
            float vx[9], vy[9];
            for (int i = 0; i < 9; i++) { vx[i] = fx.clamped(x + i % 3 - 1, y + i / 3 - 1); vy[i] = fy.clamped(x + i % 3 - 1, y + i / 3 - 1); }
            const float mx = vx[4], my = vy[4];
            std::nth_element(vx, vx + 4, vx + 9); std::nth_element(vy, vy + 4, vy + 9);
            const bool lost = std::hypot(mx - vx[4], my - vy[4]) > 1.5f;
            out.x.at(x, y) = 2 * (lost ? vx[4] : mx);
            out.y.at(x, y) = 2 * (lost ? vy[4] : my);
        }
    });
    return out;
}

}
