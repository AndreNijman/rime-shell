#include "control.h"
#include "source.h"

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

    // Lines of brightness: greens, from every place along a side and 128 across it. Four at each, for the noise of a dark
    // picture must not look like a hand that moves.
    constexpr int kAcross = 128;
    const int green = v.cfa[0] == 1 ? 0 : 1;
    const auto greens = [&](const uint8_t *line, int x) {
        const uint8_t *here = line + x / 4 * 5, *under = here + v.stride;
        return float(here[green] + here[green + 2] + under[1 - green] + under[3 - green]);
    };
    for (int j = 0; j < kAcross; j++) {
        const uint8_t *line = v.data + size_t((j * v.height / kAcross) & ~1) * size_t(v.stride);
        for (int i = 0; i < Measured::kLine; i++) m.columns[size_t(i)] += greens(line, i * v.width / Measured::kLine);
    }
    for (int i = 0; i < Measured::kLine; i++) {
        const uint8_t *line = v.data + size_t((i * v.height / Measured::kLine) & ~1) * size_t(v.stride);
        for (int j = 0; j < kAcross; j++) m.rows[size_t(i)] += greens(line, j * v.width / kAcross);
    }
    return m;
}

Exposure divide(double light, const Range &r, double mains)
{
    // Some sensors can't go down to a gain of one: all in units of the least they have.
    const double least = std::max(r.minGain, 1e-3), most = r.maxGain / least;
    light = std::clamp(light / least, r.minUs, r.maxUs * most);
    // Hands shake, so short times first; a little gain is worth less blur; only then longer ones, and gain for the rest.
    const double easy = std::min(8000.0, r.maxUs), dim = std::min(16000.0, r.maxUs);
    double us;
    if (light <= easy) us = light;
    else if (light <= dim * 3) us = easy + (dim - easy) * (light - easy) / (dim * 3 - easy);
    else if (light <= r.maxUs * 6) us = dim + (r.maxUs - dim) * (light - dim * 3) / std::max(r.maxUs * 6 - dim * 3, 1.0);
    else us = r.maxUs;
    // Under lamps a time that is not a whole number of flickers draws bands.
    if (mains > 0 && light >= mains && us >= mains * 0.5) us = std::max(1.0, std::floor(us / mains + 0.05)) * mains;
    us = std::clamp(us, r.minUs, r.maxUs);
    double gain = std::max(light / us, 1.0);
    if (gain > most) { gain = most; us = std::min(light / gain, r.maxUs); }
    return { us, gain * least };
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
    const double keep = 0.88 / std::max(top, 1e-3) * (1 - std::min(double(m.full) * 6, 0.35));
    if (!spot) want = std::max(std::min(want, keep), want / 5);
    want *= std::pow(2.0, double(std::clamp(ev, -4.f, 4.f)) * (spot ? 1.0 : 0.5));
    // What this frame says the light should be, whatever it was taken with: frames still on their way with older settings
    // then agree with it, and the picture goes there in one line and not in three that cross.
    if (light <= 0) light = taken.light();
    const double off = std::log2(taken.light() * std::clamp(want, 1 / 16.0, 16.0) / light), far = std::fabs(off);
    steady = far < 0.12 ? steady + 1 : 0;
    // Nothing at all once it is right, or the picture would breathe.
    if (far > 0.1) moving = true;
    if (far < 0.03) moving = false;
    if (moving) light *= std::pow(2.0, off * 0.35);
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
    step = (high - low) / 9;
    start = low; place = low; bestPlace = low; wait = 2;
}

void Focus::settle()
{
    // Detail falls off from its top as one over a parabola: the one that fits all of the last look best, the sharp places
    // above all, has its lowest point there. Three places alone would say what their noise says.
    size_t b = 0;
    for (size_t i = 0; i < tried.size(); i++) if (tried[i].second > tried[b].second) b = i;
    double at = tried[b].first;
    double s[5]{}, t[3]{};
    for (const auto &[x, y] : tried) {
        const double d = double(x - tried[b].first) / step, much = std::max(double(y) / double(tried[b].second), 0.05);
        double p = much * much * much * much;
        for (int k = 0; k < 5; k++) { s[k] += p; if (k < 3) t[k] += p / much; p *= d; }
    }
    // c + b d + a d^2, by Cramer's rule.
    const auto det = [](double a, double b, double c, double d, double e, double f, double g, double h, double i) { return a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g); };
    const double all = det(s[0], s[1], s[2], s[1], s[2], s[3], s[2], s[3], s[4]);
    if (tried.size() >= 4 && std::fabs(all) > 1e-9) {
        const double bend = det(s[0], s[1], t[0], s[1], s[2], t[1], s[2], s[3], t[2]) / all, lean = det(s[0], t[0], s[2], s[1], t[1], s[3], s[2], t[2], s[4]) / all;
        if (bend > 0) at += std::clamp(-0.5 * lean / bend, -1.0, 1.0) * step;
    }
    place = std::clamp(int(std::lround(at)), low, high);
    good = top > 1.25f * least && top > 1e-4f;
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
            state = State::Fine; least = top = detail;
            for (const auto &i : tried) { least = std::min(least, i.second); top = std::max(top, i.second); }
            tried.clear(); best = 0;
            step = std::max((far - near) / 5, 1); start = far; place = near; wait = 2;
        } else { place += step; wait = 1; }
        break;
    case State::Fine:
        tried.push_back({ place, detail });
        if (detail > best) { best = detail; bestPlace = place; }
        least = std::min(least, detail); top = std::max(top, detail);
        if (place + step <= start) { place += step; wait = 1; break; }
        // Once more, closer: between these steps a fast lens still goes from sharp to soft.
        state = State::Finest; tried.clear();
        step = std::max(step * 2 / 5, 1); place = std::max(bestPlace - 2 * step, low); start = std::min(bestPlace + 2 * step, high); wait = 2;
        break;
    case State::Finest:
        tried.push_back({ place, detail });
        least = std::min(least, detail); top = std::max(top, detail);
        if (place + step > start) settle();
        else { place += step; wait = 1; }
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

