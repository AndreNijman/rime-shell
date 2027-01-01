// The phone's sensors, through the media controller: a sensor, its receiver and a
// video node that writes packed 10 bit raw to memory. Everything after that is
// this app's, so there is no libcamera here; other apps get theirs from it.
//
// Nothing takes a request with its own settings: exposure and gain are written to
// the sensor and hold two frames later, so frames are labelled by number.
#include "source.h"
#include <cerrno>
#include <condition_variable>
#include <cstring>
#include <deque>
#include <fcntl.h>
#include <linux/media.h>
#include <linux/media-bus-format.h>
#include <linux/v4l2-subdev.h>
#include <linux/videodev2.h>
#include <map>
#include <mutex>
#include <optional>
#include <poll.h>
#include <stdexcept>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/sysmacros.h>
#include <unistd.h>
#include <utility>

namespace rime {
namespace {

[[noreturn]] void bad(const std::string &what) { throw std::runtime_error(what); }
int call(int fd, unsigned long what, void *arg)
{
    int r;
    do r = ::ioctl(fd, what, arg); while (r < 0 && errno == EINTR);
    return r;
}
struct Fd {
    int fd = -1;
    Fd() = default;
    explicit Fd(int f) : fd(f) {}
    Fd(Fd &&o) noexcept : fd(o.fd) { o.fd = -1; }
    Fd &operator=(Fd &&o) noexcept { if (this != &o) { close(); fd = o.fd; o.fd = -1; } return *this; }
    ~Fd() { close(); }
    void close() { if (fd >= 0) ::close(fd); fd = -1; }
};

struct Entity { uint32_t type; std::string name, node; };
std::string nodeOf(uint32_t major, uint32_t minor)
{
    char link[64], target[256];
    std::snprintf(link, sizeof link, "/sys/dev/char/%u:%u", major, minor);
    const ssize_t n = ::readlink(link, target, sizeof target - 1);
    if (n <= 0) return {};
    target[n] = 0;
    const char *slash = std::strrchr(target, '/');
    return slash ? std::string("/dev/") + (slash + 1) : std::string();
}

// A sensor this app knows. Sizes of the pictures come from the kernel.
struct Known {
    const char *sensor;               // the start of the entity's name
    int receiver;                     // which of the two that share a sensor: 0 for any
    LensInfo info;
    double (*gainOf)(int code);
};
double sony512(int code) { return 512.0 / (512 - std::min(code, 511)); }
double sony1024(int code) { return 1024.0 / (1024 - std::min(code, 1023)); }

// The Pixel 7a. Fields of view, focal lengths and openings are Google's published numbers. The colours are middle values of
// phone sensors until these have been measured (docs in tests/camera/README.md say how).
const std::array<float, 9> kColours{ 1.72f, -0.58f, -0.14f, -0.27f, 1.63f, -0.36f, 0.02f, -0.62f, 1.60f };
const std::vector<Known> kKnown = {
    { "imx787", 1, { "main", "Main", { "Google", "Pixel 7a", 5.51, 26, 1.89, 50 }, 1.0, 90, false, true, true, 4095, 0, kColours, {}, { 30, 33000, 16 }, 250000 }, sony1024 },
    { "imx712", 0, { "wide", "Ultrawide", { "Google", "Pixel 7a", 1.69, 12, 2.2, 50 }, 0.48, 90, false, false, false, 0, 0, kColours, {}, { 30, 33000, 16 }, 250000 }, sony512 },
    { "imx712", 4, { "front", "Front", { "Google", "Pixel 7a", 2.69, 20, 2.2, 50 }, 1.0, 270, true, false, false, 0, 0, kColours, {}, { 30, 33000, 16 }, 250000 }, sony512 },
};

class V4l2 final : public Source {
    struct Camera { size_t known; std::string sensor, receiver, video, motor; };
    struct Buffer { void *map = MAP_FAILED; size_t length = 0; };
    // What is still held after stop() keeps the memory: the pool goes with the last frame.
    struct Pool {
        Fd video;
        std::vector<Buffer> buffers;
        std::mutex lock;
        bool running = false;
        ~Pool() { for (Buffer &b : buffers) if (b.map != MAP_FAILED) ::munmap(b.map, b.length); }
        void queue(uint32_t i)
        {
            const std::lock_guard held(lock);
            if (!running) return;
            v4l2_buffer b{}; b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE; b.memory = V4L2_MEMORY_MMAP; b.index = i;
            call(video.fd, VIDIOC_QBUF, &b);
        }
    };
    std::vector<Camera> cameras;
    std::vector<LensInfo> infos;
    std::shared_ptr<Pool> pool;
    Fd sensor, motor;
    int width = 0, height = 0, stride = 0;
    std::array<int, 4> cfa{ 0, 1, 1, 2 };
    double lineUs = 9, readoutUs = 16000;
    bool first = true;
    int shortest = 0, blank = 0, longestBlank = 0, lowGain = 0, topGain = 0, blankNow = -1;
    double (*gainOf)(int) = sony512;
    std::vector<double> gains;
    // Settings by the frame they hold from.
    struct Set { uint32_t from; Exposure e; };
    std::deque<Set> sets;
    std::deque<std::pair<uint32_t, int>> moves;
    uint32_t seen = 0;
    static constexpr uint32_t kDelay = 2;
    static constexpr uint32_t kBuffers = 12, kQuick = 20;      // at 120 a second twelve are over in a tenth of a second

