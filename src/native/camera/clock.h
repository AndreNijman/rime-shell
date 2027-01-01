#pragma once
#include <cstddef>
#include <cstdint>
#include <vector>

namespace rime {

// Puts sound on the pictures' clock. A microphone's clock runs a little fast or slow, one over Bluetooth loses pieces, and
// neither may move the sound away from the pictures: small differences are stretched away, gaps become silence.
class SoundClock {
public:
    SoundClock(int channels, int rate) : channels(channels), rate(rate) {}
    // Time of the film's first picture. Nothing comes out before it is known.
    void begin(int64_t ns) { zero = ns; }
    bool began() const { return zero != 0; }
    // Sound whose first sample was heard at `ns`. What belongs in the film is added to `out`.
    void add(const float *samples, size_t frames, int64_t ns, std::vector<float> &out);
    // Silence up to `ns`, for the end.
    void fill(int64_t ns, std::vector<float> &out);
    int64_t written() const { return count; }
    double off() const { return error; }      // seconds, smoothed
private:
    int channels, rate;
    int64_t zero = 0, count = 0;
    double error = 0, part = 0;
    bool first = true;
    std::vector<float> last;
};

}
