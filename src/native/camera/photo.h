// The camera's picture maker: raw frames in, one photo out. Without Qt and without
// Linux's own, so that Android uses the same one. Only pack.cpp needs Qt.
//
// Values are linear light, 0 at the sensor's black and 1 where it is full, until
// finish() turns them into a picture.
#pragma once
#include <algorithm>
#include <array>
#include <atomic>
#include <cmath>
#include <cstdint>
#include <functional>
#include <string>
#include <string_view>
#include <thread>
#include <vector>

namespace rime {

template <class T> struct Plane {
    int w = 0, h = 0;
    std::vector<T> v;
    Plane() = default;
    Plane(int w, int h, T fill = T()) : w(w), h(h), v(size_t(w) * size_t(h), fill) {}
    T *row(int y) { return v.data() + size_t(y) * size_t(w); }
    const T *row(int y) const { return v.data() + size_t(y) * size_t(w); }
    T &at(int x, int y) { return row(y)[x]; }
    const T &at(int x, int y) const { return row(y)[x]; }
    const T &clamped(int x, int y) const { return row(std::clamp(y, 0, h - 1))[std::clamp(x, 0, w - 1)]; }
    bool empty() const { return v.empty(); }
    float bilinear(float x, float y) const
    {
        x = std::clamp(x, 0.f, float(w - 1)); y = std::clamp(y, 0.f, float(h - 1));
        const int x0 = int(x), y0 = int(y), x1 = std::min(x0 + 1, w - 1), y1 = std::min(y0 + 1, h - 1);
        const float fx = x - x0, fy = y - y0;
        const float a = at(x0, y0) + fx * (at(x1, y0) - at(x0, y0)), b = at(x0, y1) + fx * (at(x1, y1) - at(x0, y1));
        return a + fy * (b - a);
    }
};
using Image = Plane<float>;
using Rgb = std::array<Image, 3>;

int threads();
void setThreads(int n);
// Calls job(first, last) for pieces of 0..n on every thread.
int threads();
void parallel(int n, const std::function<void(int, int)> &job, int piece = 0);

struct Noise { float shot = 0, read = 0; float at(float v) const { return std::max(shot * std::max(v, 0.f) + read, 1e-9f); } };      // variance

struct Frame {
    std::string file;
    double exposureUs = 0, gain = 1;
    float scale = 1;                  // its light against the first frame's
    Plane<uint16_t> raw;
};

struct Shading { int w = 0, h = 0; std::vector<float> gains; };      // R, G, G, B gains, w x h of them, corner to corner

struct Lens { std::string make, model; double focal = 0, focal35 = 0, fnumber = 0; double baseIso = 50; };

enum class Mode { Photo, Silk, Trails };

struct Burst {
    std::string dir;
    int width = 0, height = 0, stride = 0; bool wide = false;      // wide: 16 bit a pixel, not packed 10
    std::array<int, 4> cfa{ 0, 1, 1, 2 };      // colour at (0,0) (1,0) (0,1) (1,1)
    std::array<float, 4> black{ 64, 64, 64, 64 };
    float white = 1023;
    std::array<float, 3> wb{ 1, 1, 1 };
    std::array<float, 9> ccm{ 1, 0, 0, 0, 1, 0, 0, 0, 1 };
    Noise noise;                      // all 0: measured from the burst
    Shading shading;
    int rotate = 0;                   // clockwise, to stand upright
    bool mirror = false;
    std::array<double, 4> crop{ 0, 0, 1, 1 };      // x, y, width, height of what is kept, as the sensor lies
    Mode mode = Mode::Photo;
    float ev = 0;                     // the finger's own brighter or darker
    std::string look; float strength = 1;
    Lens lens;
    int64_t takenMs = 0; int zoneMinutes = 0;
    std::vector<Frame> frames;

