#include "control.h"

namespace rime {

static inline float pixel(const uint8_t *line, int x)
{
    const uint8_t *g = line + x / 4 * 5;
    return float(g[x % 4] << 2 | (g[4] >> (x % 4 * 2) & 3));
}

Measured measure(const RawView &v, const Box &focus)
{
    Measured m;
    const float k = 1 / (v.white - v.black);
    int full = 0, seen = 0;
    // Four quads in every cell: seven thousand of a million, which costs next to nothing.
    for (int cy = 0; cy < Measured::kH; cy++) for (int cx = 0; cx < Measured::kW; cx++) {
        std::array<float, 3> sum{};
        for (int i = 0; i < 4; i++) {
            const int x = ((cx * 4 + 1 + i % 2 * 2) * v.width / (Measured::kW * 4)) & ~1, y = ((cy * 4 + 1 + i / 2 * 2) * v.height / (Measured::kH * 4)) & ~1;
            float top = 0;
            for (int p = 0; p < 4; p++) {
                const float raw = pixel(v.data + size_t(y + p / 2) * size_t(v.stride), x + p % 2);
                top = std::max(top, raw);
                sum[size_t(v.cfa[size_t(p)])] += (raw - v.black) * k * (v.cfa[size_t(p)] == 1 ? 0.5f : 1.f);
            }
            full += top >= v.white - 3; seen++;
        }
        m.cells[size_t(cy * Measured::kW + cx)] = { std::max(sum[0] / 4, 0.f), std::max(sum[1] / 4, 0.f), std::max(sum[2] / 4, 0.f) };
    }
    m.full = float(full) / float(seen);

    // Detail: differences between greens two apart, along lines, against the brightness they stand on.
    const int x0 = std::clamp(int(focus.x * float(v.width)), 0, v.width - 64) & ~3, x1 = std::clamp(int((focus.x + focus.w) * float(v.width)), x0 + 32, v.width - 4);
    const int y0 = std::clamp(int(focus.y * float(v.height)), 0, v.height - 64) & ~1, y1 = std::clamp(int((focus.y + focus.h) * float(v.height)), y0 + 32, v.height);
    const int off = v.cfa[0] == 1 ? 0 : 1;
    double square = 0, mean = 0; int n = 0;
    for (int y = y0; y < y1; y += 6) {
        const uint8_t *line = v.data + size_t(y) * size_t(v.stride);
        float before = pixel(line, x0 + off), last = pixel(line, x0 + off + 2);
        for (int x = x0 + 4; x + off < x1; x += 2) {
            const float p = pixel(line, x + off), d = p - before;      // four apart: past the finest noise
            square += double(d) * double(d); mean += p; n++;
            before = last; last = p;
        }
    }
    mean = std::max(mean / n - v.black, 1.0);
    // What noise alone would give is taken off: it grows with the light, and is there however blurred the picture.
    m.detail = float(std::max(square / n - 2 * (0.25 * mean + 3), 0.0) / (mean * mean));

    // Lines of brightness, from one row or column in sixteen.
    for (int i = 0; i < 64; i++) {
        const int cx = (i * v.width / 64) & ~3, cy = (i * v.height / 64) & ~1;
        float c = 0, r = 0;
        for (int j = 0; j < 48; j++) {
            c += float(v.data[size_t((j * v.height / 48) & ~1) * size_t(v.stride) + size_t(cx / 4 * 5)]);
            r += float(v.data[size_t(cy) * size_t(v.stride) + size_t((j * v.width / 48) / 4 * 5)]);
        }
        m.columns[size_t(i)] = c / 48; m.rows[size_t(i)] = r / 48;
    }
    return m;
}

Exposure divide(double light, const Range &r, double mains)
{
    light = std::clamp(light, r.minUs, r.maxUs * r.maxGain);
    // Hands shake, so short times first; a little gain is worth less blur; only then longer ones, and gain for the rest.
    const double easy = std::min(8000.0, r.maxUs), dim = std::min(16000.0, r.maxUs);
    double us;
    if (light <= easy) us = light;
    else if (light <= dim * 3) us = easy + (dim - easy) * (light - easy) / (dim * 3 - easy);
    else if (light <= r.maxUs * 6) us = dim + (r.maxUs - dim) * (light - dim * 3) / std::max(r.maxUs * 6 - dim * 3, 1.0);
    else us = r.maxUs;
    // Under lamps a time that is not a whole number of flickers draws bands.
    if (mains > 0 && us >= mains * 0.8) us = std::max(1.0, std::round(us / mains)) * mains;
    us = std::clamp(us, r.minUs, r.maxUs);
    double gain = std::max(light / us, 1.0);
    if (gain > r.maxGain) { gain = r.maxGain; us = std::min(light / gain, r.maxUs); }
    return { us, gain };
}

double Meter::next(const Measured &m, const Exposure &taken, const std::optional<Box> &spot, float ev)
{
    std::array<float, size_t(Measured::kW) * Measured::kH> y;
    double logs = 0, weight = 0;
    for (int j = 0; j < Measured::kH; j++) for (int i = 0; i < Measured::kW; i++) {
        const auto &c = m.cells[size_t(j * Measured::kW + i)];
        const float v = std::max({ c.r * 1.6f, c.g, c.b * 1.5f });
        y[size_t(j * Measured::kW + i)] = v;
        const float px = (i + 0.5f) / Measured::kW, py = (j + 0.5f) / Measured::kH;
        double w = 1 + 1.5 * std::exp(-double((px - 0.5f) * (px - 0.5f) + (py - 0.5f) * (py - 0.5f)) * 8);
        if (spot) w = px >= spot->x && px <= spot->x + spot->w && py >= spot->y && py <= spot->y + spot->h ? 12 : 0.15;
        logs += w * std::log(double(v) + 2e-3); weight += w;
    }
    const double middle = std::exp(logs / weight);
    std::nth_element(y.begin(), y.begin() + std::ptrdiff_t(y.size() * 985 / 1000), y.end());
    const double top = y[y.size() * 985 / 1000];
    // The middle goes to a fifth of full, but not at the price of the sky: the finish lifts dark parts, and nothing
    // brings back what the sensor could not hold. A finger on the picture knows better.
    double want = 0.19 / middle;
    const double keep = m.full > 0.02 ? 0.7 : 0.88 / std::max(top, 1e-3);
    if (!spot) want = std::max(std::min(want, keep), want / 5);
    want *= std::pow(2.0, double(std::clamp(ev, -4.f, 4.f)) * (spot ? 1.0 : 0.5));
    const double off = std::fabs(std::log2(want));
    steady = off < 0.12 ? steady + 1 : 0;
    // Half the way each frame, less when nearly there; nothing at all once it is right, or the picture would breathe.
    const double go = off < 0.08 ? 0 : off < 0.6 ? 0.25 : 0.5;
    light = taken.light() * std::pow(std::clamp(want, 1 / 12.0, 12.0), go);
    return light;
}

void Whites::setLine(std::vector<Illuminant> l)
{
    line = std::move(l);
    // Middle values of recent phone sensors, for one that has not been measured.
    if (line.size() < 2) line = { { 2600, 1.12f, 3.05f }, { 3200, 1.34f, 2.60f }, { 4000, 1.60f, 2.18f }, { 5000, 1.88f, 1.84f }, { 5600, 2.00f, 1.70f }, { 6500, 2.14f, 1.56f }, { 8000, 2.32f, 1.42f } };
    std::sort(line.begin(), line.end(), [](const Illuminant &a, const Illuminant &b) { return a.kelvin < b.kelvin; });
}

std::array<float, 3> Whites::at(float kelvin) const
{
    if (kelvin <= line.front().kelvin) return { line.front().r, 1, line.front().b };
    for (size_t i = 1; i < line.size(); i++) if (kelvin <= line[i].kelvin) {
        // Along 1/kelvin colour changes evenly.
        const float t = (1 / line[i - 1].kelvin - 1 / kelvin) / (1 / line[i - 1].kelvin - 1 / line[i].kelvin);
        return { line[i - 1].r + t * (line[i].r - line[i - 1].r), 1, line[i - 1].b + t * (line[i].b - line[i - 1].b) };
    }
    return { line.back().r, 1, line.back().b };
}

std::array<float, 3> Whites::next(const Measured &m)
{
    // Every light a room or a sky can have is tried, and the one under which most of the picture would be grey wins.
    // Then the greys themselves say how far off the line this light is.
    float bestScore = -1, bestKelvin = 5000;
    std::array<float, 3> best = at(5000);
    for (int i = 0; i <= 28; i++) {
        const float mired = 1e6f / line.front().kelvin + (1e6f / line.back().kelvin - 1e6f / line.front().kelvin) * float(i) / 28;
        const float kelvin = 1e6f / mired;
        const auto g = at(kelvin);
        float score = 0;
        for (const auto &c : m.cells) {
            if (c.g < 0.008f || std::max({ c.r, c.g, c.b }) > 0.92f) continue;
            const float a = std::log(std::max(c.r, 1e-4f) * g[0] / c.g), b = std::log(std::max(c.b, 1e-4f) * g[2] / c.g);
            score += std::exp(-(a * a + b * b) / 0.012f) * (0.3f + std::min(c.g, 0.5f));
        }
        // Daylight is the likelier when there is little to go by.
        score = (score + 1.5f) * std::exp(-std::pow((mired - 200) / 260, 2.f));
        if (score > bestScore) { bestScore = score; best = g; bestKelvin = kelvin; }
    }
    float a = 0, b = 0, w = 6;
    for (const auto &c : m.cells) {
        if (c.g < 0.008f || std::max({ c.r, c.g, c.b }) > 0.92f) continue;
        const float x = std::log(std::max(c.r, 1e-4f) * best[0] / c.g), y = std::log(std::max(c.b, 1e-4f) * best[2] / c.g), k = std::exp(-(x * x + y * y) / 0.012f);
        a += k * x; b += k * y; w += k;
    }
    best[0] *= std::exp(-0.7f * std::clamp(a / w, -0.12f, 0.12f)); best[2] *= std::exp(-0.7f * std::clamp(b / w, -0.12f, 0.12f));
    // Slowly: colours that jump are worse than colours that are a little wrong.
    const float go = started ? 0.06f : 1;
    started = true;
    for (size_t i = 0; i < 3; i++) gains[i] += go * (best[i] - gains[i]);
    now += go * (bestKelvin - now);
    return gains;
}

void Focus::search()
{
    // The lens stands somewhere already, usually near enough: a full look is for the first time and for when that fails.
    state = State::Coarse; good = false; tried.clear(); best = 0;
    step = (high - low) / 12;
    start = low; place = low; bestPlace = low; wait = 3;
}

void Focus::settle()
{
    // The top of a parabola through the best place and its two neighbours.
    std::sort(tried.begin(), tried.end());
    size_t b = 0;
    float low1 = 1e30f;
    for (size_t i = 0; i < tried.size(); i++) { if (tried[i].second > tried[b].second) b = i; low1 = std::min(low1, tried[i].second); }
    double at = tried[b].first;
    if (b > 0 && b + 1 < tried.size()) {
        const double x0 = tried[b - 1].first, x1 = tried[b].first, x2 = tried[b + 1].first, y0 = tried[b - 1].second, y1 = tried[b].second, y2 = tried[b + 1].second;
        const double p = (x1 - x0) * (y1 - y2), q = (x1 - x2) * (y1 - y0);
        if (std::fabs(p - q) > 1e-12) at = std::clamp(x1 - 0.5 * ((x1 - x0) * p - (x1 - x2) * q) / (p - q), x0, x2);
    }
    place = std::clamp(int(std::lround(at)), low, high);
    good = tried[b].second > 1.25f * low1 && tried[b].second > 1e-4f;
    state = State::Idle; sharp = 0; calm = 0; changed = 0; wait = 3;
}

int Focus::next(float detail)
{
    if (state == State::Held) return place;
    if (first) { first = false; search(); return place; }
    if (wait > 0) { wait--; return place; }
    switch (state) {
    case State::Coarse:
        tried.push_back({ place, detail });
        if (detail > best) { best = detail; bestPlace = place; }
        // Well past the top: no need to go on to the end.
        if (place + step > high || (tried.size() > 4 && best > 1e-3f && detail < 0.3f * best && place - bestPlace >= 2 * step)) {
            const int near = std::max(bestPlace - step, low), far = std::min(bestPlace + step, high);
            state = State::Fine; tried.clear(); best = 0;
            step = std::max((far - near) / 7, 1); start = far; place = near; wait = 3;
        } else { place += step; wait = 2; }
        break;
    case State::Fine:
        tried.push_back({ place, detail });
        if (place + step > start) settle();
        else { place += step; wait = 2; }
        break;
    case State::Idle: {
        // The scene, and not a passing hand, has to change before the lens moves again.
        if (calm < 8) { sharp += (detail - sharp) / float(++calm); break; }
        const bool other = detail < 0.55f * sharp || detail > 2.2f * sharp + 1e-3f;
        changed = other ? changed + 1 : 0;
        if (changed > 12) search();
        else if (!other) sharp += 0.02f * (detail - sharp);
        break;
    }
    case State::Held: break;
    }
    return place;
}

static float slip(const std::array<float, 64> &a, const std::array<float, 64> &b)
{
    // Changes along the line, not brightness: exposure may have moved too.
    const auto cost = [&](int s) {
        float sum = 0; int n = 0;
        for (int i = 1; i < 63; i++) {
            if (i + s < 1 || i + s > 62) continue;
            const float d = (a[size_t(i + 1)] - a[size_t(i - 1)]) - (b[size_t(i + s + 1)] - b[size_t(i + s - 1)]);
            sum += d * d; n++;
        }
        return sum / float(n);
    };
    int best = 0; float least = cost(0) * 0.98f;
    for (int s = -8; s <= 8; s++) { const float c = cost(s); if (c < least) { least = c; best = s; } }
    if (std::abs(best) == 8) return 0;
    const float l = cost(best - 1), m = cost(best), r = cost(best + 1), bend = l - 2 * m + r;
    return (float(best) + (bend > 1e-6f ? std::clamp(0.5f * (l - r) / bend, -0.5f, 0.5f) : 0)) / 64;
}

Steady::Shift Steady::next(const Measured &m, float room)
{
    if (have) { px += slip(c, m.columns); py += slip(r, m.rows); }
    c = m.columns; r = m.rows; have = true;
    // The path of a calm hand: slow to follow, and never further behind than there is picture to spare.
    sx += 0.08f * (px - sx); sy += 0.08f * (py - sy);
    sx = std::clamp(sx, px - room, px + room); sy = std::clamp(sy, py - room, py + room);
    return { px - sx, py - sy };
}

}