static float slip(const std::array<float, Measured::kLine> &a, const std::array<float, Measured::kLine> &b)
{
    constexpr int n = Measured::kLine, reach = 24;
    // Changes along the line, not brightness: exposure may have moved too. Softened first, so that an edge between two
    // places is between two places.
    const auto changes = [](const std::array<float, n> &v) {
        std::array<float, n> soft{}, d{};
        for (int i = 3; i < n - 3; i++) soft[size_t(i)] = (v[size_t(i - 3)] + v[size_t(i + 3)] + 2 * (v[size_t(i - 2)] + v[size_t(i + 2)]) + 3 * (v[size_t(i - 1)] + v[size_t(i + 1)]) + 4 * v[size_t(i)]) / 16;
        for (int i = 5; i < n - 5; i++) d[size_t(i)] = soft[size_t(i + 1)] - soft[size_t(i - 1)];
        return d;
    };
    const auto da = changes(a), db = changes(b);
    const auto cost = [&](int s) {
        float sum = 0;
        for (int i = reach + 2; i < n - reach - 2; i++) { const float d = da[size_t(i)] - db[size_t(i + s)]; sum += d * d; }
        return sum;
    };
    std::array<float, 2 * reach + 1> all;
    size_t best = 0;
    for (int s = -reach; s <= reach; s++) { all[size_t(s + reach)] = cost(s); if (all[size_t(s + reach)] < all[best]) best = size_t(s + reach); }
    // At the end of the reach it is another picture, and not a movement.
    if (best == 0 || best == 2 * reach) return 0;
    // The rest of a step, from how steep the line is there.
    const int whole = int(best) - reach;
    float up = 0, down = 1e-6f;
    for (int i = reach + 6; i < n - reach - 6; i++) {
        const float g = 0.5f * (db[size_t(i + whole + 1)] - db[size_t(i + whole - 1)]);
        up += g * (da[size_t(i)] - db[size_t(i + whole)]); down += g * g;
    }
    return (float(whole) + std::clamp(up / down, -1.f, 1.f)) / float(n);
}

size_t suited(const std::vector<std::pair<int, int>> &sizes, int across)
{
    const auto area = [&](size_t i) { return int64_t(sizes[i].first) * sizes[i].second; };
    if (across > 0) {
        size_t enough = sizes.size();
        for (size_t i = 0; i < sizes.size(); i++) if (sizes[i].first >= across && sizes[i].second >= across * 9 / 16 && (enough == sizes.size() || area(i) < area(enough))) enough = i;
        if (enough < sizes.size()) return enough;
    }
    size_t best = 0;
    for (size_t i = 1; i < sizes.size(); i++) {
        const bool fits = sizes[i].first <= 2400, had = sizes[best].first <= 2400;
        if (fits != had ? fits : fits ? area(i) > area(best) : area(i) < area(best)) best = i;
    }
    return best;
}

float noise(const RawView &a, const RawView &b)
{
    if (a.width != b.width || a.height != b.height || a.stride != b.stride) return 0;
    // One pixel of every 40 x 24: a few thousand.
    std::vector<float> d;
    d.reserve(size_t(a.width / 40 + 1) * size_t(a.height / 24 + 1));
    const float scale = 1 / (a.white - a.black);
    for (int y = 13; y < a.height; y += 24) for (int x = 20; x < a.width; x += 40) {
        const size_t at = size_t(y) * size_t(a.stride) + size_t(x / 4) * 5;
        const auto light = [&](const RawView &v) { return (float(v.data[at] << 2 | (v.data[at + 4] & 3)) - v.black) * scale; };
        const float p = light(a), q = light(b);
        // Black and what is too bright have none that shows.
        if (p + q < 0.004f || p > 0.9f || q > 0.9f) continue;
        d.push_back(std::fabs(std::sqrt(std::max(p, 0.f) + 0.004f) - std::sqrt(std::max(q, 0.f) + 0.004f)));
    }
    if (d.size() < 64) return 0;
    const auto quarter = d.begin() + std::ptrdiff_t(d.size() / 4);
    std::nth_element(d.begin(), quarter, d.end());
    return *quarter / 0.3186f / std::sqrt(2.f);
}

Steady::Shift Steady::next(const Measured &m, float room)
{
    if (have) { px += slip(c, m.columns); py += slip(r, m.rows); }
    c = m.columns; r = m.rows; have = true;
    // The path of a calm hand: slow to follow, and never further behind than there is picture to spare.
    sx += 0.05f * (px - sx); sy += 0.05f * (py - sy);
    sx = std::clamp(sx, px - room, px + room); sy = std::clamp(sy, py - room, py + room);
    return { px - sx, py - sy };
}

}
