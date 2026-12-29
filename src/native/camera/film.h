// A film being made: pictures with their times and sound with its times go in,
// and an even number of frames a second with sound that fits them comes out, to
// an ffmpeg of its own that writes the file. With the phone's own encoder the
// pictures keep their true times instead, and ffmpeg only puts the file together.
#pragma once
#include "encoder.h"
#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <sys/types.h>
#include <thread>
#include <vector>
#include <QByteArray>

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

struct FilmSettings {
    std::string path;
    int width = 1080, height = 1920, fps = 30, turn = 0;      // turn: clockwise, more than the live picture's own
    int shown = 0;                    // clockwise, what a player still has to turn it by
    int channels = 0;                 // 0: no sound
    int soundRate = 48000;
    int every = 1;                    // time lapse: one picture in so many
    int slow = 1;                     // so many times slower than it was, without sound
    int quality = 20;
    std::string ffmpeg = "ffmpeg", encoder;      // encoder: "" for x264, "phone" for the phone's own where there is one
};

class Film {
public:
    explicit Film(FilmSettings s);    // throws std::runtime_error
    ~Film();
    int width() const { return s.width; }
    int height() const { return s.height; }
    int turn() const { return s.turn; }
    const FilmSettings &settings() const { return s; }
    void picture(int64_t ns, const QByteArray &y, const QByteArray &uv);
    // With the phone's encoder a picture can be drawn where the encoder reads it, and is never copied. take() says where,
    // or -1 when this one isn't wanted; give() hands it over, with a fence that tells when it is drawn.
    const Encoder *phone() const { return own.get(); }
    int take(int64_t ns);
    void give(int i, int64_t ns, int fence);
    void sound(const float *samples, size_t frames, int64_t ns);
    // All of its sound turned out to come this many seconds late: put right once the film is closed. Before finish().
    void late(double seconds) { behind = seconds; }
    // Microphones tell of a moment after it was. Whether the sound of the last picture has been told too.
    bool heardAll();
    // Writes what is still waiting and closes the file. Returns "" or what went wrong. Takes a moment: not on the GUI's thread.
    std::string finish();
    double seconds() const { return own && s.every <= 1 ? double(length.load()) * 1e-9 : double(pictures.load()) / s.fps; }
    int late() const { return dropped.load(); }      // pictures the encoder had no time for
    bool failed() const { return broken.load() || (own && own->failed()); }
private:
    struct Item { std::shared_ptr<const std::pair<QByteArray, QByteArray>> picture; int times; };
    bool begin(int64_t &ns);
    int64_t end() const;
    void moveSound();
    void piece(const uint8_t *data, size_t size, int64_t ns, bool whole);
    void writePictures();
    void writeSound();
    FilmSettings s;
    pid_t child = -1;
    int videoPipe = -1, soundPipe = -1, errorPipe = -1;
    std::mutex lock; std::condition_variable wake;
    std::deque<Item> waiting; std::deque<std::string> pieces; std::deque<std::vector<float>> heard;
    SoundClock clock;
    struct Early { std::vector<float> samples; int64_t ns; };
    std::deque<Early> early;          // heard before the first picture had come: some of it belongs beside it
    int64_t zero = 0, lastSlot = -1, slot = 0, lastNs = 0; int seen = 0; unsigned counters[3] = {};
    bool ending = false, finished = false;
    std::atomic<int64_t> pictures{ 0 }, length{ 0 }; std::atomic<int> dropped{ 0 }; std::atomic<bool> broken{ false };
    std::string errors;
    double behind = 0;
    std::thread videoThread, soundThread, errorThread;
    std::unique_ptr<Encoder> own;
};

}
