#include "match.h"
#include <algorithm>
#include <cmath>
#include <numbers>
#include <numeric>

namespace rime {

Match::Match() : together(size_t(kSize)) { }
void Match::again() { *this = Match(); }

void Match::turn(Many &v, bool back)
{
    const size_t n = v.size();
    for (size_t i = 1, j = 0; i < n; i++) { size_t bit = n >> 1; for (; j & bit; bit >>= 1) j ^= bit; j ^= bit; if (i < j) std::swap(v[i], v[j]); }
    // The factors once, for all sizes.
    static const std::vector<std::complex<float>> table = [] {
        std::vector<std::complex<float>> t(size_t(kSize) / 2);
        for (size_t i = 0; i < t.size(); i++) t[i] = std::polar(1.f, float(-2 * std::numbers::pi * double(i) / kSize));
        return t;
    }();
    for (size_t len = 2; len <= n; len <<= 1) {
        const size_t half = len / 2, step = size_t(kSize) / len;
        for (size_t at = 0; at < n; at += len) for (size_t k = 0; k < half; k++) {
            const auto w = back ? std::conj(table[k * step]) : table[k * step];
            const auto b = v[at + k + half], t = std::complex<float>(b.real() * w.real() - b.imag() * w.imag(), b.real() * w.imag() + b.imag() * w.real());
            v[at + k + half] = v[at + k] - t; v[at + k] += t;
        }
    }
}

void Match::add(int which, const float *samples, size_t frames, int channels, int64_t ns)
{
    if (!frames || channels < 1) return;
    if (!zero) { zero = ns; for (Ear &e : ears) e.clock.begin(ns); }
    Ear &e = ears[size_t(which)];
    std::vector<float> one(frames);
    for (size_t i = 0; i < frames; i++) { float s = 0; for (int c = 0; c < channels; c++) s += samples[i * size_t(channels) + size_t(c)]; one[i] = s; }
    // On one clock, whatever each does by itself.
    e.clock.add(one.data(), frames, ns, e.fresh);
    size_t i = 0;
    // Speech is below 4 kHz: an even weight over two steps keeps what is above it small enough.
    for (; i + 2 * size_t(kStep) <= e.fresh.size(); i += size_t(kStep)) {
        float s = 0;
        for (size_t k = 0; k < 2 * size_t(kStep); k++) s += e.fresh[i + k] * float(std::min(k + 1, 2 * size_t(kStep) - k));
        e.kept.push_back(s / 42);
    }
    e.fresh.erase(e.fresh.begin(), e.fresh.begin() + ptrdiff_t(i));
    const size_t ready = std::min(ears[0].kept.size(), ears[1].kept.size());
    if (ready >= size_t(kSize)) {
        look();
        for (Ear &x : ears) x.kept.erase(x.kept.begin(), x.kept.begin() + every());
    } else for (Ear &x : ears) if (x.kept.size() > size_t(kSize) * 3) return again();      // the other one is gone
}

void Match::look()
{
    // Both at once: one is the real part, the other the imaginary one.
    Many v(static_cast<size_t>(kSize));
    double loud[2] = { 0, 0 };
    for (size_t i = 0; i < v.size(); i++) {
        const float w = 0.5f - 0.5f * std::cos(2 * std::numbers::pi_v<float> * float(i) / kSize), a = ears[0].kept[i] * w, b = ears[1].kept[i] * w;
        v[i] = { a, b }; loud[0] += double(a) * a; loud[1] += double(b) * b;
    }
    // Nothing to go by. What is known stays.
    if (std::min(loud[0], loud[1]) / kSize < 1e-9) return;
    turn(v, false);
    looked++;
    const auto n = size_t(kSize);
    // 200 to 3400 Hz, what every microphone lets through, and every pitch counts nearly alike: a loud hum must not win.
    for (size_t k = 1; k < n / 2; k++) {
        std::complex<float> c = 0;
        if (const float hz = float(k) * kRate / kSize; hz >= 200 && hz <= 3400) {
            const auto a = (v[k] + std::conj(v[n - k])) * 0.5f, b = (v[k] - std::conj(v[n - k])) * std::complex<float>(0, -0.5f);
            c = a * std::conj(b);
            c /= std::pow(std::abs(a) * std::abs(b) + 1e-12f, 0.85f);
        }
        together[k] = together[k] * 0.75f + c; together[n - k] = std::conj(together[k]);
    }
    Many t = together;
    turn(t, true);
    // From 0.1 s early to 0.8 s late.
    constexpr int from = -kRate / 10, to = kRate * 8 / 10;
    const auto at = [&](int i) { return t[size_t((i + kSize) % kSize)].real(); };
    int best = from;
    for (int i = from; i <= to; i++) if (at(i) > at(best)) best = i;
    // How far it stands out of everything else.
    double sum = 0; int many = 0;
    for (int i = from; i <= to; i++) if (std::abs(i - best) > 40) { sum += double(at(i)) * double(at(i)); many++; }
    const double out = double(at(best)) / std::sqrt(sum / many + 1e-20);
    const float l = at(best - 1), m = at(best), r = at(best + 1), curve = l - 2 * m + r;
    const double here = out < 9 ? -1 : (best + (curve < 0 ? std::clamp(0.5 * double(l - r) / double(curve), -0.5, 0.5) : 0)) / kRate;
    std::rotate(found.begin(), found.end() - 1, found.end());
    found[0] = out < 9 ? NAN : here;
    // Three of the last five within 3 ms, this one among them.
    if (!std::isfinite(found[0])) return;
    double all = 0; agreed = 0;
    for (double f : found) if (looked && std::isfinite(f) && std::fabs(f - found[0]) < 0.003) { all += f; agreed++; }
    if (agreed >= 3) { const double now = all / agreed; sure = !sure || std::fabs(*sure - now) > 0.006 ? now : *sure + 0.2 * (now - *sure); }
}

}