    void find()
    {
        cameras.clear(); infos.clear();
        for (int m = 0; m < 16; m++) {
            Fd media(::open(("/dev/media" + std::to_string(m)).c_str(), O_RDWR | O_CLOEXEC));
            if (media.fd < 0) continue;
            std::vector<Entity> all;
            for (uint32_t id = 0;;) {
                media_entity_desc e{}; e.id = id | MEDIA_ENT_ID_FLAG_NEXT;
                if (call(media.fd, MEDIA_IOC_ENUM_ENTITIES, &e) < 0) break;
                id = e.id;
                all.push_back({ e.type, e.name, nodeOf(e.dev.major, e.dev.minor) });
            }
            media_device_info info{};
            call(media.fd, MEDIA_IOC_DEVICE_INFO, &info);
            Camera c{ kKnown.size(), {}, {}, {}, {} };
            for (const Entity &e : all) {
                if (e.type == MEDIA_ENT_T_V4L2_SUBDEV_SENSOR) {
                    c.sensor = e.node;
                    for (size_t k = 0; k < kKnown.size(); k++) {
                        // Receivers stand 0x10000 apart, and the bus name says which one this is.
                        char at[24]; std::snprintf(at, sizeof at, "%x.csis", 0x1a440000 + kKnown[k].receiver * 0x10000);
                        // One driver runs both, and the kernels so far call it by its own name.
                        const bool ours = e.name.rfind(kKnown[k].sensor, 0) == 0 || e.name.rfind("imx386", 0) == 0;
                        if (ours && std::strstr(info.bus_info, at)) c.known = k;
                    }
                } else if (e.type == MEDIA_ENT_T_V4L2_SUBDEV_LENS) c.motor = e.node;
                else if (e.type == MEDIA_ENT_T_DEVNODE_V4L) c.video = e.node;
                else c.receiver = e.node;
            }
            if (c.known < kKnown.size() && !c.sensor.empty() && !c.video.empty()) cameras.push_back(c);
        }
        std::sort(cameras.begin(), cameras.end(), [](const Camera &a, const Camera &b) { return a.known < b.known; });
        for (const Camera &c : cameras) {
            LensInfo i = kKnown[c.known].info;
            i.focuses = i.focuses && !c.motor.empty();
            i.steadies = i.steadies && !c.motor.empty();
            infos.push_back(i);
        }
    }
    static std::optional<v4l2_queryctrl> query(int fd, uint32_t id)
    {
        v4l2_queryctrl q{}; q.id = id;
        if (fd < 0 || call(fd, VIDIOC_QUERYCTRL, &q) < 0) return {};
        return q;
    }
    static int64_t wide(int fd, uint32_t id)
    {
        v4l2_ext_control c{}; c.id = id;
        v4l2_ext_controls cs{}; cs.which = V4L2_CTRL_WHICH_CUR_VAL; cs.count = 1; cs.controls = &c;
        return call(fd, VIDIOC_G_EXT_CTRLS, &cs) < 0 ? 0 : c.value64;
    }
    static bool write(int fd, uint32_t id, int value)
    {
        v4l2_control c{ id, value };
        return fd >= 0 && call(fd, VIDIOC_S_CTRL, &c) == 0;
    }

public:
    ~V4l2() override { stop(); }
    std::vector<LensInfo> lenses() override { if (cameras.empty()) find(); return infos; }
    size_t spare() const override { return pool && pool->buffers.size() > 5 ? pool->buffers.size() - 5 : 0; }

