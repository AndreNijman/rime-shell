// Looks: a table from colour to colour, with the film's own habits beside it.
#include "photo.h"
#include <charconv>
#include <fstream>
#include <stdexcept>

namespace rime {

void Cube::apply(float &r, float &g, float &b) const
{
    if (n < 2) return;
    const float top = float(n - 1);
    const std::array<float, 3> in{ r, g, b };
    std::array<int, 3> i; std::array<float, 3> f;
    for (size_t c = 0; c < 3; c++) {
        const float v = std::clamp((in[c] - low[c]) / (high[c] - low[c]), 0.f, 1.f) * top;
        i[c] = std::min(int(v), n - 2); f[c] = v - i[c];
    }
    const auto at = [&](int dr, int dg, int db) { return &rgb[size_t(((i[2] + db) * n + i[1] + dg) * n + i[0] + dr) * 3]; };
    // Four corners of the cube's cell, in the order the colour passes them: greys stay grey.
    const float *a = at(0, 0, 0), *z = at(1, 1, 1), *p, *q;
    float w0, w1, w2, w3;
    const float x = f[0], y = f[1], t = f[2];
    if (x >= y) {
        if (y >= t) { p = at(1, 0, 0); q = at(1, 1, 0); w0 = 1 - x; w1 = x - y; w2 = y - t; w3 = t; }
        else if (x >= t) { p = at(1, 0, 0); q = at(1, 0, 1); w0 = 1 - x; w1 = x - t; w2 = t - y; w3 = y; }
        else { p = at(0, 0, 1); q = at(1, 0, 1); w0 = 1 - t; w1 = t - x; w2 = x - y; w3 = y; }
    } else {
        if (t >= y) { p = at(0, 0, 1); q = at(0, 1, 1); w0 = 1 - t; w1 = t - y; w2 = y - x; w3 = x; }
        else if (t >= x) { p = at(0, 1, 0); q = at(0, 1, 1); w0 = 1 - y; w1 = y - t; w2 = t - x; w3 = x; }
        else { p = at(0, 1, 0); q = at(1, 1, 0); w0 = 1 - y; w1 = y - x; w2 = x - t; w3 = t; }
    }
    r = w0 * a[0] + w1 * p[0] + w2 * q[0] + w3 * z[0];
    g = w0 * a[1] + w1 * p[1] + w2 * q[1] + w3 * z[1];
    b = w0 * a[2] + w1 * p[2] + w2 * q[2] + w3 * z[2];
}

// Files come from anywhere, so every number is checked.
Cube readCube(std::string_view text)
{
    Cube c;
    size_t want = 0;
    if (text.substr(0, 3) == "\xEF\xBB\xBF") text.remove_prefix(3);
    const auto blank = [](char x) { return x == ' ' || x == '\t' || x == '\r'; };
    while (!text.empty()) {
        const size_t end = std::min(text.find('\n'), text.size());
        std::string_view line = text.substr(0, end);
        text.remove_prefix(std::min(end + 1, text.size()));
        const auto word = [&] {
            while (!line.empty() && blank(line.front())) line.remove_prefix(1);
            size_t n = 0; while (n < line.size() && !blank(line[n])) n++;
            const std::string_view w = line.substr(0, n);
            line.remove_prefix(n);
            return w;
        };
        const auto number = [&] {
            std::string_view w = word();
            if (!w.empty() && w.front() == '+') w.remove_prefix(1);
            float v = 0;
            const auto [stop, wrong] = std::from_chars(w.data(), w.data() + w.size(), v);
            if (w.empty() || wrong == std::errc::invalid_argument || stop != w.data() + w.size() || !std::isfinite(v) || std::fabs(v) > 1e4f) throw std::runtime_error("the look's file has something in it that is no number");
            return v;
        };
        while (!line.empty() && blank(line.front())) line.remove_prefix(1);
        if (line.empty() || line.front() == '#') continue;
        if (std::isalpha(static_cast<unsigned char>(line.front()))) {
            const std::string_view w = word();
            if (w == "LUT_1D_SIZE") throw std::runtime_error("this look only changes brightness curves (a 1D LUT); a 3D one is needed");
            if (w == "LUT_3D_SIZE") {
                const float n = number();
                if (!(n >= 2 && n <= 65) || n != std::floor(n)) throw std::runtime_error("the look's size is not one between 2 and 65");
                c.n = int(n);
                want = size_t(c.n) * size_t(c.n) * size_t(c.n) * 3;
                c.rgb.clear(); c.rgb.reserve(want);
            } else if (w == "DOMAIN_MIN") for (float &v : c.low) v = number();
            else if (w == "DOMAIN_MAX") for (float &v : c.high) v = number();
            else if (w == "LUT_3D_INPUT_RANGE") { c.low.fill(number()); c.high.fill(number()); }
            continue;      // a title, or another program's own words
        }
        if (!want) throw std::runtime_error("this is not a .cube look");
        if (c.rgb.size() >= want) throw std::runtime_error("the look has more colours than it says");
        for (int i = 0; i < 3; i++) c.rgb.push_back(std::clamp(number(), 0.f, 1.f));
    }
    if (!want) throw std::runtime_error("this is not a .cube look");
    if (c.rgb.size() != want) throw std::runtime_error("the look's file is cut short");
    for (size_t i = 0; i < 3; i++) if (!(c.high[i] - c.low[i] > 1e-6f)) throw std::runtime_error("the look's range makes no sense");
    return c;
}

Cube openCube(const std::string &path)
{
    std::ifstream in(path, std::ios::binary | std::ios::ate);
    const std::streamoff size = in ? std::streamoff(in.tellg()) : -1;
    if (size < 0) throw std::runtime_error("the look can't be opened");
    if (size > (64 << 20)) throw std::runtime_error("the look's file is too large");
    std::string text(size_t(size), 0);
    in.seekg(0); in.read(text.data(), size);
    return readCube(std::string_view(text));
}

namespace {
struct Recipe {
    const char *id, *name;
    float contrast, pivot;            // around a brightness
    float black, white;               // where they end up
    float saturation;
    std::array<float, 3> shadows, middle, lights;      // added, by brightness
    std::array<float, 6> hue, amount;                  // red, yellow, green, cyan, blue, magenta: turned (in degrees), and how much colour
    float grain, halation, fade;
    bool mono; std::array<float, 3> mix;
};
const Recipe kRecipes[] = {
    // Late sun: warm lights, cool shadows, greens towards olive.
    { "ember", "Ember", 1.12f, 0.45f, 0.025f, 0.985f, 1.02f, { -0.012f, 0.004f, 0.022f }, { 0.030f, 0.006f, -0.028f }, { 0.034f, 0.008f, -0.055f }, { -3, 4, 20, 8, 8, 0 }, { 1.05f, 1.02f, 0.78f, 0.85f, 0.88f, 0.95f }, 0.35f, 0.35f, 0, false, {} },
    // Slide film: deep, clean, strong.
    { "slide", "Slide", 1.26f, 0.46f, 0.0f, 1.0f, 1.20f, { -0.004f, -0.002f, 0.006f }, { 0, 0, 0 }, { 0.004f, 0.002f, -0.004f }, { -2, -2, 6, 4, 2, 0 }, { 1.05f, 1.05f, 1.06f, 1.08f, 1.08f, 1.0f }, 0.12f, 0, 0, false, {} },
    // Print film left in the sun: soft, pale, a little warm.
    { "salt", "Salt", 0.86f, 0.52f, 0.075f, 0.965f, 0.78f, { 0.012f, 0.008f, 0.014f }, { 0.008f, 0.004f, -0.002f }, { 0.008f, 0.004f, -0.010f }, { 2, 3, 14, 6, 8, 4 }, { 1.0f, 0.92f, 0.75f, 0.85f, 0.9f, 0.9f }, 0.28f, 0.12f, 1, false, {} },
    // Overcast: cool and quiet, skin left alone.
    { "slate", "Slate", 1.08f, 0.47f, 0.015f, 0.985f, 0.74f, { -0.010f, 0.000f, 0.018f }, { -0.006f, 0.000f, 0.010f }, { -0.004f, 0.002f, 0.006f }, { 0, 2, 12, 2, 3, 0 }, { 1.12f, 0.9f, 0.62f, 0.95f, 1.0f, 0.8f }, 0.16f, 0, 0, false, {} },
    // Street lamps: teal below, amber above.
    { "neon", "Neon", 1.18f, 0.42f, 0.02f, 0.99f, 1.08f, { -0.045f, 0.014f, 0.050f }, { -0.006f, 0.000f, 0.012f }, { 0.045f, 0.006f, -0.030f }, { -4, 8, -14, 6, 14, 8 }, { 1.1f, 1.0f, 0.8f, 1.1f, 1.1f, 1.15f }, 0.3f, 0.75f, 0, false, {} },
    // The bush in summer: grey greens, dry yellows, a pale sky.
    { "gum", "Gum", 1.02f, 0.48f, 0.035f, 0.98f, 0.90f, { 0.004f, 0.008f, 0.002f }, { 0.008f, 0.006f, -0.010f }, { 0.012f, 0.008f, -0.014f }, { -4, 6, 24, 4, 10, 0 }, { 0.98f, 0.95f, 0.58f, 0.75f, 0.8f, 0.85f }, 0.25f, 0.15f, 0.4f, false, {} },
    // Black and white: a yellow filter, soft shoulders.
    { "silver", "Silver", 1.12f, 0.46f, 0.02f, 0.985f, 0, { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, {}, { 1, 1, 1, 1, 1, 1 }, 0.4f, 0.1f, 0, true, { 0.34f, 0.56f, 0.10f } },
    // Black and white through a red filter, pushed: dark skies, hard light.
    { "ink", "Ink", 1.52f, 0.44f, 0.0f, 1.0f, 0, { 0, 0, 0 }, { 0, 0, 0 }, { 0, 0, 0 }, {}, { 1, 1, 1, 1, 1, 1 }, 0.75f, 0, 0, true, { 0.66f, 0.36f, -0.02f } },
};

float luma(const std::array<float, 3> &c) { return 0.2126f * c[0] + 0.7152f * c[1] + 0.0722f * c[2]; }

std::array<float, 3> cook(const Recipe &k, std::array<float, 3> c)
{
    // Contrast that never leaves 0 to 1: a power on each side of the pivot.
    const auto bend = [&](float v) {
        v = std::clamp(v, 0.f, 1.f);
        const float s = v < k.pivot ? k.pivot * std::pow(v / k.pivot, k.contrast) : 1 - (1 - k.pivot) * std::pow((1 - v) / (1 - k.pivot), k.contrast);
        return s;
    };
    if (k.mono) {
        const float v = bend(std::clamp(k.mix[0] * c[0] + k.mix[1] * c[1] + k.mix[2] * c[2], 0.f, 1.f));
        const float o = k.black + (k.white - k.black) * v;
        return { o, o, o };
    }
    // Hue by sixths, blended, on the distance from grey, so greys are never touched.
    const float hi = std::max({ c[0], c[1], c[2] }), lo = std::min({ c[0], c[1], c[2] }), d = hi - lo;
    float turn = 0, much = 1;
    if (d > 1e-5f) {
        float h = hi == c[0] ? (c[1] - c[2]) / d : hi == c[1] ? 2 + (c[2] - c[0]) / d : 4 + (c[0] - c[1]) / d;
        if (h < 0) h += 6;
        const size_t i = size_t(h) % 6, j = (i + 1) % 6;
        const float f = h - std::floor(h), e = f * f * (3 - 2 * f);
        turn = k.hue[i] + e * (k.hue[j] - k.hue[i]); much = k.amount[i] + e * (k.amount[j] - k.amount[i]);
    }
    const float y = luma(c);
    // Turned in a plane of even brightness.
    const float u = c[2] - y, v = c[0] - y;
    const float r = turn * float(M_PI) / 180, s = k.saturation * much;
    const float u2 = (u * std::cos(r) + v * std::sin(r)) * s, v2 = (v * std::cos(r) - u * std::sin(r)) * s;
    c = { y + v2, y - (0.2126f * v2 + 0.0722f * u2) / 0.7152f, y + u2 };
    const float after = std::clamp(luma(c), 0.f, 1.f);
    const float ws = (1 - after) * (1 - after), wl = after * after, wm = 1 - ws - wl;
    for (size_t i = 0; i < 3; i++) {
        c[i] = bend(c[i] + ws * k.shadows[i] + wm * k.middle[i] + wl * k.lights[i]);
        c[i] = k.black + (k.white - k.black) * c[i];
    }
    return c;
}
}

std::vector<Look> builtinLooks()
{
    std::vector<Look> out;
    for (const Recipe &k : kRecipes) {
        Look l{ k.id, k.name, {}, k.grain, k.halation, k.fade };
        constexpr int n = 33;
        l.cube.n = n;
        l.cube.rgb.reserve(size_t(n * n * n) * 3);
        for (int b = 0; b < n; b++) for (int g = 0; g < n; g++) for (int r = 0; r < n; r++) {
            const auto c = cook(k, { float(r) / (n - 1), float(g) / (n - 1), float(b) / (n - 1) });
            for (float v : c) l.cube.rgb.push_back(std::clamp(v, 0.f, 1.f));
        }
        out.push_back(std::move(l));
    }
    return out;
}

Look findLook(const std::string &which)
{
    if (which.empty()) return {};
    if (which.find('/') != std::string::npos) return { which, "", openCube(which), 0, 0, 0 };
    for (Look &l : builtinLooks()) if (l.id == which) return l;
    throw std::runtime_error("there is no look called " + which);
}

}
