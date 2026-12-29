// Two microphones hear the same room. One is a pair of earbuds: later, quieter,
// without the high and the low, with noise of its own and a clock of its own.
#include "../../src/native/camera/match.h"
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <random>
using namespace rime;

static int failures = 0;
#define CHECK(ok, ...) do { if (!(ok)) { std::printf("  not ok: " __VA_ARGS__); std::printf("\n"); failures++; } } while (0)

enum Room { Talk, Hum, Quiet, Apart };
// Something like speech: a voice's pitch that wanders, in syllables, and hiss.
static std::vector<float> room(Room kind, int seconds, unsigned seed)
{
    std::mt19937 rng(seed); std::normal_distribution<float> any; std::uniform_real_distribution<float> even;
    std::vector<float> o(size_t(seconds) * 48000);
    float pitch = 140, level = 0, want = 0, low = 0; double phase = 0;
    for (size_t i = 0; i < o.size(); i++) {
        if (i % 7200 == 0) { want = even(rng) < 0.35f ? 0 : even(rng); pitch = 100 + 120 * even(rng); }
        level += (want - level) * 0.002f; phase += double(pitch) / 48000; phase -= std::floor(phase);
        low += 0.25f * (any(rng) - low);
        const float voice = level * (float(phase) - 0.5f + 0.5f * low), hum = 0.5f * float(std::sin(double(i) * 2 * M_PI * 300 / 48000));
        o[i] = kind == Hum ? hum : kind == Quiet ? 0 : 0.3f * voice;
    }
    return o;
}

static void hear(const char *what, Room kind, double late, double ppm, double noise, bool found)
{
    constexpr int seconds = 40;
    const auto a = room(kind, seconds, 1), b = kind == Apart ? room(Talk, seconds, 2) : a;
    std::mt19937 rng(9); std::normal_distribution<double> any;
    Match m;
    const int64_t start = 9000000000; double soft = 0, slow = 0, first = 0, spent = 0;
    for (int piece = 0; (piece + 1) * 1024 < seconds * 48000 * 0.98; piece++) {
        std::vector<float> own(1024), far(2048);
        for (int i = 0; i < 1024; i++) {
            const int n = piece * 1024 + i;
            own[size_t(i)] = a[size_t(n)] + float(0.002 * any(rng));
            // Its own clock, and it says of each piece that it was heard `late` after it was.
            const double at = double(n) / (1 + ppm * 1e-6); const auto k = size_t(at); const float f = float(at - double(k));
            soft += 0.4 * (double(b[k] + f * (b[k + 1] - b[k])) - soft); slow += 0.02 * (soft - slow);
            far[size_t(i) * 2] = far[size_t(i) * 2 + 1] = float(0.4 * (soft - slow) + noise * any(rng));
        }
        const auto t0 = std::chrono::steady_clock::now();
        const int64_t ns = start + int64_t(piece) * 1024 * 1000000000 / 48000;
        m.add(1, own.data(), 1024, 1, ns + int64_t(any(rng) * 5e5));
        m.add(0, far.data(), 1024, 2, start + int64_t(double(piece) * 1024 / 48000 / (1 + ppm * 1e-6) * 1e9 + late * 1e9 + any(rng) * 1.5e6));
        spent = std::max(spent, std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - t0).count());
        if (!first && m.late()) first = double(piece) * 1024 / 48000;
    }
    const double off = m.late() ? (*m.late() - late) * 1000 : 0;
    std::printf("%-28s %s, %.1f ms off, after %.0f s, at most %.1f ms of work\n", what, m.late() ? "found" : "not found", off, first, spent);
    CHECK(found == m.late().has_value(), "%s", what);
    CHECK(std::fabs(off) < 3 && first < 12, "%s: %.1f ms off after %.0f s", what, off, first);
}

int main()
{
    hear("talk, 180 ms", Talk, 0.18, 60, 0.002, true); hear("talk, 0 ms", Talk, 0, 0, 0.002, true); hear("talk, 420 ms, noisy", Talk, 0.42, -100, 0.02, true); hear("talk, 30 ms early", Talk, -0.03, 0, 0.002, true);
    // It is better to say nothing than something wrong.
    hear("nothing to hear", Quiet, 0.2, 0, 0, false); hear("only a hum", Hum, 0.2, 0, 0.002, false); hear("two different rooms", Apart, 0.2, 0, 0.002, false);
    if (!failures) std::printf("ok\n");
    return failures != 0;
}