    void start(size_t which, int across) override
    {
        stop();
        if (cameras.empty()) find();
        if (which >= cameras.size()) bad("This camera isn't there.");
        const Camera &c = cameras[which];
        auto p = std::make_shared<Pool>();
        sensor = Fd(::open(c.sensor.c_str(), O_RDWR | O_CLOEXEC));
        p->video = Fd(::open(c.video.c_str(), O_RDWR | O_CLOEXEC));
        motor = c.motor.empty() ? Fd() : Fd(::open(c.motor.c_str(), O_RDWR | O_CLOEXEC));
        if (sensor.fd < 0 || p->video.fd < 0) bad(errno == EBUSY ? "Another app is using the camera." : errno == EACCES ? "This app may not use the camera." : "The camera didn't open.");
        v4l2_subdev_format f{}; f.which = V4L2_SUBDEV_FORMAT_ACTIVE;
        if (call(sensor.fd, VIDIOC_SUBDEV_G_FMT, &f) < 0) bad("The camera says nothing about its picture.");
        // Whatever size it was left in, or starts in, is not asked about.
        std::vector<std::pair<int, int>> sizes;
        for (uint32_t i = 0; i < 32; i++) {
            v4l2_subdev_frame_size_enum s{}; s.index = i; s.code = f.format.code; s.which = V4L2_SUBDEV_FORMAT_ACTIVE;
            if (call(sensor.fd, VIDIOC_SUBDEV_ENUM_FRAME_SIZE, &s) < 0) break;
            sizes.push_back({ int(s.max_width), int(s.max_height) });
        }
        if (!sizes.empty()) { const auto &s = sizes[suited(sizes, across)]; f.format.width = uint32_t(s.first); f.format.height = uint32_t(s.second); }
        if (call(sensor.fd, VIDIOC_SUBDEV_S_FMT, &f) < 0) bad(errno == EBUSY ? "Another app is using the camera." : "The camera refused its own picture's size.");
        uint32_t pixels;
        switch (f.format.code) {
        case MEDIA_BUS_FMT_SRGGB10_1X10: pixels = V4L2_PIX_FMT_SRGGB10P; cfa = { 0, 1, 1, 2 }; break;
        case MEDIA_BUS_FMT_SGRBG10_1X10: pixels = V4L2_PIX_FMT_SGRBG10P; cfa = { 1, 0, 2, 1 }; break;
        case MEDIA_BUS_FMT_SGBRG10_1X10: pixels = V4L2_PIX_FMT_SGBRG10P; cfa = { 1, 2, 0, 1 }; break;
        case MEDIA_BUS_FMT_SBGGR10_1X10: pixels = V4L2_PIX_FMT_SBGGR10P; cfa = { 2, 1, 1, 0 }; break;
        default: bad("The camera sends pictures this app can't read.");
        }
        width = int(f.format.width); height = int(f.format.height);
        if (!c.receiver.empty()) {
            const Fd receiver(::open(c.receiver.c_str(), O_RDWR | O_CLOEXEC));
            f.pad = 0;
            if (receiver.fd >= 0 && (call(receiver.fd, VIDIOC_SUBDEV_S_FMT, &f) < 0 || int(f.format.width) != width || int(f.format.height) != height)) bad("The camera's receiver refused its picture.");
        }
        v4l2_format v{}; v.type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
        v.fmt.pix.width = uint32_t(width); v.fmt.pix.height = uint32_t(height); v.fmt.pix.pixelformat = pixels;
        if (call(p->video.fd, VIDIOC_S_FMT, &v) < 0 || int(v.fmt.pix.width) != width || int(v.fmt.pix.height) != height || v.fmt.pix.pixelformat != pixels)
            bad(errno == EBUSY ? "Another app is using the camera." : "The camera refused its own picture's size.");
        stride = int(v.fmt.pix.bytesperline);

        // How long a line takes says what the exposure's steps are.
        const int64_t rate = wide(sensor.fd, V4L2_CID_PIXEL_RATE);
        const auto hblank = query(sensor.fd, V4L2_CID_HBLANK), vblank = query(sensor.fd, V4L2_CID_VBLANK), gain = query(sensor.fd, V4L2_CID_ANALOGUE_GAIN);
        lineUs = rate > 0 && hblank ? double(width + hblank->default_value) * 1e6 / double(rate) : 9.0;
        if (lineUs < 1 || lineUs > 100) lineUs = 9;
        readoutUs = lineUs * height;
        blank = shortest = vblank ? vblank->minimum : 0; longestBlank = vblank ? vblank->maximum : 0; blankNow = -1;
        gainOf = kKnown[c.known].gainOf;
        lowGain = gain ? gain->minimum : 0; topGain = gain ? gain->maximum : 0;
        // Whether the main sensor's gain counts to 1024 or to 512 has not been measured: RIME_CAMERA_GAIN=512 is for the phone's test.
        if (const char *base = std::getenv("RIME_CAMERA_GAIN"); base && std::strcmp(base, "512") == 0) { gainOf = sony512; topGain = std::min(topGain, 480); }
        LensInfo &info = infos[which];
        info.longestUs = std::min(lineUs * (height + std::max(longestBlank, blank) - 16), 500000.0);
        // Thirty a second at the least by itself, however many there can be in good light.
        info.range = { lineUs * 4, std::min(33000.0, info.longestUs), gainOf(topGain), gainOf(lowGain) };

        v4l2_requestbuffers r{}; r.count = across == 1920 ? kQuick : kBuffers; r.type = V4L2_BUF_TYPE_VIDEO_CAPTURE; r.memory = V4L2_MEMORY_MMAP;
        // Memory the processor may keep in its caches, where the driver offers it: these frames are read, and not only shown.
#ifdef V4L2_MEMORY_FLAG_NON_COHERENT
        r.flags = V4L2_MEMORY_FLAG_NON_COHERENT;
#endif
        if (call(p->video.fd, VIDIOC_REQBUFS, &r) < 0 || r.count < 4) bad(errno == EBUSY ? "Another app is using the camera." : "There isn't enough memory for the camera.");
        for (uint32_t i = 0; i < r.count; i++) {
            v4l2_buffer b{}; b.type = r.type; b.memory = r.memory; b.index = i;
            if (call(p->video.fd, VIDIOC_QUERYBUF, &b) < 0 || b.length < size_t(stride) * size_t(height)) bad("The camera's memory is too small.");
            Buffer u; u.length = b.length;
            u.map = ::mmap(nullptr, b.length, PROT_READ, MAP_SHARED, p->video.fd, b.m.offset);
            if (u.map == MAP_FAILED) bad("The camera's memory can't be read.");
            p->buffers.push_back(u);
        }
        p->running = true;
        for (uint32_t i = 0; i < r.count; i++) p->queue(i);
        sets.clear(); moves.clear(); seen = 0; first = true;
        pool = p;
        expose({ 10000, 1 });
        sets.front().from = 0;
        int type = V4L2_BUF_TYPE_VIDEO_CAPTURE;
        if (call(p->video.fd, VIDIOC_STREAMON, &type) < 0) { const int e = errno; stop(); bad(e == EBUSY ? "Another app is using the camera." : "The camera didn't start."); }
    }

