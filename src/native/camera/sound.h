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
    bool bluetooth = false, normal = false;      // normal: the one PipeWire would take
};

class Sound {
public:
    static constexpr int kRate = 48000;
    struct Told {
        std::function<void()> mics;                                                 // the list changed
        std::function<void(const float *, size_t frames, int64_t ns)> heard;        // from PipeWire's own thread
        std::function<void(const std::string &)> failed;
    };
    explicit Sound(Told t);
    ~Sound();
    std::vector<Mic> mics() const;
    // "" for the usual one. Channels: what the microphone has, two at most.
    void listen(const std::string &id);
    void stop();
    bool listening() const;
    int channels() const;
    // Loudest since the last call, 0 to 1.
    std::array<float, 2> loudest();
private:
    struct Inside;
    std::unique_ptr<Inside> in;
};

}
