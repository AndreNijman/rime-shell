// A burst on disk: burst.json and one file of raw for each frame, packed 10 bit or 16 bit.
#include "photo.h"
#include "json.h"
#include <fstream>
#include <iterator>
#include <memory>
#include <mutex>
#include <stdexcept>
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>

namespace rime {

static int s_threads = 0;
int threads() { return s_threads > 0 ? s_threads : std::max(1u, std::thread::hardware_concurrency()); }
void setThreads(int n) { s_threads = n; }

void parallel(int n, const std::function<void(int, int)> &job, int piece)
{
    const int count = std::min(threads(), n);
    if (count <= 1) { if (n > 0) job(0, n); return; }
    // Small pieces: a phone's processors are not equally fast.
    if (piece <= 0) piece = std::max(1, n / (count * 8));
    std::atomic<int> next{ 0 };
    std::exception_ptr failed;
    std::mutex lock;
    const auto work = [&] {
        try {
            for (int a; (a = next.fetch_add(piece)) < n;) job(a, std::min(n, a + piece));
        } catch (...) {
            const std::lock_guard held(lock);
            failed = std::current_exception();
            next = n;
        }
    };
    std::vector<std::thread> crew;
    for (int i = 1; i < count; i++) crew.emplace_back(work);
    work();
    for (auto &t : crew) t.join();
    if (failed) std::rethrow_exception(failed);
}

[[noreturn]] static void bad(const std::string &what) { throw std::runtime_error(what); }

template <size_t N> static bool numbers(const Json &o, const char *name, std::array<float, N> &out)
{
    if (!o.has(name)) return false;
    const std::vector<Json> &a = o[name].list;
    if (a.size() != N) bad(std::string("the burst's ") + name + " has the wrong number of values");
    for (size_t i = 0; i < N; i++) {
        if (a[i].kind != Json::Kind::Number) bad(std::string("the burst's ") + name + " is not made of numbers");
        out[i] = float(a[i].number);
    }
    return true;
}

Burst readBurst(const std::string &dir)
{
    std::ifstream f(dir + "/burst.json", std::ios::binary);
    if (!f) bad("there is no burst in " + dir);
    const Json o = Json::read(std::string(std::istreambuf_iterator<char>(f), {}));
    if (o["version"].whole() != 1) bad("this burst is of a kind this program does not know");
    Burst b;
    b.dir = dir;
    b.width = o["width"].whole(); b.height = o["height"].whole(); b.stride = o["stride"].whole();
    const std::string format = o["format"].words();
    if (format != "raw10" && format != "raw16") bad("only packed 10 bit raw and 16 bit raw are understood");
    b.wide = format == "raw16";
    if (b.width < 64 || b.height < 64 || b.width > 16384 || b.height > 16384 || b.width % (b.wide ? 2 : 4) || b.height % 2 || b.stride < (b.wide ? b.width * 2 : b.width / 4 * 5) || b.stride > 65536)
        bad("the burst's size makes no sense");
    const std::string cfa = o["cfa"].words();
    if (cfa != "RGGB" && cfa != "BGGR" && cfa != "GRBG" && cfa != "GBRG") bad("the burst's colour order is unknown");
    for (size_t i = 0; i < 4; i++) b.cfa[i] = cfa[i] == 'R' ? 0 : cfa[i] == 'G' ? 1 : 2;
    b.white = float(o["white"].real(1023));
    if (!(b.white >= 15 && b.white <= 65535)) bad("the burst's white level makes no sense");
    numbers(o, "black", b.black);
    for (float v : b.black) if (v < 0 || v > b.white / 2) bad("the burst's black level makes no sense");
    numbers(o, "wb", b.wb);
    for (float v : b.wb) if (v < 0.1f || v > 16) bad("the burst's white balance makes no sense");
    numbers(o, "ccm", b.ccm);
    if (std::array<float, 2> n{}; numbers(o, "noise", n)) b.noise = { std::clamp(n[0], 0.f, 1.f), std::clamp(n[1], 0.f, 1.f) };
    if (o.has("shading")) {
        const Json &s = o["shading"];
        b.shading.w = s["width"].whole(); b.shading.h = s["height"].whole();
        const std::vector<Json> &g = s["gains"].list;
        if (b.shading.w < 2 || b.shading.h < 2 || b.shading.w > 256 || b.shading.h > 256 || g.size() != size_t(b.shading.w) * size_t(b.shading.h) * 4) bad("the burst's lens shading makes no sense");
        for (const Json &v : g) b.shading.gains.push_back(float(std::clamp(v.real(1), 0.5, 16.0)));
    }
    b.rotate = o["rotate"].whole();
    if (b.rotate != 0 && b.rotate != 90 && b.rotate != 180 && b.rotate != 270) bad("the burst's turn makes no sense");
    b.mirror = o["mirror"].yes();
    std::array<float, 4> crop{ 0, 0, 1, 1 }; numbers(o, "crop", crop);
    if (crop[0] < 0 || crop[1] < 0 || crop[2] < 0.02f || crop[3] < 0.02f || crop[0] + crop[2] > 1.001f || crop[1] + crop[3] > 1.001f) bad("the burst's crop makes no sense");
    for (size_t i = 0; i < 4; i++) b.crop[i] = double(crop[i]);
    const std::string mode = o["mode"].words("photo");
    b.mode = mode == "silk" ? Mode::Silk : mode == "trails" ? Mode::Trails : Mode::Photo;
    b.ev = float(std::clamp(o["ev"].real(), -4.0, 4.0));
    b.look = o["look"].words(); b.strength = float(std::clamp(o["strength"].real(1), 0.0, 1.0));
    const Json &l = o["lens"];
    b.lens = { l["make"].words(), l["model"].words(), l["focal"].real(), l["focal35"].real(), l["fnumber"].real(), l["base_iso"].real(50) };
    b.takenMs = int64_t(o["taken_ms"].real()); b.zoneMinutes = o["zone_minutes"].whole();
    for (const Json &e : o["frames"].list) {
        Frame fr;
        fr.file = e["file"].words();
        if (fr.file.empty() || fr.file.find('/') != std::string::npos) bad("a frame's file name makes no sense");
        fr.exposureUs = e["exposure_us"].real(); fr.gain = e["gain"].real(1);
        if (!(fr.exposureUs > 0) || !(fr.gain > 0)) bad("a frame says nothing about its exposure");
        b.frames.push_back(fr);
    }
    if (b.frames.empty()) bad("the burst has no frames");
    return b;
}

void readFrame(const Burst &b, Frame &f)
{
    const std::string path = b.dir + "/" + f.file;
    const int fd = ::open(path.c_str(), O_RDONLY | O_CLOEXEC);
    if (fd < 0) bad("the frame " + f.file + " is missing");
    struct stat about;
    const size_t size = size_t(b.stride) * size_t(b.height);
    const bool whole = ::fstat(fd, &about) == 0 && size_t(about.st_size) >= size;
    void *const at = whole ? ::mmap(nullptr, size, PROT_READ, MAP_PRIVATE, fd, 0) : MAP_FAILED;
    ::close(fd);
    if (!whole) bad("the frame " + f.file + " is cut short");
    if (at == MAP_FAILED) bad("the frame " + f.file + " can't be read");
    const auto gone = [size](void *p) { ::munmap(p, size); };
    const std::unique_ptr<void, decltype(gone)> held(at, gone);
    const uint8_t *data = static_cast<const uint8_t *>(at);
    f.raw = Plane<uint16_t>(b.width, b.height);
    parallel(b.height, [&](int from, int to) {
        for (int y = from; y < to; y++) {
            const uint8_t *s = data + size_t(y) * size_t(b.stride);
            uint16_t *d = f.raw.row(y);
            if (b.wide) { for (int x = 0; x < b.width; x++) d[x] = uint16_t(s[2 * x] | s[2 * x + 1] << 8); continue; }
            for (int x = 0; x < b.width; x += 4, s += 5) {
                const unsigned low = s[4];
                d[x] = uint16_t(s[0] << 2 | (low & 3));
                d[x + 1] = uint16_t(s[1] << 2 | (low >> 2 & 3));
                d[x + 2] = uint16_t(s[2] << 2 | (low >> 4 & 3));
                d[x + 3] = uint16_t(s[3] << 2 | (low >> 6 & 3));
            }
        }
    });
}

}
