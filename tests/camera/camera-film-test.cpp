// Sound stays on the pictures: a microphone whose clock runs fast, one that loses
// pieces, one that starts late; and a film whose flash and click are in the same
// place when it is read back.
#include "../../src/native/camera/film.h"
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <random>
#include <thread>
using namespace rime;

static int failures = 0;
#define CHECK(ok, ...) do { if (!(ok)) { std::printf("  not ok: " __VA_ARGS__); std::printf("\n"); failures++; } } while (0)

// A click every second of true time, heard by a microphone that is off by `ppm`, reported with some jitter.
static void drift(double ppm, bool gap)
{
    constexpr int rate = 48000; constexpr int64_t start = 5000000000;
    SoundClock c(2, rate); c.begin(start + 400000000);
    std::mt19937 rng(3); std::normal_distribution<double> jitter(0, 0.0015);
    std::vector<float> out, piece;
    const double fast = rate * (1 + ppm * 1e-6);
    int64_t n = 0;
    while (double(n) / fast < 600) {      // ten minutes
        piece.clear();
        for (int i = 0; i < 480; i++) {
            const double t = double(n + i) / fast, near = t - std::round(t);
            const float v = std::fabs(near) < 0.5 / fast ? 1.f : 0.f;
            piece.push_back(v); piece.push_back(-v);
        }
        const double t = double(n) / fast;
        if (!gap || std::fmod(t, 97) > 0.73) c.add(piece.data(), 480, start + int64_t((t + jitter(rng)) * 1e9), out);
        n += 480;
    }
    double worst = 0, late = 0; int clicks = 0;
    for (size_t i = 0; i < out.size() / 2; i++) {
        if (out[i * 2] < 0.45f) continue;
        const double t = double(i) / rate + 0.4, off = t - std::round(t);
        clicks++; worst = std::max(worst, std::fabs(off)); if (t > 60) late = std::max(late, std::fabs(off));
        CHECK(out[i * 2] == -out[i * 2 + 1], "left and right mixed");
    }
    std::printf("clock %+.0f ppm%s: %d clicks, at most %.1f ms off\n", ppm, gap ? " with gaps" : "", clicks, worst * 1000);
    CHECK(clicks > 560 && worst < 0.012, "%d clicks, %.1f ms off", clicks, worst * 1000);
}

int main(int argc, char **argv)
{
    if (argc > 1 && !std::strcmp(argv[1], "slow")) {
        // A second at 120 a second lasts four, and none of its pictures is left out or shown twice.
        FilmSettings s; s.path = argv[2]; s.width = 320; s.height = 240; s.fps = 30; s.slow = 4; if (argc > 3) s.encoder = argv[3];
        Film f(s);
        for (int i = 0; i < 120; i++) { f.picture(9000000000 + i * int64_t(1000000000) / 120, QByteArray(320 * 240, char(20 + i)), QByteArray(320 * 120, char(128))); std::this_thread::sleep_for(std::chrono::milliseconds(20)); }
        const std::string wrong = f.finish();
        CHECK(wrong.empty() && !f.late() && std::fabs(f.seconds() - 4) < 0.05, "%s, %d late, %.2f seconds", wrong.c_str(), f.late(), f.seconds());
        return failures != 0;
    }
    drift(0, false); drift(200, false); drift(-300, false); drift(150, true);
    if (argc > 1) {
        // White for a tenth of a second and a click at 2 s, on a sensor that gives 27 pictures a second and skips some.
        // "phone": with the phone's own encoder, which keeps the times as they were.
        const bool phone = argc > 2 && !std::strcmp(argv[2], "phone");
        FilmSettings s; s.path = argv[1]; s.width = 320; s.height = 240; s.fps = 30; s.channels = 2; if (phone) { s.encoder = "phone"; s.shown = 90; }
        Film f(s);
        CHECK(phone == bool(f.phone()), "not the encoder that was asked for");
        const int64_t start = 7000000000, late = std::getenv("LATE") ? std::atoi(std::getenv("LATE")) * int64_t(1000000) : 0;
        QByteArray y(320 * 240, char(16)), white(320 * 240, char(235)), uv(320 * 120, char(128));
        int64_t heard = 0;
        const int pictures = argc > 3 ? std::atoi(argv[3]) : 27 * 5; const double length = pictures / 27.0;
        for (int i = 0; i < pictures; i++) {
            const double t = i / 27.0;
            std::this_thread::sleep_for(std::chrono::milliseconds(phone ? 37 : 8));      // four times as fast as it was, which x264 keeps up with
            if (i % 20 != 7) f.picture(start + int64_t(t * 1e9), t >= 2 && t < 2.1 ? white : y, uv);
            while (double(heard) / 48000 < t) {
                std::vector<float> p(480 * 2);
                for (int k = 0; k < 480; k++) { const double at = double(heard + k) / 48000; if (at >= 2 && at < 2.01) { p[size_t(k) * 2] = float(0.8 * std::sin(at * 6000)); } }
                f.sound(p.data(), 480, start + late + int64_t(double(heard) / 48000 * 1e9)); heard += 480;
            }
        }
        CHECK(f.heardAll() == (late > 0), "whether all was heard");
        f.late(double(late) * 1e-9);
        const std::string wrong = f.finish();
        if (std::getenv("STAND_IN_BREAK")) { std::printf("said: %s\n", wrong.c_str()); return wrong.find("went quiet") == std::string::npos; }
        CHECK(wrong.empty(), "%s", wrong.c_str());
        CHECK(std::fabs(f.seconds() - length) < 0.1, "%.2f seconds, not %.2f", f.seconds(), length);
        CHECK(f.late() == 0, "%d pictures came too fast", f.late());
    }
    if (!failures) std::printf("ok\n");
    return failures != 0;
}
