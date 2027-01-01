// What the camera decides by itself while it runs: how much light to take, what
// is white, and where to focus. Only numbers in and numbers out, so all of it is
// tried without a camera (tests/camera-control-test.cpp).
#pragma once
#include "photo.h"
#include <optional>

namespace rime {

struct RawView {                      // packed 10 bit raw, as the receiver writes it
    const uint8_t *data = nullptr;
    int width = 0, height = 0, stride = 0;
    std::array<int, 4> cfa{ 0, 1, 1, 2 };
    float black = 64, white = 1023;
};
struct Box { float x = 0, y = 0, w = 1, h = 1; };      // parts of the picture, as the sensor lies

struct Measured {
    static constexpr int kW = 48, kH = 36;
    struct Cell { float r, g, b; };
    std::array<Cell, size_t(kW) * kH> cells{};
    float full = 0;                   // the share of the picture that is too bright for the sensor
    float detail = 0;                 // in the focus window, free of brightness and noise
    static constexpr int kLine = 384;
    std::array<float, kLine> columns{}, rows{};      // brightness along each side, for the steady picture
};
Measured measure(const RawView &v, const Box &focus);
// How much two frames taken alike differ by noise alone: its spread in the square root of the light, where it is about the
// same in the bright and in the dark. Movement hardly counts, as most of a picture has no edges.
float noise(const RawView &a, const RawView &b);

struct Range { double minUs = 30, maxUs = 33000, maxGain = 16, minGain = 1; };
struct Exposure { double us = 10000, gain = 1; double light() const { return us * gain; } };
// `mains` is the lamps' flicker in microseconds: 10000 where the mains run at 50 Hz.
Exposure divide(double light, const Range &r, double mains);

class Meter {
public:
    // One frame and what it was taken with; the light the next should have.
    double next(const Measured &m, const Exposure &taken, const std::optional<Box> &spot, float ev);
    bool settled() const { return steady >= 4; }
    void reset() { light = 0; steady = 0; moving = true; }
private:
    double light = 0;
    int steady = 0;
    bool moving = true;
};

struct Illuminant { float kelvin, r, b; };      // the gains that make this light white
class Whites {
public:
    explicit Whites(std::vector<Illuminant> line = {}) { setLine(std::move(line)); }
    void setLine(std::vector<Illuminant> l);
    std::array<float, 3> next(const Measured &m);
    std::array<float, 3> at(float kelvin) const;
    float kelvin() const { return now; }
    void reset() { started = false; }
private:
    std::vector<Illuminant> line;
    std::array<float, 3> gains{ 1.9f, 1, 1.7f };
    float now = 5000;
    bool started = false;
};

// Looks for the sharpest place of the lens by trying: across the whole range in
// strides, then twice closer around the best one. Afterwards it only watches.
class Focus {
public:
    Focus(int lowest = 0, int highest = 4095) : low(lowest), high(highest), place((lowest + highest) / 2) {}
    void search();                    // start looking
    void hold(int position) { state = State::Held; place = position; }
    void free() { if (state == State::Held) search(); }
    // One frame's detail; where the lens should go. A frame taken while the lens moves says nothing, so some are let pass.
    int next(float detail);
    bool searching() const { return state != State::Idle && state != State::Held; }
    bool found() const { return good; }
    int position() const { return place; }
private:
    enum class State { Idle, Coarse, Fine, Finest, Held } state = State::Coarse;
    int low, high, place, step = 0, wait = 0, start = 0;
    float best = 0, sharp = 0, least = 0, top = 0; int bestPlace = 0, calm = 0, changed = 0;
    bool good = false, first = true;
    std::vector<std::pair<int, float>> tried;
    void settle();
};

// How far the picture moved since the last one, from its rows and columns alone,
// and the path a steady hand would have taken.
class Steady {
public:
    struct Shift { float x = 0, y = 0; };      // parts of the picture
    Shift next(const Measured &m, float room);
    Shift place() const { return { px, py }; }      // where the picture has got to, all the movements together
    void reset() { have = false; sx = sy = px = py = 0; }
private:
    bool have = false;
    std::array<float, Measured::kLine> c{}, r{};
    float px = 0, py = 0, sx = 0, sy = 0;
};

}
