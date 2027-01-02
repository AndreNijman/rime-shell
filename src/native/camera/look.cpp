// Looks: a table from colour to colour, with the film's own habits beside it.
#include "photo.h"
#include <charconv>
#include <cstdio>
#include <cstdlib>
#include <cstring>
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

// Our own small way of keeping one: its size, its range, and sixteen bits for each number.
static constexpr std::string_view kPacked = "RIME LOOK 1\n";
std::string packed(const Cube &c)
{
    std::string out(kPacked);
    out += char(c.n);
    for (const auto *v : { &c.low, &c.high }) for (float f : *v) { char b[4]; std::memcpy(b, &f, 4); out.append(b, 4); }
    for (float f : c.rgb) { const auto v = uint16_t(std::clamp(f, 0.f, 1.f) * 65535 + 0.5f); out += char(v & 255); out += char(v >> 8); }
    return out;
}
static Cube unpacked(std::string_view in)
{
    Cube c;
    if (in.size() < 25) throw std::runtime_error("the look's file is cut short");
    c.n = static_cast<unsigned char>(in[0]);
    if (c.n < 2 || c.n > 65) throw std::runtime_error("the look's size is not one between 2 and 65");
    std::memcpy(c.low.data(), &in[1], 12); std::memcpy(c.high.data(), &in[13], 12);
    for (size_t i = 0; i < 3; i++) if (!std::isfinite(c.low[i]) || !std::isfinite(c.high[i]) || !(c.high[i] - c.low[i] > 1e-6f)) throw std::runtime_error("the look's range makes no sense");
    const size_t want = size_t(c.n) * size_t(c.n) * size_t(c.n) * 3;
    if (in.size() != 25 + want * 2) throw std::runtime_error("the look's file is cut short");
    c.rgb.resize(want);
    for (size_t i = 0; i < want; i++) c.rgb[i] = float(static_cast<unsigned char>(in[25 + i * 2]) | static_cast<unsigned char>(in[26 + i * 2]) << 8) / 65535;
    return c;
}

