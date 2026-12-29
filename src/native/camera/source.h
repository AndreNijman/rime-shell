// Where frames come from: the phone's sensors (source-v4l2.cpp), or pictures and
// a drawn scene that behave like one (source-fake.cpp), for tests and design.
#pragma once
#include "control.h"
#include <memory>
#include <string>
#include <utility>
#include <vector>

namespace rime {

// One camera, and everything the app needs to know about it.
struct LensInfo {
    std::string role;                 // main, wide, front
    std::string name;                 // for a person
    Lens lens;
    double zoom = 1;                  // its field of view against the main camera's
    int rotate = 0;                   // clockwise, for its picture to stand upright on the phone
    bool mirror = false;              // the live picture; what is saved is as others see it
    bool focuses = false, steadies = false;
    int nearest = 4095, farthest = 0; // the focus motor's ends
    std::array<float, 9> ccm{ 1, 0, 0, 0, 1, 0, 0, 0, 1 };
    std::vector<Illuminant> whites;
    Range range;
    double longestUs = 33000;         // with slower frames, for the dark
};

struct Raw {
    std::shared_ptr<const uint8_t> data;      // gives the buffer back to the sensor when nobody holds it
    RawView view;
    int64_t ns = 0;                   // CLOCK_MONOTONIC, the middle of the exposure
    uint32_t number = 0;
    Exposure taken;
    int focus = 0;
    explicit operator bool() const { return bool(data); }
};

class Source {
public:
    virtual ~Source() = default;
    virtual std::vector<LensInfo> lenses() = 0;
    // `across`: at least so many pixels along the sensor's long side, or 0 for what suits a phone's screen. Throws
    // std::runtime_error with words for a person.
    virtual void start(size_t lens, int across = 0) = 0;
    virtual void stop() = 0;
    virtual Raw next(int ms) = 0;     // empty when none came in time
    // Both hold from some frame on; Raw::taken says from which.
    virtual void expose(const Exposure &e) = 0;
    virtual void focus(int position) = 0;
    virtual void steady(bool) {}
    // No more pictures a second than this, until the next start; fewer come when the light needs longer. 0: all there are.
    virtual void pace(double) {}
    virtual size_t spare() const = 0;         // how many frames may be held while it runs
};

// Which of a sensor's sizes to run it in: the largest whose pixels are joined on the sensor already, as they are of a
// phone's screen or of a film. The full ones are slow, and warm. With `across`, the smallest that has so many.
size_t suited(const std::vector<std::pair<int, int>> &sizes, int across = 0);

std::unique_ptr<Source> makeV4l2Source();
// `what` is "scene", or a folder with a burst for each camera: main, wide, front.
std::unique_ptr<Source> makeFakeSource(const std::string &what);

}
