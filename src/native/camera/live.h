// The live picture's numbers, which the shaders (shaders/) and the small
// pictures of the looks both go by. They follow finish.cpp's, so that what is
// seen is what is saved.
#pragma once
#include "control.h"
#include <memory>

namespace rime {

struct Live {
    std::array<float, 3> wb{ 1, 1, 1 };
    std::array<float, 9> ccm{ 1, 0, 0, 0, 1, 0, 0, 0, 1 };
    Tone tone;
    Box crop;                         // what of the sensor is shown
    int rotate = 0; bool mirror = false;
    std::shared_ptr<const Look> look; float strength = 1;
    // Brightness round about, 48 x 36, for the tone of dark corners and bright skies.
    std::array<float, size_t(Measured::kW) * Measured::kH> around{};
};

// Colour of one cell or pixel after white balance and the sensor's matrix; still light.
std::array<float, 3> coloured(std::array<float, 3> sensor, const Live &l);
// The tone for a whole scene, and `around`. Goes there slowly from `before` where there is one.
void look(const Measured &m, float ev, Live &l, const Live *before);
// From light to what a screen shows.
std::array<float, 3> shown(const std::array<float, 3> &light, float around, const Live &l);
// From a place on the upright picture (0 to 1, right and down) to the sensor's. u' = a u + b v + c, v' = d u + e v + f
std::array<float, 6> placing(const Live &l);
// A small upright picture, RGBA, straight from the raw frame.
std::vector<uint32_t> small(const RawView &v, const Live &l, int w, int h);
// The cube as one picture: n tiles of n x n beside each other, blue from left to right. RGBA.
std::vector<uint32_t> atlas(const Cube &c);

}