    int colour(int x, int y) const { return cfa[(y & 1) * 2 + (x & 1)]; }
};

// Throws std::runtime_error with words for a person.
Burst readBurst(const std::string &dir);
// `develop` of rime-photo, its words in `args`. What came of it, as JSON.
std::string develop(const std::vector<std::string> &args);
void readFrame(const Burst &b, Frame &f);

struct Flow { int step = 16; Image x, y; };      // in raw pixels, one every `step` raw pixels
struct Merged {
    Rgb rgb;
    Image frames;                     // how many frames' worth of light is in each quad
    Noise noise;
    int reference = 0;
    float used = 0;                   // the mean of `frames`
};
// Flow from the reference to another frame. Both are half size, brightness in square roots.
Flow align(const std::vector<Image> &ref, const std::vector<Image> &other);
std::vector<Image> pyramid(const Burst &b, const Frame &f);
Noise measureNoise(const Burst &b, const Frame &ref, const Frame &other, const Flow &flow);
Merged merge(Burst &b, float scale);
Rgb demosaic(const Burst &b, const Frame &f);

// ── Tone, the same in the live picture (camera-live.frag) ───────────────────
struct Tone {
    float gain = 1, lift = 1;      // for the bright parts, and for the dark ones on top of it
    float black = 0;               // what of the haze is taken away, encoded
};
// histogram: 256 bins of sqrt(brightness) after white balance.
Tone autoTone(const std::array<uint32_t, 256> &histogram, float ev);
inline float encode(float v) { return v <= 0.0031308f ? 12.92f * v : 1.055f * std::pow(v, 1 / 2.4f) - 0.055f; }
inline float decode(float v) { return v <= 0.04045f ? v / 12.92f : std::pow((v + 0.055f) / 1.055f, 2.4f); }
// Linear to linear: straight below the knee, and what is brighter than white rolls into it.
inline float shoulder(float v)
{
    constexpr float knee = 0.6f;
    return v <= knee ? v : knee + (1 - knee) * (1 - std::exp(-(v - knee) / (1 - knee)));
}
// A little contrast around the middle, on encoded values.
inline float contrast(float v) { return v + 0.95f * v * (1 - v) * (v - 0.41f); }
constexpr float kVivid = 1.16f;      // colour's strength around grey

// ── Looks ───────────────────────────────────────────────────────────────────
struct Cube {
    int n = 0;
    std::vector<float> rgb;           // red fastest, as in a .cube file
    std::array<float, 3> low{ 0, 0, 0 }, high{ 1, 1, 1 };
    void apply(float &r, float &g, float &b) const;
};
struct Look {
    std::string id, name;
    Cube cube;
    float grain = 0, halation = 0, fade = 0;
    std::vector<uint32_t> packed;     // the cube as the graphics card takes it, where somebody made it ahead
};
Cube readCube(std::string_view text);
Cube openCube(const std::string &path);
// Ready for finished pictures (log: it was made for a camera's flat ones), and no finer than makes a difference.
Cube tidy(const Cube &in, bool log);
std::string written(const Cube &c);      // as a .cube file
std::string packed(const Cube &c);       // the same, much smaller and read at once; readCube takes both
// The kinds looks are sorted by in the apps: a look can be of several, or of none.
enum Kind : uint32_t { kMono = 1, kWarm = 2, kCool = 4, kFaded = 8, kVividKind = 16, kMuted = 32 };
uint32_t kindsOf(const Cube &c);
std::vector<Look> builtinLooks();      // without their tables: findLook works one out
// A built-in look's id, a path to a .cube file, or "" for none.
Look findLook(const std::string &which);
// A .cube file, a folder or a .zip into the folder of looks; what came of it, as JSON.
std::string addLooks(const std::string &file, const std::string &into);

// ── The picture ─────────────────────────────────────────────────────────────
struct Picture { int w = 0, h = 0; std::vector<uint8_t> rgb; };
struct Finished {
    Picture picture;
    std::vector<uint16_t> deep;       // the same picture in 16 bits, where it was asked for
    // How much brighter than the picture each place was, for screens with light to spare: stops, 0 to `most`, a quarter as fine.
    int hw = 0, hh = 0; std::vector<uint8_t> brighter; float most = 0;
    Tone tone;
};
Finished finish(const Burst &b, Merged &m, const Look &look, bool deep = false, bool hdr = false);
// To at most `side` pixels each way.
Picture shrink(const Picture &p, int side);

struct Exif {
    Lens lens;
    double exposureUs = 0, iso = 0, zoom = 1, ev = 0, lift = 0;      // lift: stops the photo was made brighter by
    int64_t takenMs = 0; int zoneMinutes = 0;
    int w = 0, h = 0;
    bool night = false;
};
// By the file's ending: .jpg (with the brighter lights beside it, where there are any), .heic, .avif or .jxl.
void writePhoto(const std::string &path, const Finished &f, const Exif &e, int quality);
void writeJpeg(const std::string &path, const Finished &f, const Exif &e, int quality);
void writeHeif(const std::string &path, const Finished &f, const Exif &e, int quality, bool av1);
void writeJxl(const std::string &path, const Finished &f, const Exif &e, int quality);
std::vector<uint8_t> packJpeg(const Picture &p, int parts, int quality, const std::vector<std::vector<uint8_t>> &app1);
std::vector<uint8_t> exifOf(const Exif &e);
void writeWhole(const std::string &path, const std::vector<uint8_t> &bytes);
Picture readPhoto(const std::string &path);       // one of the kinds above that is no JPEG
// "jpg", and those of the others this was built with.
std::vector<std::string> formats();
std::string inJson(const std::string &s);      // as JSON
// All the light of the burst, before any tone or look, as a DNG other programs open.
// packLight() before finish(), which works on that light itself.
struct Packed { int w = 0, h = 0; float room = 1, used = 1; std::vector<std::vector<uint8_t>> tiles; };
Packed packLight(const Burst &b, const Merged &m);
void writeDng(const std::string &path, const Burst &b, const Packed &p, const Exif &e, const Picture &small);
// One frame as the sensor gave it, every colour behind its own filter.
void writeSensorDng(const std::string &path, const Burst &b, const Frame &f, const Exif &e, const Picture &small);

}