    void stop() override
    {
        if (pool) {
            const std::lock_guard held(pool->lock);
            if (pool->running) { int type = V4L2_BUF_TYPE_VIDEO_CAPTURE; call(pool->video.fd, VIDIOC_STREAMOFF, &type); }
            pool->running = false;
            // Given back now: a frame that is still mapped would keep the camera taken, for this app as well.
            v4l2_requestbuffers none{}; none.type = V4L2_BUF_TYPE_VIDEO_CAPTURE; none.memory = V4L2_MEMORY_MMAP;
            call(pool->video.fd, VIDIOC_REQBUFS, &none);
            pool->video.close();      // the mappings stay for whoever holds a frame
        }
        pool.reset(); sensor.close(); motor.close();
    }

    Raw next(int ms) override
    {
        if (!pool) return {};
        for (int tries = 0; tries < 4; tries++) {
            pollfd p{ pool->video.fd, POLLIN, 0 };
            if (::poll(&p, 1, ms) <= 0) return {};
            v4l2_buffer b{}; b.type = V4L2_BUF_TYPE_VIDEO_CAPTURE; b.memory = V4L2_MEMORY_MMAP;
            if (call(pool->video.fd, VIDIOC_DQBUF, &b) < 0) {
                if (errno == EAGAIN) continue;
                bad("The camera stopped.");
            }
            seen = b.sequence;
            // The Pixel 7a's receiver hands the first one back empty, and doesn't mark it.
            if (std::exchange(first, false) && b.index < pool->buffers.size()) { pool->queue(b.index); continue; }
            if (b.flags & V4L2_BUF_FLAG_ERROR || b.index >= pool->buffers.size()) { pool->queue(b.index); continue; }      // a torn frame
            while (sets.size() > 1 && sets[1].from <= b.sequence) sets.pop_front();
            while (moves.size() > 1 && moves[1].first <= b.sequence) moves.pop_front();
            Raw r;
            const auto held = pool; const uint32_t i = b.index;
            r.data = std::shared_ptr<const uint8_t>(static_cast<const uint8_t *>(pool->buffers[i].map), [held, i](const uint8_t *) { held->queue(i); });
            r.view = { r.data.get(), width, height, stride, cfa, 64, 1023 };
            r.number = b.sequence;
            r.taken = sets.front().e;
            r.focus = moves.empty() ? 0 : moves.front().second;
            // Stamped when its last line is in memory: the middle of the picture was taken before that.
            r.ns = int64_t(b.timestamp.tv_sec) * 1000000000 + int64_t(b.timestamp.tv_usec) * 1000 - int64_t((readoutUs / 2 + r.taken.us / 2) * 1000);
            return r;
        }
        return {};
    }

