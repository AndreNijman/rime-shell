// The phone's own video encoder: finished pictures in memory it shares with the GPU go in, pieces of a film come out.
// A V4L2 memory to memory device; the order of its calls is the one s5p-mfc wants.
#pragma once
#include <atomic>
#include <condition_variable>
#include <cstdint>
#include <deque>
#include <functional>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

namespace rime {

class Encoder {
public:
    // `out` gets every picture's piece in order, on the encoder's own thread. HEVC, or H.264 when `h264`.
    using Out = std::function<void(const uint8_t *data, size_t size, int64_t ns, bool whole)>;
    // Nothing when there is no such encoder or it won't take this size.
    static std::unique_ptr<Encoder> open(int width, int height, int fps, bool h264, Out out);
    static bool there();              // whether this phone has one
    ~Encoder();
    // NV12 in one piece: brightness from the start, colour from `chroma` on, both `stride` bytes a line.
    struct Picture { int fd = -1; int stride = 0; size_t chroma = 0, size = 0; };
    int count() const { return int(pictures.size()); }
    const Picture &picture(int i) const { return pictures[size_t(i)]; }
    // A picture to fill, or -1 when it still has all of them. Give it back filled, or with ns < 0 when it isn't wanted.
    // `fence`: a file that can be read once the GPU has filled it, or -1. The encoder closes it.
    int take();
    void give(int i, int64_t ns, int fence = -1);
    void fill(int i, const uint8_t *y, const uint8_t *uv);      // by the processor, for GPUs that can't share
    // Waits for the last piece. "" or what went wrong.
    std::string finish();
    bool failed() const { return broken.load(); }
private:
    Encoder() = default;
    bool start(int width, int height, int fps, bool h264);
    bool queue(int i, int64_t ns);
    bool film(int i);
    void run();
    void stop(const char *why);
    int device = -1, wake[2] = { -1, -1 }, width = 0, height = 0;
    std::vector<Picture> pictures;
    struct Piece { void *at = nullptr; size_t room = 0; };
    std::vector<Piece> pieces;
    struct Given { int index; int64_t ns; int fence; };
    std::mutex lock; std::deque<Given> given; std::vector<int> free; bool ending = false;
    std::deque<int64_t> times;        // of the pictures it has; pieces come in the same order
    std::atomic<bool> broken{ false }; std::string wrong;
    Out out; std::thread thread;
};

}
