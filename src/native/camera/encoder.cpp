#include "encoder.h"
#include <algorithm>
#include <cerrno>
#include <cstring>
#include <fcntl.h>
#include <linux/dma-buf.h>
#include <linux/dma-heap.h>
#include <linux/videodev2.h>
#include <poll.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <unistd.h>

namespace rime {

namespace {
constexpr uint32_t kIn = V4L2_BUF_TYPE_VIDEO_OUTPUT_MPLANE, kOut = V4L2_BUF_TYPE_VIDEO_CAPTURE_MPLANE;
constexpr int kPictures = 8, kPieces = 6;

int call(int fd, unsigned long what, void *arg)
{
    int r;
    do r = ::ioctl(fd, what, arg); while (r < 0 && errno == EINTR);
    return r;
}
// Settings are wishes: an encoder that lacks one still films.
void set(int fd, uint32_t id, int32_t value)
{
    v4l2_ext_control c{}; c.id = id; c.value = value;
    v4l2_ext_controls all{}; all.which = V4L2_CTRL_WHICH_CUR_VAL; all.count = 1; all.controls = &c;
    call(fd, VIDIOC_S_EXT_CTRLS, &all);
}
int find(uint32_t coded)
{
    for (int i = 0; i < 64; i++) {
        const int fd = ::open(("/dev/video" + std::to_string(i)).c_str(), O_RDWR | O_CLOEXEC | O_NONBLOCK);
        if (fd < 0) continue;
        v4l2_capability c{};
        if (!call(fd, VIDIOC_QUERYCAP, &c) && (c.device_caps & V4L2_CAP_VIDEO_M2M_MPLANE))
            for (uint32_t k = 0; k < 32; k++) {
                v4l2_fmtdesc d{}; d.index = k; d.type = kOut;
                if (call(fd, VIDIOC_ENUM_FMT, &d) < 0) break;
                if (d.pixelformat == coded) return fd;
            }
        ::close(fd);
    }
    return -1;
}
struct Buffer {
    v4l2_plane plane{}; v4l2_buffer b{};
    Buffer(uint32_t type, int i) { b.index = uint32_t(i); b.type = type; b.memory = type == kIn ? V4L2_MEMORY_DMABUF : V4L2_MEMORY_MMAP; b.field = V4L2_FIELD_NONE; b.length = 1; b.m.planes = &plane; }
};
}

std::unique_ptr<Encoder> Encoder::open(int width, int height, int fps, bool h264, Out out)
{
    std::unique_ptr<Encoder> e(new Encoder);
    e->out = std::move(out);
    if (!e->start(width, height, fps, h264)) return nullptr;
    e->thread = std::thread([p = e.get()] { p->run(); });
    return e;
}

bool Encoder::there()
{
    const int fd = find(V4L2_PIX_FMT_HEVC);
    if (fd >= 0) ::close(fd);
    return fd >= 0;
}

bool Encoder::start(int w, int h, int fps, bool h264)
{
    width = w; height = h;
    const uint32_t coded = h264 ? V4L2_PIX_FMT_H264 : V4L2_PIX_FMT_HEVC;
    device = find(coded);
    if (device < 0 || ::pipe2(wake, O_CLOEXEC | O_NONBLOCK)) return false;
    // The film's side first: the driver opens the encoder with it.
    v4l2_format f{}; f.type = kOut;
    f.fmt.pix_mp.pixelformat = coded; f.fmt.pix_mp.width = uint32_t(w); f.fmt.pix_mp.height = uint32_t(h); f.fmt.pix_mp.num_planes = 1;
    const bool big = w * h > 1920 * 1088, fast = fps > 30;
    f.fmt.pix_mp.plane_fmt[0].sizeimage = big ? 6u << 20 : 3u << 20;
    if (call(device, VIDIOC_S_FMT, &f) < 0) return false;
    f = {}; f.type = kIn;
    f.fmt.pix_mp.pixelformat = V4L2_PIX_FMT_NV12; f.fmt.pix_mp.width = uint32_t(w); f.fmt.pix_mp.height = uint32_t(h); f.fmt.pix_mp.num_planes = 1; f.fmt.pix_mp.field = V4L2_FIELD_NONE;
    f.fmt.pix_mp.colorspace = V4L2_COLORSPACE_REC709; f.fmt.pix_mp.quantization = V4L2_QUANTIZATION_LIM_RANGE;
    if (call(device, VIDIOC_S_FMT, &f) < 0) return false;
    const int stride = int(f.fmt.pix_mp.plane_fmt[0].bytesperline);
    const size_t size = f.fmt.pix_mp.plane_fmt[0].sizeimage, chroma = size_t(stride) * size_t(h);
    if (f.fmt.pix_mp.pixelformat != V4L2_PIX_FMT_NV12 || int(f.fmt.pix_mp.width) != w || int(f.fmt.pix_mp.height) != h || stride < w || size < chroma * 3 / 2) return false;
    v4l2_streamparm parm{}; parm.type = kIn; parm.parm.output.timeperframe = { 1, uint32_t(fps) };
    if (call(device, VIDIOC_S_PARM, &parm) < 0) return false;
    // HEVC's are the most its main tier allows at these levels.
    const int rate = 1000000 * (h264 ? (big ? 45 : 16) * (fast ? 3 : 2) / 2 : big ? 40 : fast ? 20 : 12);
    set(device, V4L2_CID_MPEG_VIDEO_FRAME_RC_ENABLE, 1); set(device, V4L2_CID_MPEG_VIDEO_BITRATE, rate); set(device, V4L2_CID_MPEG_VIDEO_GOP_SIZE, fps);
    // Pieces must come in the pictures' order: that is how they get their times back.
    set(device, V4L2_CID_MPEG_VIDEO_B_FRAMES, 0);
    set(device, V4L2_CID_MPEG_VIDEO_HEADER_MODE, V4L2_MPEG_VIDEO_HEADER_MODE_JOINED_WITH_1ST_FRAME);
    if (h264) {
        set(device, V4L2_CID_MPEG_VIDEO_H264_PROFILE, V4L2_MPEG_VIDEO_H264_PROFILE_HIGH);
        set(device, V4L2_CID_MPEG_VIDEO_H264_ENTROPY_MODE, V4L2_MPEG_VIDEO_H264_ENTROPY_MODE_CABAC);
        set(device, V4L2_CID_MPEG_VIDEO_H264_8X8_TRANSFORM, 1);
        set(device, V4L2_CID_MPEG_VIDEO_H264_LEVEL, big ? (fast ? V4L2_MPEG_VIDEO_H264_LEVEL_5_2 : V4L2_MPEG_VIDEO_H264_LEVEL_5_1) : fast ? V4L2_MPEG_VIDEO_H264_LEVEL_4_2 : V4L2_MPEG_VIDEO_H264_LEVEL_4_0);
    } else {
        set(device, V4L2_CID_MPEG_VIDEO_HEVC_LEVEL, big ? V4L2_MPEG_VIDEO_HEVC_LEVEL_5_1 : fast ? V4L2_MPEG_VIDEO_HEVC_LEVEL_4_1 : V4L2_MPEG_VIDEO_HEVC_LEVEL_4);
        set(device, V4L2_CID_MPEG_VIDEO_HEVC_LOOP_FILTER_MODE, V4L2_MPEG_VIDEO_HEVC_LOOP_FILTER_MODE_ENABLED);
    }
    v4l2_requestbuffers r{}; r.count = kPieces; r.type = kOut; r.memory = V4L2_MEMORY_MMAP;
    if (call(device, VIDIOC_REQBUFS, &r) < 0 || !r.count) return false;
    for (uint32_t i = 0; i < r.count; i++) {
        Buffer q(kOut, int(i));
        if (call(device, VIDIOC_QUERYBUF, &q.b) < 0) return false;
        void *at = ::mmap(nullptr, q.plane.length, PROT_READ, MAP_SHARED, device, off_t(q.plane.m.mem_offset));
        if (at == MAP_FAILED) return false;
        pieces.push_back({ at, q.plane.length });
        if (!film(int(i))) return false;
    }
    r = {}; r.count = kPictures; r.type = kIn; r.memory = V4L2_MEMORY_DMABUF;
    if (call(device, VIDIOC_REQBUFS, &r) < 0 || !r.count) return false;
    const int heap = ::open("/dev/dma_heap/system", O_RDWR | O_CLOEXEC);
    if (heap < 0) return false;
    for (uint32_t i = 0; i < r.count; i++) {
        dma_heap_allocation_data a{}; a.len = size; a.fd_flags = O_RDWR | O_CLOEXEC;
        if (call(heap, DMA_HEAP_IOCTL_ALLOC, &a) < 0) break;
        pictures.push_back({ int(a.fd), stride, chroma, size }); free.push_back(int(i));
    }
    ::close(heap);
    return pictures.size() == r.count;
}

Encoder::~Encoder()
{
    finish();
    // Closing the device stops it, and only then may its memory go.
    for (const Piece &p : pieces) ::munmap(p.at, p.room);
    if (device >= 0) ::close(device);
    for (const Picture &p : pictures) ::close(p.fd);
    for (const Given &g : given) if (g.fence >= 0) ::close(g.fence);
    for (int fd : wake) if (fd >= 0) ::close(fd);
}

int Encoder::take()
{
    const std::lock_guard held(lock);
    if (free.empty() || ending || broken) return -1;
    const int i = free.front(); free.erase(free.begin());
    return i;
}

void Encoder::give(int i, int64_t ns, int fence)
{
    {
        const std::lock_guard held(lock);
        if (ns >= 0 && !ending) { given.push_back({ i, ns, fence }); fence = -1; } else free.push_back(i);
    }
    if (fence >= 0) ::close(fence);
    const char c = 0; [[maybe_unused]] const auto n = ::write(wake[1], &c, 1);
}

void Encoder::fill(int i, const uint8_t *y, const uint8_t *uv)
{
    const Picture &p = pictures[size_t(i)];
    void *at = ::mmap(nullptr, p.size, PROT_READ | PROT_WRITE, MAP_SHARED, p.fd, 0);
    if (at == MAP_FAILED) return;
    dma_buf_sync s{ DMA_BUF_SYNC_START | DMA_BUF_SYNC_WRITE };
    call(p.fd, DMA_BUF_IOCTL_SYNC, &s);
    auto *to = static_cast<uint8_t *>(at);
    for (int line = 0; line < height; line++) std::memcpy(to + size_t(line) * size_t(p.stride), y + size_t(line) * size_t(width), size_t(width));
    for (int line = 0; line < height / 2; line++) std::memcpy(to + p.chroma + size_t(line) * size_t(p.stride), uv + size_t(line) * size_t(width), size_t(width));
    s.flags = DMA_BUF_SYNC_END | DMA_BUF_SYNC_WRITE;
    call(p.fd, DMA_BUF_IOCTL_SYNC, &s);
    ::munmap(at, p.size);
}

bool Encoder::film(int i)
{
    Buffer q(kOut, i);
    return call(device, VIDIOC_QBUF, &q.b) == 0;
}

bool Encoder::queue(int i, int64_t ns)
{
    const Picture &p = pictures[size_t(i)];
    Buffer q(kIn, i);
    q.plane.bytesused = q.plane.length = uint32_t(p.size); q.plane.m.fd = p.fd;
    const int64_t at = std::max<int64_t>(ns, 0);
    q.b.timestamp.tv_sec = at / 1000000000; q.b.timestamp.tv_usec = at % 1000000000 / 1000;
    if (call(device, VIDIOC_QBUF, &q.b) < 0) return false;
    times.push_back(ns);
    return true;
}

void Encoder::stop(const char *why) { if (!broken.exchange(true)) wrong = std::string("The phone's encoder ") + why + "."; }

void Encoder::run()
{
    bool rolling = false, told = false, last = false, unready = false;
    size_t queued = 0; int quiet = 0;
    while (!last && !broken) {
        // ── Pictures that are filled ────────────────────────────────────
        for (;;) {
            Given g; bool end; size_t spare = 0;
            {
                const std::lock_guard held(lock);
                end = ending && given.empty();
                if (!given.empty()) g = given.front(); else if (!end) { unready = false; break; }
                if (end && !rolling) spare = free.size();
                if (spare && queued + spare < pictures.size()) { unready = false; break; }      // one is still being filled
            }
            if (end) {
                if (told) break;
                if (!rolling) {
                    if (!queued) return;      // nothing was filmed
                    // It only starts with all its pictures there: the rest are made up, and left out of the film.
                    for (; spare; spare--) { int i; { const std::lock_guard held(lock); i = free.front(); free.erase(free.begin()); } if (!queue(i, -1)) { stop("refused a picture"); break; } queued++; }
                } else {
                    v4l2_encoder_cmd c{}; c.cmd = V4L2_ENC_CMD_STOP; told = true;
                    if (call(device, VIDIOC_ENCODER_CMD, &c) < 0) stop("can't be told to end");
                    break;
                }
            } else {
                pollfd f{ g.fence, POLLIN, 0 };
                if (g.fence >= 0 && ::poll(&f, 1, 0) == 0) { unready = true; break; }
                if (g.fence >= 0) ::close(g.fence);
                { const std::lock_guard held(lock); given.pop_front(); }
                if (!queue(g.index, g.ns)) { stop("refused a picture"); break; }
                queued++;
            }
            if (!rolling && queued == pictures.size()) {
                // Counted when the film's side starts, shared ones only once they are queued.
                int type = int(kOut), in = int(kIn);
                if (call(device, VIDIOC_STREAMON, &type) < 0 || call(device, VIDIOC_STREAMON, &in) < 0) { stop("didn't start"); break; }
                rolling = true;
            }
        }
        if (broken) break;

        // ── Until something happens ─────────────────────────────────────
        pollfd p[3] = { { wake[0], POLLIN, 0 }, { rolling ? device : -1, short(POLLIN | (times.empty() ? 0 : POLLOUT)), 0 }, { -1, POLLIN, 0 } };
        if (unready) { const std::lock_guard held(lock); p[2].fd = given.front().fence; }
        const int n = ::poll(p, 3, 500);
        if (n < 0 && errno != EINTR) { stop("can't be waited for"); break; }
        if (n == 0 && rolling && (!times.empty() || told)) { if (++quiet >= 6) stop("went quiet"); continue; }
        if (n > 0) quiet = 0;
        if (p[0].revents) { char c[64]; while (::read(wake[0], c, sizeof c) > 0) { } }
        if (!rolling) continue;

        // ── Pictures it is done with, and pieces of the film ────────────
        for (;;) {
            Buffer b(kIn, 0);
            if (call(device, VIDIOC_DQBUF, &b.b) < 0) { if (errno != EAGAIN && errno != EPIPE) stop("lost a picture"); break; }
            const std::lock_guard held(lock); free.push_back(int(b.b.index));
        }
        while (!last && !broken) {
            Buffer b(kOut, 0);
            if (call(device, VIDIOC_DQBUF, &b.b) < 0) { if (errno == EPIPE) last = true; else if (errno != EAGAIN) stop("lost a piece of the film"); break; }
            const size_t size = b.plane.bytesused;
            if (size && !times.empty()) {
                const int64_t ns = times.front(); times.pop_front();
                if (ns >= 0 && !(b.b.flags & V4L2_BUF_FLAG_ERROR) && b.b.index < pieces.size() && size <= pieces[b.b.index].room)
                    out(static_cast<const uint8_t *>(pieces[b.b.index].at), size, ns, b.b.flags & V4L2_BUF_FLAG_KEYFRAME);
            }
            if ((b.b.flags & V4L2_BUF_FLAG_LAST) || (!size && told)) { last = true; break; }
            if (!film(int(b.b.index))) stop("refused its own memory");
        }
    }
}

std::string Encoder::finish()
{
    { const std::lock_guard held(lock); ending = true; }
    if (wake[1] >= 0) { const char c = 0; [[maybe_unused]] const auto n = ::write(wake[1], &c, 1); }
    if (thread.joinable()) thread.join();
    return wrong;
}

}
