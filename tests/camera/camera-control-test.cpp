// What the camera decides by itself, tried on the drawn scene: does the light
// settle, is white white, does the lens stop at the sharpest place, and does the
// shake come out. Exits with 1 at the first thing that is wrong.
#include "../../src/native/camera/source.h"
#include <cstdio>
#include <cstdlib>
#include <random>
using namespace rime;

static int failures = 0;
#define CHECK(ok, ...) do { if (!(ok)) { std::printf("  not ok: " __VA_ARGS__); std::printf("\n"); failures++; } } while (0)

int main()
{
    ::setenv("RIME_CAMERA_FAKE_FPS", "60", 1);
    auto cam = makeFakeSource("scene");
    const auto lenses = cam->lenses();
    CHECK(lenses.size() == 3, "three cameras, not %zu", lenses.size());

    // From far too dark and from far too bright.
    for (const Exposure start : { Exposure{ 60, 1 }, Exposure{ 33000, 16 } }) {
        cam->start(1); cam->expose(start);
        Meter meter; Whites whites(lenses[1].whites);
        int settled = -1; double last = 0, wobble = 0; std::array<float, 3> wb{};
        for (int i = 0; i < 90; i++) {
            const Raw r = cam->next(200);
            if (!r) continue;
            const Measured m = measure(r.view, { 0.4f, 0.4f, 0.2f, 0.2f });
            wb = whites.next(m);
            const double light = meter.next(m, r.taken, {}, 0);
            cam->expose(divide(light, lenses[1].range, 10000));
            if (settled < 0 && i > 3 && meter.settled()) settled = i;
            if (i > 60) wobble = std::max(wobble, std::fabs(std::log2(light / last)));
            last = light;
            if (std::getenv("TRACE")) std::printf("%d taken %.0f want %.0f full %.3f\n", i, r.taken.light(), light, double(m.full));
        }
        std::printf("light from %.0f: settled after %d frames, moves %.3f stops at rest, ends at %.0f; white %.2f %.2f\n", start.light(), settled, wobble, last, double(wb[0]), double(wb[2]));
        CHECK(settled > 0 && settled < 30, "the light took %d frames", settled);
        CHECK(wobble < 0.1, "the light never rests (%.3f)", wobble);
        CHECK(std::fabs(wb[0] / 1.95f - 1) < 0.25f && std::fabs(wb[2] / 1.75f - 1) < 0.25f, "white balance %.2f %.2f, not 1.95 1.75", double(wb[0]), double(wb[2]));
    }

    // Focus: the scene is sharp at 1800.
    cam->start(0);
    Focus focus(0, 4095); Meter meter;
    int frames = 0, moved = 0, before = -1;
    for (; frames < 200; frames++) {
        const Raw r = cam->next(200);
        if (!r) continue;
        const Measured m = measure(r.view, { 0.35f, 0.35f, 0.3f, 0.3f });
        cam->expose(divide(meter.next(m, r.taken, {}, 0), lenses[0].range, 10000));
        if (!meter.settled() && frames < 25) continue;
        const int p = focus.next(m.detail);
        if (p != before) cam->focus(p);
        before = p;
        if (!focus.searching() && focus.found()) break;
    }
    std::printf("focus: at %d after %d frames\n", focus.position(), frames);
    CHECK(focus.found() && std::abs(focus.position() - 1800) < 100, "focus stopped at %d, not 1800", focus.position());
    for (int i = 0; i < 60; i++) { const Raw r = cam->next(200); if (r && focus.next(measure(r.view, { 0.35f, 0.35f, 0.3f, 0.3f }).detail) != focus.position()) moved++; }
    CHECK(!focus.searching() && moved == 0, "focus hunts though nothing changed");

    // A fast lens, which is sharp in a narrow place only: wherever that is, and with noise in what is seen.
    {
        std::mt19937 rng(5); std::normal_distribution<float> any;
        double worst = 0, sum = 0; int most = 0, n = 0;
        for (int best = 250; best < 3900; best += 73, n++) {
            Focus f(0, 4095); int lens = 2047, count = 0;
            for (; count < 120 && (count < 2 || f.searching()); count++) { const float d = float(lens - best) / 110; lens = f.next(0.02f * (0.12f + 1 / (1 + d * d)) * (1 + 0.02f * any(rng))); }
            const double off = std::abs(f.position() - best); worst = std::max(worst, off); sum += off; most = std::max(most, count);
            CHECK(f.found(), "no focus at %d", best);
        }
        std::printf("a narrow focus: %.0f off on average, %.0f at most, in %d frames at most\n", sum / n, worst, most);
        CHECK(worst < 30, "the lens stops %.0f beside the sharpest place", worst);
    }

    // Exposure, taken apart: lamps, limits, and the whole of the light.
    for (double light = 50; light < 500000; light *= 1.3) {
        const Exposure e = divide(light, {}, 10000);
        CHECK(std::fabs(e.light() / light - 1) < 0.02, "%.0f became %.0f", light, e.light());
        CHECK(light < 10000 || std::fabs(std::remainder(e.us, 10000)) < 1 || e.us >= 32999 || e.gain >= 15.9, "%.0f us would show the lamps", e.us);
        CHECK(e.us <= 33000.1 && e.gain <= 16.001, "past the limits: %.0f us, %.1f", e.us, e.gain);
    }

    // A sensor that can't go below a gain of 1.29, and can't go far.
    for (double light = 50; light < 62000; light *= 1.3) {
        const Exposure e = divide(light, { 30, 33000, 1.88, 1.29 }, 10000);
        CHECK(std::fabs(e.light() / light - 1) < 0.02 && e.gain > 1.289 && e.gain < 1.881, "%.0f became %.0f at a gain of %.2f", light, e.light(), e.gain);
    }

    // The size a sensor is run in, by the Pixel 7a's lists: never the one it starts in only because it does.
    using Sizes = std::vector<std::pair<int, int>>;
    CHECK(suited(Sizes{ { 4624, 3472 }, { 4624, 2608 }, { 3840, 2160 }, { 2312, 1736 }, { 2312, 1304 }, { 1920, 1080 } }) == 3, "the main camera's size");
    CHECK(suited(Sizes{ { 4208, 3072 }, { 3840, 2160 }, { 2104, 1536 }, { 1920, 1080 } }) == 2, "the others' size");
    CHECK(suited(Sizes{ { 4624, 3472 }, { 3840, 2160 } }) == 1, "the smallest of the large ones");
    CHECK(suited(Sizes{ { 4624, 3472 }, { 4624, 2608 }, { 3840, 2160 }, { 2312, 1736 }, { 2312, 1304 }, { 1920, 1080 } }, 3840) == 2, "a film of 4K");
    CHECK(suited(Sizes{ { 2312, 1736 }, { 1920, 1080 } }, 3840) == 0, "a camera without 4K");

    // Steadiness: what is left of a shake that is known.
    cam->start(1);
    Steady steady; double shake = 0, left = 0; std::vector<std::array<double, 4>> path;
    for (int i = 0; i < 120; i++) {
        const Raw r = cam->next(200);
        if (!r) continue;
        const Steady::Shift s = steady.next(measure(r.view, {}), 0.04f);
        // The scene moves against the hand (source-fake.cpp).
        const double sec = r.number / 60.0, hx = -(5 * std::sin(sec * 1.7) + 1.3 * std::sin(sec * 9.1)) / 526, hy = -(4 * std::sin(sec * 1.3 + 1) + 1.1 * std::sin(sec * 8.3)) / 384;
        if (std::getenv("TRACE") && i < 60) std::printf("%d hand %.5f %.5f shift %.5f %.5f\n", i, hx, hy, double(s.x), double(s.y));
        path.push_back({ hx, hy, hx - s.x, hy - s.y });
    }
    // How suddenly it moves, which is what the eye minds: a slow drift is the hand's own aim.
    for (size_t i = 12; i < path.size(); i++) for (size_t k = 0; k < 4; k++) (k < 2 ? shake : left) += std::fabs(path[i][k] - 2 * path[i - 3][k] + path[i - 6][k]);
    std::printf("steady: %.0f%% of the shake is left\n", 100 * left / shake);
    CHECK(left < 0.6 * shake, "the picture is not steadier: %.2f", left / shake);

    // The same in the dark, where noise must not be taken for a hand, and must itself be known.
    ::setenv("RIME_CAMERA_FAKE_DARK", "60", 1);
    const auto dim = makeFakeSource("scene");
    dim->start(1); dim->expose({ 16000, 32 });
    Steady dark; Raw last; Steady::Shift was; double off = 0, went = 0, spread = 0; int n = 0;
    while (n < 60) {
        const Raw r = dim->next(200);
        if (!r || r.number < 6) continue;
        dark.next(measure(r.view, {}), 0.04f);
        const Steady::Shift at = dark.place();
        if (last) {
            const auto hand = [](double sec) { return -(5 * std::sin(sec * 1.7) + 1.3 * std::sin(sec * 9.1)) / 526; };
            const double real = hand(r.number / 60.0) - hand(last.number / 60.0);
            off += std::pow(double(at.x - was.x) - real, 2); went += real * real; spread += double(noise(last.view, r.view)); n++;
        }
        last = r; was = at;
    }
    std::printf("dark: movement is out by %.0f%%, noise %.3f\n", 100 * std::sqrt(off / went), spread / n);
    CHECK(off < 0.25 * went, "noise is taken for movement: %.2f", std::sqrt(off / went));
    // A shot noise of 2.2e-4 times the gain is half its root in the square root of the light.
    const double expected = 0.5 * std::sqrt(2.2e-4 * 32);
    CHECK(std::fabs(spread / n / expected - 1) < 0.35, "the noise is %.3f, and was measured as %.3f", expected, spread / n);
    if (!failures) std::printf("ok\n");
    return failures != 0;
}