    void expose(const Exposure &want) override
    {
        if (sensor.fd < 0) return;
        const int lines = std::clamp(int(std::lround(want.us / lineUs)), 4, height + std::max(longestBlank, blank) - 16);
        const int room = std::max(blank, lines + 16 - height);
        int code = lowGain;
        while (code < topGain && gainOf(code + 1) <= want.gain * 1.0005) code++;
        const Exposure e{ lines * lineUs, gainOf(code) };
        if (!sets.empty() && std::fabs(sets.back().e.us - e.us) < 0.5 && sets.back().e.gain == e.gain) return;
        if (room != blankNow) { write(sensor.fd, V4L2_CID_VBLANK, room); blankNow = room; }
        write(sensor.fd, V4L2_CID_EXPOSURE, lines);
        write(sensor.fd, V4L2_CID_ANALOGUE_GAIN, code);
        sets.push_back({ seen + kDelay + 1, e });
    }
    void pace(double most) override
    {
        if (sensor.fd < 0) return;
        blank = shortest;
        if (most > 0) blank = std::clamp(int(std::ceil(1e6 / most / lineUs)) - height, shortest, std::max(longestBlank, shortest));
        // A longer exposure than that has its own.
        const int lines = sets.empty() ? 0 : int(std::lround(sets.back().e.us / lineUs)), room = std::max(blank, lines + 16 - height);
        if (room != blankNow) { write(sensor.fd, V4L2_CID_VBLANK, room); blankNow = room; }
    }
    void focus(int position) override
    {
        if (motor.fd < 0 || (!moves.empty() && moves.back().second == position)) return;
        write(motor.fd, V4L2_CID_FOCUS_ABSOLUTE, position);
        moves.push_back({ seen + 1, position });
    }
    void steady(bool on) override { write(motor.fd, V4L2_CID_IMAGE_STABILIZATION, on); }
};

}
std::unique_ptr<Source> makeV4l2Source() { return std::make_unique<V4l2>(); }
}