// Files come from anywhere, so every number is checked.
Cube readCube(std::string_view text)
{
    Cube c;
    size_t want = 0;
    if (text.substr(0, kPacked.size()) == kPacked) return unpacked(text.substr(kPacked.size()));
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
#if defined(_LIBCPP_VERSION) && _LIBCPP_VERSION < 200000
            // Android's library can't read such numbers this way yet. Nobody changes the locale there.
            char copy[64]; char *stop = copy;
            const size_t n = std::min(w.size(), sizeof copy - 1);
            std::copy_n(w.data(), n, copy); copy[n] = 0;
            v = std::strtof(copy, &stop);
            const bool right = !w.empty() && n == w.size() && stop == copy + n;
#else
            const auto [stop, wrong] = std::from_chars(w.data(), w.data() + w.size(), v);
            const bool right = !w.empty() && wrong != std::errc::invalid_argument && stop == w.data() + w.size();
#endif
            if (!right || !std::isfinite(v) || std::fabs(v) > 1e4f) throw std::runtime_error("the look's file has something in it that is no number");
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

namespace {
constexpr int kSize = 33;                     // as fine as a look has to be, where that shows no difference

// A finished picture's colour as a camera's flat log picture would have it: the
// lights a screen can't show are opened up again, then S-Gamut3.Cine and S-Log3,
// whose curve the other makers' are close to.
void toLog(float &r, float &g, float &b)
{
    float c[3] = { r, g, b };
    for (float &v : c) {
        const float l = v <= 0.04045f ? v / 12.92f : std::pow((v + 0.055f) / 1.055f, 2.4f);
        v = l / (1 - 0.75f * l);
    }
    const float s[3] = { 0.6457f * c[0] + 0.2592f * c[1] + 0.0951f * c[2], 0.0875f * c[0] + 0.7596f * c[1] + 0.1529f * c[2], 0.0370f * c[0] + 0.1293f * c[1] + 0.8337f * c[2] };
    const auto curve = [](float x) { return x >= 0.01125f ? (420 + std::log10((x + 0.01f) / 0.19f) * 261.5f) / 1023 : (x * (171.2102946929f - 95) / 0.01125f + 95) / 1023; };
    r = curve(s[0]); g = curve(s[1]); b = curve(s[2]);
}

Cube baked(const Cube &in, int n, bool log)
{
    Cube out;
    out.n = n; out.rgb.reserve(size_t(n) * size_t(n) * size_t(n) * 3);
    const float top = float(n - 1);
    for (int b = 0; b < n; b++) for (int g = 0; g < n; g++) for (int r = 0; r < n; r++) {
        float c[3] = { float(r) / top, float(g) / top, float(b) / top };
        if (log) toLog(c[0], c[1], c[2]);
        in.apply(c[0], c[1], c[2]);
        out.rgb.insert(out.rgb.end(), c, c + 3);
    }
    return out;
}

}

Cube tidy(const Cube &in, bool log)
{
    if (log) return baked(in, std::max(kSize, std::min(in.n, 49)), true);
    if (in.n <= kSize) return in;
    Cube small = baked(in, kSize, false);
    float worst = 0;
    for (int i = 0; i < 4096; i++) {
        const float x = float(i % 16) / 15, y = float(i / 16 % 16) / 15, z = float(i / 256) / 15;
        float a[3] = { x, y, z }, b[3] = { x, y, z };
        in.apply(a[0], a[1], a[2]); small.apply(b[0], b[1], b[2]);
        for (int k = 0; k < 3; k++) worst = std::max(worst, std::fabs(a[k] - b[k]));
    }
    return worst < 0.012f ? small : in;
}

std::string written(const Cube &c)
{
    std::string out = "LUT_3D_SIZE " + std::to_string(c.n) + '\n';
    out.reserve(c.rgb.size() * 8 + 200);
    char line[160];
    if (c.low != std::array<float, 3>{ 0, 0, 0 } || c.high != std::array<float, 3>{ 1, 1, 1 }) {
        std::snprintf(line, sizeof line, "DOMAIN_MIN %.6g %.6g %.6g\nDOMAIN_MAX %.6g %.6g %.6g\n", double(c.low[0]), double(c.low[1]), double(c.low[2]), double(c.high[0]), double(c.high[1]), double(c.high[2]));
        out += line;
    }
    for (size_t i = 0; i + 2 < c.rgb.size(); i += 3) { std::snprintf(line, sizeof line, "%.5g %.5g %.5g\n", double(c.rgb[i]), double(c.rgb[i + 1]), double(c.rgb[i + 2])); out += line; }
    return out;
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
// Colours are bent in Oklab, where a turn of the hue keeps its brightness. Hues are
// given for eight of them: red, orange, yellow, green, teal, blue, violet, pink.
using Hues = std::array<float, 8>;
constexpr Hues kSame{ 1, 1, 1, 1, 1, 1, 1, 1 };
struct Tint { float hue, much; };                      // a colour's direction in degrees, and how far towards it
struct Recipe {
    const char *id, *name;
    float contrast, pivot;            // around a brightness
    float black, white;               // where they end up
    float colour, deep;               // how much of it, and how much darker strong colour is, as dye on film
    float inDark, inLight;            // colour that is left in the shadows and in the lights
    Tint shadows, middle, lights;
    Hues turn, amount, bright;        // degrees, times, and brightness added where a colour is strong
    float grain, halation, fade;
    bool mono = false; std::array<float, 3> mix{};
};
// Tints: 30 red, 60 orange, 80 gold, 110 yellow, 145 green, 195 teal, 250 blue, 300 violet, 350 pink.
const Recipe kRecipes[] = {
    // Late sun on a print: gold lights, blue under them, greens gone to olive.
    { "ember", "Ember", 1.16f, 0.46f, 0.030f, 0.975f, 1.04f, 0.10f, 0.85f, 0.95f, { 265, 0.012f }, { 65, 0.020f }, { 80, 0.042f },
      { 4, 2, -10, -26, 0, -6, 0, 10 }, { 1.08f, 1.14f, 1.0f, 0.72f, 0.70f, 0.72f, 0.75f, 0.95f }, { 0, 0.02f, 0.02f, -0.03f, -0.02f, -0.03f, 0, 0 }, 0.35f, 0.35f, 0 },
    // Print film as cinemas show it: teal shadows, warm skin, colour that is dense and never loud.
    { "reel", "Reel", 1.26f, 0.44f, 0.020f, 0.965f, 0.98f, 0.24f, 0.90f, 0.80f, { 215, 0.034f }, { 70, 0.006f }, { 75, 0.030f },
      { 6, -2, -14, 22, 10, -22, -20, 10 }, { 1.05f, 1.10f, 0.86f, 0.66f, 0.95f, 0.92f, 0.60f, 0.80f }, { -0.02f, 0.02f, 0, -0.04f, -0.03f, -0.05f, -0.03f, 0 }, 0.30f, 0.45f, 0 },
    // Portrait film: open shadows, soft skin, cream in the lights, quiet greens.
    { "linen", "Linen", 0.94f, 0.42f, 0.040f, 0.985f, 0.92f, 0.04f, 0.90f, 0.85f, { 150, 0.006f }, { 55, 0.008f }, { 85, 0.022f },
      { 8, 4, 0, -10, 6, -10, -6, 6 }, { 0.92f, 0.98f, 0.92f, 0.70f, 0.80f, 0.78f, 0.80f, 0.90f }, { 0.03f, 0.04f, 0.02f, 0.02f, 0.02f, 0.02f, 0.02f, 0.03f }, 0.22f, 0.15f, 0.2f },
    // Slide film: deep, clean, strong.
    { "slide", "Slide", 1.34f, 0.47f, 0.0f, 1.0f, 1.30f, 0.26f, 0.95f, 0.95f, { 270, 0.006f }, { 0, 0 }, { 80, 0.004f },
      { 2, -2, -4, 4, 4, -5, 0, 0 }, { 1.05f, 1.02f, 1.05f, 1.12f, 1.10f, 1.14f, 1.10f, 1.10f }, { 0, 0, 0, -0.02f, -0.02f, -0.04f, 0, 0 }, 0.12f, 0, 0 },
    // A print left in the sun: soft and pale, blacks gone to plum.
    { "salt", "Salt", 0.78f, 0.55f, 0.115f, 0.955f, 0.72f, 0, 0.75f, 0.80f, { 330, 0.020f }, { 40, 0.008f }, { 95, 0.024f },
      { 6, 6, 4, 14, 0, -14, -10, 0 }, { 0.95f, 0.95f, 0.85f, 0.70f, 0.95f, 0.95f, 0.85f, 0.95f }, { 0.03f, 0.03f, 0.02f, 0.03f, 0.03f, 0.03f, 0.03f, 0.03f }, 0.28f, 0.12f, 1 },
    // The bush in summer: grey greens, dry gold, a pale sky.
    { "gum", "Gum", 1.04f, 0.47f, 0.045f, 0.970f, 0.88f, 0.08f, 0.85f, 0.75f, { 130, 0.012f }, { 85, 0.016f }, { 90, 0.026f },
      { 8, 8, -14, 26, 20, -26, -20, 10 }, { 0.98f, 1.08f, 0.95f, 0.46f, 0.55f, 0.55f, 0.60f, 0.80f }, { 0, 0.02f, 0.02f, 0.03f, 0.02f, 0.03f, 0, 0 }, 0.25f, 0.15f, 0.4f },
    // Sand: everything green or blue dries out, the warm half glows.
    { "dune", "Dune", 1.14f, 0.45f, 0.035f, 0.970f, 1.00f, 0.12f, 0.95f, 0.95f, { 40, 0.022f }, { 65, 0.030f }, { 82, 0.040f },
      { 10, 0, -24, -62, 0, 0, 40, 30 }, { 1.02f, 1.12f, 1.0f, 0.78f, 0.28f, 0.24f, 0.30f, 0.70f }, { -0.01f, 0.02f, 0.02f, 0, 0, 0.02f, 0, 0 }, 0.35f, 0.25f, 0.2f },
    // Under the trees after rain: dark greens, cold air, skin still alive.
    { "moss", "Moss", 1.18f, 0.40f, 0.030f, 0.925f, 0.80f, 0.18f, 0.80f, 0.60f, { 175, 0.026f }, { 150, 0.012f }, { 120, 0.018f },
      { 4, 0, 12, 14, -14, -40, -40, 0 }, { 0.90f, 1.0f, 0.72f, 0.82f, 0.80f, 0.60f, 0.40f, 0.60f }, { 0, 0.02f, -0.04f, -0.07f, -0.05f, -0.04f, -0.03f, 0 }, 0.30f, 0.10f, 0 },
    // Northern light: cool, clear and quiet.
    { "fjord", "Fjord", 1.12f, 0.45f, 0.025f, 0.985f, 0.78f, 0.12f, 0.90f, 0.70f, { 245, 0.034f }, { 235, 0.018f }, { 220, 0.014f },
      { 0, 4, 6, 24, 14, -8, -20, 0 }, { 0.95f, 0.90f, 0.62f, 0.58f, 1.05f, 1.12f, 0.85f, 0.80f }, { 0, 0.02f, 0, -0.03f, -0.02f, -0.03f, 0, 0 }, 0.18f, 0, 0 },
    // Silver left in the print: hard, and nearly without colour.
    { "slate", "Slate", 1.42f, 0.47f, 0.010f, 0.985f, 0.42f, 0.20f, 0.70f, 0.60f, { 240, 0.012f }, { 0, 0 }, { 95, 0.008f },
      { 0, 0, 0, 0, 0, 0, 0, 0 }, { 1.35f, 1.10f, 0.90f, 0.70f, 0.90f, 1.0f, 0.80f, 1.0f }, { -0.02f, 0, 0, -0.02f, -0.02f, -0.03f, 0, 0 }, 0.45f, 0, 0 },
    // The last of the light: rose above, violet below.
    { "dusk", "Dusk", 1.00f, 0.46f, 0.055f, 0.970f, 0.92f, 0.08f, 1.0f, 0.95f, { 290, 0.040f }, { 345, 0.022f }, { 35, 0.030f },
      { -6, -14, -26, 10, 20, 18, 10, 0 }, { 1.05f, 1.02f, 0.80f, 0.50f, 0.75f, 0.95f, 1.10f, 1.15f }, { 0.01f, 0.02f, 0.01f, 0, 0, -0.01f, 0.01f, 0.02f }, 0.28f, 0.45f, 0.3f },
    // Street lamps in the rain: teal below, magenta and amber above.
    { "neon", "Neon", 1.24f, 0.42f, 0.025f, 0.985f, 1.16f, 0.14f, 1.1f, 1.0f, { 210, 0.050f }, { 320, 0.012f }, { 15, 0.028f },
      { -14, -8, -18, 40, 14, 14, 16, -6 }, { 1.12f, 1.05f, 0.90f, 0.80f, 1.20f, 1.15f, 1.20f, 1.25f }, { 0, 0, 0, -0.03f, -0.01f, -0.02f, 0.01f, 0.01f }, 0.30f, 0.75f, 0 },
    // Black and white: a yellow filter, soft shoulders.
    { "silver", "Silver", 1.16f, 0.45f, 0.022f, 0.985f, 0, 0, 0, 0, {}, {}, {}, {}, kSame, {}, 0.40f, 0.10f, 0, true, { 0.36f, 0.56f, 0.08f } },
    // Through a red filter, pushed: dark skies, hard light.
    { "ink", "Ink", 1.62f, 0.45f, 0.0f, 1.0f, 0, 0, 0, 0, {}, {}, {}, {}, kSame, {}, 0.75f, 0, 0, true, { 0.86f, 0.26f, -0.12f } },
    // Morning haze: black and white with no black in it.
    { "fog", "Fog", 0.80f, 0.52f, 0.130f, 0.965f, 0, 0, 0, 0, { 250, 0.010f }, { 250, 0.004f }, { 95, 0.006f }, {}, kSame, {}, 0.45f, 0.30f, 0.6f, true, { 0.28f, 0.52f, 0.20f } },
    // An old brown print.
    { "umber", "Umber", 1.08f, 0.47f, 0.045f, 0.955f, 0, 0, 0, 0, { 45, 0.030f }, { 62, 0.040f }, { 85, 0.034f }, {}, kSame, {}, 0.50f, 0.20f, 0.3f, true, { 0.34f, 0.54f, 0.12f } },
};

float linear(float v) { return v <= 0.04045f ? v / 12.92f : std::pow((v + 0.055f) / 1.055f, 2.4f); }
float shown(float v) { return v <= 0.0031308f ? v * 12.92f : 1.055f * std::pow(v, 1 / 2.4f) - 0.055f; }

std::array<float, 3> lab(const std::array<float, 3> &c)
{
    const float r = linear(c[0]), g = linear(c[1]), b = linear(c[2]);
    const float l = std::cbrt(0.4122214708f * r + 0.5363325363f * g + 0.0514459929f * b), m = std::cbrt(0.2119034982f * r + 0.6806995451f * g + 0.1073969566f * b),
                s = std::cbrt(0.0883024619f * r + 0.2817188376f * g + 0.6299787005f * b);
    return { 0.2104542553f * l + 0.7936177850f * m - 0.0040720468f * s, 1.9779984951f * l - 2.4285922050f * m + 0.4505937099f * s, 0.0259040371f * l + 0.7827717662f * m - 0.8086757660f * s };
}
std::array<float, 3> light(float y, float a, float b)
{
    const float l = y + 0.3963377774f * a + 0.2158037573f * b, m = y - 0.1055613458f * a - 0.0638541728f * b, s = y - 0.0894841775f * a - 1.2914855480f * b;
    const float l3 = l * l * l, m3 = m * m * m, s3 = s * s * s;
    return { 4.0767416621f * l3 - 3.3077115913f * m3 + 0.2309699292f * s3, -1.2684380046f * l3 + 2.6097574011f * m3 - 0.3413193965f * s3, -0.0041960863f * l3 - 0.7034186147f * m3 + 1.7076147010f * s3 };
}
}

// What somebody would call a look, seen from what it does to greys and to the colours of things, and not from its name.
uint32_t kindsOf(const Cube &c)
{
    if (c.n < 2) return 0;
    const auto through = [&](float l, float a, float b) { auto v = light(l, a, b); for (float &x : v) x = shown(std::clamp(x, 0.f, 1.f)); c.apply(v[0], v[1], v[2]); return lab(v); };
    // Greys: which way the picture leans.
    float warm = 0;
    for (float l : { 0.35f, 0.5f, 0.65f, 0.8f }) { const auto o = through(l, 0, 0); warm += (o[2] + 0.5f * o[1]) / 4; }
    // Colours as skin, leaves and sky have them, round the circle: what is left of the difference between them.
    float left = 0; int many = 0;
    for (float l : { 0.45f, 0.62f, 0.78f }) {
        std::array<std::array<float, 3>, 12> o; float ma = 0, mb = 0;
        for (size_t i = 0; i < 12; i++) { const float h = float(i) * 0.5235988f; o[i] = through(l, 0.07f * std::cos(h), 0.07f * std::sin(h)); ma += o[i][1] / 12; mb += o[i][2] / 12; }
        for (const auto &v : o) { left += std::hypot(v[1] - ma, v[2] - mb) / 0.07f; many++; }
    }
    left /= float(many);
    const auto dark = through(0, 0, 0), bright = through(1, 0, 0);
    uint32_t k = 0;
    if (left < 0.12f) k |= kMono;
    else {
        if (left > 1.08f) k |= kVividKind;
        if (left < 0.55f) k |= kMuted;
        if (warm > 0.012f) k |= kWarm;
        if (warm < -0.010f) k |= kCool;
    }
    if (dark[0] > 0.20f || bright[0] < 0.87f) k |= kFaded;
    return k;
}

namespace {
// What a screen can't show loses colour, not brightness, and slowly at first.
std::array<float, 3> fitted(float y, float a, float b)
{
    const auto fits = [&](float k) { const auto c = light(y, a * k, b * k); return std::min({ c[0], c[1], c[2] }) >= -0.0004f && std::max({ c[0], c[1], c[2] }) <= 1.0004f; };
    float most = 2;
    if (!fits(most)) { float no = most; most = 0; for (int i = 0; i < 14; i++) { const float k = (most + no) / 2; (fits(k) ? most : no) = k; } }
    // 1 is wanted and `most` is there: straight up to eight tenths of it, then ever closer to it.
    const float want = most > 1e-4f ? 1 / most : 0, k = want <= 0.8f ? 1 : most * (0.8f + 0.2f * (1 - std::exp(-(want - 0.8f) / 0.2f)));
    std::array<float, 3> c = light(y, a * (want > 0 ? k : 0), b * (want > 0 ? k : 0));
    for (float &v : c) v = shown(std::clamp(v, 0.f, 1.f));
    return c;
}

float among(const Hues &of, float hue)
{
    constexpr Hues at{ 25, 58, 105, 145, 195, 255, 300, 345 };
    float h = hue < at[0] ? hue + 360 : hue;
    size_t i = 7;
    while (i > 0 && h < at[i]) i--;
    const float to = i == 7 ? at[0] + 360 : at[i + 1], f = (h - at[i]) / (to - at[i]), e = f * f * (3 - 2 * f);
    return of[i] + e * (of[(i + 1) % 8] - of[i]);
}

std::array<float, 3> cook(const Recipe &k, const std::array<float, 3> &in)
{
    // Contrast that never leaves 0 to 1: a power on each side of the pivot.
    const auto bend = [&](float v) {
        v = std::clamp(v, 0.f, 1.f);
        v = v < k.pivot ? k.pivot * std::pow(v / k.pivot, k.contrast) : 1 - (1 - k.pivot) * std::pow((1 - v) / (1 - k.pivot), k.contrast);
        return k.black + (k.white - k.black) * v;
    };
    // Tone goes by what a screen is sent for a grey as bright; Oklab's own brightness is that grey's, bent.
    const auto toned = [&](float y) { const float g = shown(std::clamp(y * y * y, 0.f, 1.f)); return std::cbrt(linear(bend(g))); };
    float y, a = 0, b = 0;
    if (k.mono) {
        const float g = std::clamp(k.mix[0] * in[0] + k.mix[1] * in[1] + k.mix[2] * in[2], 0.f, 1.f);
        y = std::cbrt(linear(bend(g)));
    } else {
        const auto c = lab(in);
        float much = std::hypot(c[1], c[2]), hue = std::atan2(c[2], c[1]) * float(180 / M_PI);
        if (hue < 0) hue += 360;
        const float strong = std::min(much / 0.15f, 1.f), sure = std::min(much / 0.03f, 1.f);
        hue += among(k.turn, hue) * sure;
        y = c[0] + strong * among(k.bright, hue < 0 ? hue + 360 : std::fmod(hue, 360.f)) - k.deep * 0.35f * strong * strong * c[0] * (1 - c[0]) * 2;
        const float was = std::max(y, 0.02f);
        y = toned(std::clamp(y, 0.f, 1.f));
        much *= k.colour * (1 + (among(k.amount, std::fmod(hue + 360, 360.f)) - 1) * sure);
        // Darker by the curve is less of it too, and lighter a little more: as much as the eye would want.
        much *= std::pow(std::clamp(y / was, 0.3f, 2.f), 0.6f);
        const float dark = std::clamp(1 - y / 0.45f, 0.f, 1.f), high = std::clamp((y - 0.72f) / 0.28f, 0.f, 1.f);
        much *= 1 + (k.inDark - 1) * dark * dark * (3 - 2 * dark) + (k.inLight - 1) * high * high * (3 - 2 * high);
        a = much * std::cos(hue * float(M_PI) / 180); b = much * std::sin(hue * float(M_PI) / 180);
    }
    // Tints by brightness, and none at the very ends unless those are lifted: black stays black.
    const float ws = std::pow(1 - y, 2.f) * 1.6f * std::min(y / 0.22f, 1.f), wl = y * y * std::min((1 - y) / 0.10f, 1.f), wm = 4 * y * (1 - y) * 0.6f;
    for (const auto &[t, w] : { std::pair{ k.shadows, ws }, { k.middle, wm }, { k.lights, wl } }) {
        a += w * t.much * std::cos(t.hue * float(M_PI) / 180); b += w * t.much * std::sin(t.hue * float(M_PI) / 180);
    }
    return fitted(y, a, b);
}
}

std::vector<Look> builtinLooks()
{
    std::vector<Look> out;
    for (const Recipe &k : kRecipes) {
        out.push_back({ k.id, k.name, {}, k.grain, k.halation, k.fade, {} });
    }
    return out;
}

Look findLook(const std::string &which)
{
    if (which.empty()) return {};
    if (which.find('/') != std::string::npos) return { which, "", openCube(which), 0, 0, 0, {} };
    for (const Recipe &k : kRecipes) {
        if (which != k.id) continue;
        Look l{ k.id, k.name, {}, k.grain, k.halation, k.fade, {} };
        constexpr int n = 33;
        l.cube.n = n;
        l.cube.rgb.reserve(size_t(n * n * n) * 3);
        for (int b = 0; b < n; b++) for (int g = 0; g < n; g++) for (int r = 0; r < n; r++) {
            const auto c = cook(k, { float(r) / (n - 1), float(g) / (n - 1), float(b) / (n - 1) });
            for (float v : c) l.cube.rgb.push_back(std::clamp(v, 0.f, 1.f));
        }
        return l;
    }
    throw std::runtime_error("there is no look called " + which);
}

}
