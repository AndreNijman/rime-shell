// The microphones, from PipeWire: which there are, how loud they are, and what
// they hear with the time it was heard. One with two channels stays two, one
// with a single channel is never made to look like more.
#pragma once
#include <array>
#include <atomic>
#include <cstdint>
#include <functional>
#include <memory>
#include <string>
#include <vector>

namespace rime {

struct Mic {
    std::string id;                   // node.name, the same after a restart
    std::string title;
    int channels = 0, rate = 0;       // 0: not known yet
    int rank = 0;                     // of those inside the phone the highest is its own
    bool outside = false;             // on a cable or over the air
    bool bluetooth = false, normal = false;      // normal: the one PipeWire would take
};

class Sound {
public:
    static constexpr int kRate = 48000;
    struct Piece {
        const float *samples; size_t frames; int channels; int64_t ns;
        bool own;                     // from the phone's own microphone
        bool beside;                  // from the one that only listens along
    };
    struct Told {
        std::function<void()> mics;                                                 // the list changed
        std::function<void(const Piece &)> heard;       // from PipeWire's own thread
        std::function<void(const std::string &)> failed;
    };
    explicit Sound(Told t);
    ~Sound();
    std::vector<Mic> mics() const;
    // "" for the usual one. Channels: what the microphone has, two at most.
    void listen(const std::string &id);
    void stop();
    // The phone's own microphone hears the same as the other one does, at a time that can be trusted. Nothing where the
    // phone's own is the one listened to, or there is none.
    void beside(bool on);
    std::string from() const;       // which one is listened to: Mic::id, "" for none
    bool listening() const;
    int channels() const;
    // Loudest since the last call, 0 to 1.
    std::array<float, 2> loudest();
private:
    struct Inside;
    std::unique_ptr<Inside> in;
};

}
