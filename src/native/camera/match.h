// How much later one microphone tells of a sound than another. Earbuds send what
// they hear over Bluetooth, and what they say about the time that takes is often
// wrong. The phone's own microphone hears the same moment, so the two are laid
// over each other until they fit.
#pragma once
#include "clock.h"
#include <array>
#include <cmath>
#include <complex>
#include <cstdint>
#include <optional>
#include <vector>

namespace rime {

class Match {
public:
    Match();
    // 0: the one whose delay is wanted. 1: the phone's own. Times as each says them.
    void add(int which, const float *samples, size_t frames, int channels, int64_t ns);
    // In seconds, once several looks in a row agree. It stays when it gets quiet, and follows when it changes.
    std::optional<double> late() const { return sure; }
    int looks() const { return looked; }
    void again();
private:
    static constexpr int kRate = 8000, kStep = 6, kSize = 1 << 15, kEvery = 8000;      // 4 s of sound at a time, once a second
    using Many = std::vector<std::complex<float>>;
    struct Ear {
        SoundClock clock{ 1, 48000 };
        std::vector<float> fresh, kept;     // 48 kHz not yet looked at, and 8 kHz
        size_t done = 0;
    };
    void look();
    static void turn(Many &v, bool back);
    std::array<Ear, 2> ears;
    int64_t zero = 0;
    Many together;                           // what was common to both, over the last looks
    int every() const { return sure ? 4 * kEvery : kEvery; }      // once it is known there is no hurry
    std::array<double, 5> found{ NAN, NAN, NAN, NAN, NAN }; int looked = 0, agreed = 0;
    std::optional<double> sure;
};

}
