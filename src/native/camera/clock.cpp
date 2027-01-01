#include "clock.h"
#include <algorithm>
#include <cmath>

namespace rime {

void SoundClock::add(const float *samples, size_t frames, int64_t ns, std::vector<float> &out)
{
    if (!zero || !frames) return;
    const auto ch = static_cast<size_t>(channels);
    double at = double(ns - zero) * 1e-9 * rate;      // where its first sample belongs
    if (at + double(frames) <= 0) return;
    if (at < 0 && first) { const auto skip = size_t(-at); samples += skip * ch; frames -= skip; at = 0; }
    if (!frames) return;
    const double off = at - double(count);
    // A piece is missing, or the film began before the sound did.
    if (off > rate * 0.06 || (first && off > 0)) {
        const auto gap = size_t(off);
        out.insert(out.end(), gap * ch, 0.f); count += int64_t(gap); error = 0; part = 0;
        last.assign(ch, 0.f);
    } else if (off < -rate * 0.06) {
        // More than there was time for: what is too much is left out.
        const auto skip = std::min(size_t(-off), frames);
        samples += skip * ch; frames -= skip; error = 0; part = 0;
        if (!frames) return;
    } else {
        // Times of pieces jitter by themselves; only what stays is the clock.
        error += 0.02 * (off / rate - error);
    }
    first = false;
    if (last.size() != ch) last.assign(samples, samples + ch);
    // At most 1 in 2000 faster or slower: nobody hears that.
    const double step = 1 / (1 + std::clamp(error * 0.5, -0.0005, 0.0005));
    double p = part;      // place of the next sample to write, counted from `last`
    size_t made = 0;
    for (; p < double(frames); p += step, made++) {
        const auto i = size_t(p); const auto f = float(p - double(i));
        for (size_t c = 0; c < ch; c++) { const float a = i ? samples[(i - 1) * ch + c] : last[c], b = samples[i * ch + c]; out.push_back(a + f * (b - a)); }
    }
    part = p - double(frames);
    last.assign(samples + (frames - 1) * ch, samples + frames * ch);
    count += int64_t(made);
}

void SoundClock::fill(int64_t ns, std::vector<float> &out)
{
    if (!zero) return;
    const auto want = int64_t(double(ns - zero) * 1e-9 * rate);
    if (want > count) { out.insert(out.end(), size_t(want - count) * size_t(channels), 0.f); count = want; }
}

}
