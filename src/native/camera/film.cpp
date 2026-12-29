#include "film.h"
#include <algorithm>
#include <cerrno>
#include <cmath>
#include <csignal>
#include <cstring>
#include <fcntl.h>
#include <spawn.h>
#include <stdexcept>
#include <sys/wait.h>
#include <unistd.h>

extern char **environ;

namespace rime {

void SoundClock::add(const float *samples, size_t frames, int64_t ns, std::vector<float> &out)
{
    if (!zero || !frames) return;
    const auto ch = static_cast<size_t>(channels);
    double at = double(ns - zero) * 1e-9 * rate;      // where its first sample belongs
    if (at + double(frames) <= 0) return;
    if (at < 0 && first) { const auto skip = size_t(-at); samples += skip * ch; frames -= skip; at = 0; }
    if (!frames) return;
    const double off = at - double(count);
    // A piece is missing, or the film began before the sound did.
    if (off > rate * 0.06 || (first && off > 0)) {
        const auto gap = size_t(off);
        out.insert(out.end(), gap * ch, 0.f); count += int64_t(gap); error = 0; part = 0;
        last.assign(ch, 0.f);
    } else if (off < -rate * 0.06) {
        // More than there was time for: what is too much is left out.
        const auto skip = std::min(size_t(-off), frames);
        samples += skip * ch; frames -= skip; error = 0; part = 0;
        if (!frames) return;
    } else {
        // Times of pieces jitter by themselves; only what stays is the clock.
        error += 0.02 * (off / rate - error);
    }
    first = false;
    if (last.size() != ch) last.assign(samples, samples + ch);
    // At most 1 in 2000 faster or slower: nobody hears that.
    const double step = 1 / (1 + std::clamp(error * 0.5, -0.0005, 0.0005));
    double p = part;      // place of the next sample to write, counted from `last`
    size_t made = 0;
    for (; p < double(frames); p += step, made++) {
        const auto i = size_t(p); const auto f = float(p - double(i));
        for (size_t c = 0; c < ch; c++) { const float a = i ? samples[(i - 1) * ch + c] : last[c], b = samples[i * ch + c]; out.push_back(a + f * (b - a)); }
    }
    part = p - double(frames);
    last.assign(samples + (frames - 1) * ch, samples + frames * ch);
    count += int64_t(made);
}

void SoundClock::fill(int64_t ns, std::vector<float> &out)
{
    if (!zero) return;
    const auto want = int64_t(double(ns - zero) * 1e-9 * rate);
    if (want > count) { out.insert(out.end(), size_t(want - count) * size_t(channels), 0.f); count = want; }
}

static bool writeAll(int fd, const void *data, size_t size)
{
    const char *p = static_cast<const char *>(data);
    while (size) {
        const ssize_t n = ::write(fd, p, size);
        if (n < 0) { if (errno == EINTR) continue; return false; }
        p += n; size -= size_t(n);
    }
    return true;
}

// ── The film's pieces with their times, as an MPEG transport stream: the simplest thing that carries both ─────────────
namespace {
constexpr int kTable = 0x1000, kVideo = 0x100;
uint32_t crc(const std::string &s, size_t from)
{
    uint32_t c = 0xffffffff;
    for (size_t i = from; i < s.size(); i++) { c ^= uint32_t(uint8_t(s[i])) << 24; for (int b = 0; b < 8; b++) c = c << 1 ^ (c & 0x80000000u ? 0x04c11db7u : 0u); }
    return c;
}
std::string bytes(std::initializer_list<int> l) { std::string s; for (int v : l) s.push_back(char(v)); return s; }
void packets(std::string &out, int pid, unsigned &counter, const std::string &head, const uint8_t *data, size_t size, int64_t clock, bool whole)
{
    const size_t all = head.size() + size; size_t at = 0;
    while (at < all) {
        const bool first = !at;
        std::string adapt;
        if (first && clock >= 0) adapt = bytes({ 0x10 | (whole ? 0x40 : 0), int(clock >> 25 & 255), int(clock >> 17 & 255), int(clock >> 9 & 255), int(clock >> 1 & 255), int((clock & 1) << 7 | 0x7e), 0 });
        const size_t room = 184 - (adapt.empty() ? 0 : adapt.size() + 1), n = std::min(room, all - at);
        bool extra = !adapt.empty();
        if (n < room) {      // what is left over is filled up in front
            if (!extra) { extra = true; if (n < 183) { adapt.push_back(0); adapt.append(182 - n, '\xff'); } }
            else adapt.append(room - n, '\xff');
        }
        out += bytes({ 0x47, (first ? 0x40 : 0) | pid >> 8, pid & 255, (extra ? 0x30 : 0x10) | int(counter++ & 15) });
        if (extra) { out.push_back(char(adapt.size())); out += adapt; }
        for (size_t left = n; left;) {
            const size_t take = at < head.size() ? std::min(left, head.size() - at) : left;
            if (at < head.size()) out.append(head, at, take); else out.append(reinterpret_cast<const char *>(data) + (at - head.size()), take);
            at += take; left -= take;
        }
    }
}
void table(std::string &out, int pid, unsigned &counter, std::string section)
{
    section[3] = char(section.size() - 4 + 4);
    const uint32_t c = crc(section, 1);
    section += bytes({ int(c >> 24), int(c >> 16 & 255), int(c >> 8 & 255), int(c & 255) });
    section.resize(184, '\xff');
    packets(out, pid, counter, section, nullptr, 0, -1, false);
}
}

Film::Film(FilmSettings settings) : s(std::move(settings)), clock(std::max(s.channels, 1), s.soundRate)
{
    // The program closing the pipe must not take the app with it.
    ::signal(SIGPIPE, SIG_IGN);
    if (s.encoder == "phone") {
        own = Encoder::open(s.width, s.height, s.fps, false, [this](const uint8_t *d, size_t n, int64_t ns, bool whole) { piece(d, n, ns, whole); });
        if (!own) s.encoder.clear();
    }
    int v[2], a[2] = { -1, -1 }, e[2];
    if (::pipe2(v, O_CLOEXEC) || ::pipe2(e, O_CLOEXEC) || (s.channels && ::pipe2(a, O_CLOEXEC))) throw std::runtime_error("The film can't be started: no pipes left.");
    ::fcntl(v[1], F_SETPIPE_SZ, 1 << 20);
    std::vector<std::string> args{ s.ffmpeg, "-hide_banner", "-loglevel", "error", "-nostdin", "-y" };
    const auto add = [&](std::initializer_list<std::string> l) { args.insert(args.end(), l); };
    // Counted the other way round.
    if (s.shown) add({ "-display_rotation:v:0", std::to_string(-s.shown) });
    if (own) add({ "-f", "mpegts", "-fpsprobesize", "0", "-thread_queue_size", "64", "-i", "pipe:0" });
    else add({ "-f", "rawvideo", "-pix_fmt", "nv12", "-s", std::to_string(s.width) + "x" + std::to_string(s.height), "-r", std::to_string(s.fps),
        "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-thread_queue_size", "8", "-i", "pipe:0" });
    if (s.channels) add({ "-f", "f32le", "-ar", std::to_string(s.soundRate), "-ac", std::to_string(s.channels), "-thread_queue_size", "64", "-i", "pipe:3", "-map", "0:v", "-map", "1:a", "-c:a", "aac", "-b:a", s.channels > 1 ? "256k" : "128k" });
    // The encoder doesn't say which colours it was given.
    if (own) add({ "-c:v", "copy", "-tag:v", "hvc1", "-bsf:v", "hevc_metadata=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1:video_full_range_flag=0", "-video_track_timescale", "90000" });
    else if (s.encoder.empty()) add({ "-c:v", "libx264", "-preset", "ultrafast", "-crf", std::to_string(s.quality), "-tune", "zerolatency", "-g", std::to_string(s.fps * 2), "-pix_fmt", "yuv420p", "-bf", "0" });
    else add({ "-c:v", s.encoder, "-b:v", "20M", "-g", std::to_string(s.fps * 2) });
    // Whole at every moment while it is written, and a plain file once it is finished.
    add({ "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-movflags", "+hybrid_fragmented", "-f", "mp4", s.path });
    std::vector<char *> argv;
    for (std::string &x : args) argv.push_back(x.data());
    argv.push_back(nullptr);
    posix_spawn_file_actions_t actions; ::posix_spawn_file_actions_init(&actions);
    // The pipe's own number may be one of those wanted: moved out of the way first.
    const int sound = s.channels ? ::fcntl(a[0], F_DUPFD_CLOEXEC, 20) : -1, video = ::fcntl(v[0], F_DUPFD_CLOEXEC, 20), err = ::fcntl(e[1], F_DUPFD_CLOEXEC, 20);
    ::posix_spawn_file_actions_adddup2(&actions, video, 0);
    ::posix_spawn_file_actions_adddup2(&actions, err, 1);
    ::posix_spawn_file_actions_adddup2(&actions, err, 2);
    if (sound >= 0) ::posix_spawn_file_actions_adddup2(&actions, sound, 3);
    posix_spawnattr_t attr; ::posix_spawnattr_init(&attr);
    // A session of its own: when the app is told to stop, the film is still finished.
    ::posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETSID);
    const int failed = ::posix_spawnp(&child, s.ffmpeg.c_str(), &actions, &attr, argv.data(), environ);
    ::posix_spawn_file_actions_destroy(&actions); ::posix_spawnattr_destroy(&attr);
    for (int fd : { v[0], a[0], e[1], sound, video, err }) if (fd >= 0) ::close(fd);
    videoPipe = v[1]; soundPipe = a[1]; errorPipe = e[0];
    if (failed) { child = -1; ::close(videoPipe); if (soundPipe >= 0) ::close(soundPipe); ::close(errorPipe); throw std::runtime_error("The film can't be started: ffmpeg is missing."); }
    videoThread = std::thread([this] { writePictures(); });
    if (s.channels) soundThread = std::thread([this] { writeSound(); });
    errorThread = std::thread([this] {
        char b[1024]; ssize_t n;
        while ((n = ::read(errorPipe, b, sizeof b)) > 0 || (n < 0 && errno == EINTR)) if (n > 0) { const std::lock_guard held(lock); if (errors.size() < 4000) errors.append(b, size_t(n)); }
        ::close(errorPipe);
    });
}

Film::~Film() { finish(); }

void Film::picture(int64_t ns, const QByteArray &y, const QByteArray &uv)
{
    if (y.size() < qsizetype(s.width) * s.height || uv.size() < qsizetype(s.width) * s.height / 2) { broken = true; return; }
    if (own) {
        const int i = take(ns);
        if (i >= 0) { own->fill(i, reinterpret_cast<const uint8_t *>(y.constData()), reinterpret_cast<const uint8_t *>(uv.constData())); give(i, ns, -1); }
        return;
    }
    const std::lock_guard held(lock);
    if (!begin(ns)) return;
    // The sensor's clock is not the film's: a slot nobody came for shows the picture before it again.
    const int times = int(std::min<int64_t>(slot - lastSlot, s.fps * 5));
    if (waiting.size() >= 10) { dropped++; waiting.back().times += times; lastSlot = slot; return; }      // the encoder is behind
    // The picture belongs in the last of its slots; those before it are the older one's.
    if (times > 1 && !waiting.empty()) waiting.back().times += times - 1;
    else if (times > 1 && lastSlot >= 0) waiting.push_back({ nullptr, times - 1 });
    waiting.push_back({ std::make_shared<const std::pair<QByteArray, QByteArray>>(y, uv), lastSlot < 0 ? times : 1 });
    lastSlot = slot;
    wake.notify_all();
}

// With the lock held: whether the picture of this moment is wanted, and its place, `slot`.
bool Film::begin(int64_t &ns)
{
    if (ending) return false;
    if (!zero) {
        zero = ns; clock.begin(ns);
        std::vector<float> out;
        for (const Early &e : early) clock.add(e.samples.data(), e.samples.size() / size_t(s.channels), e.ns, out);
        early.clear();
        if (!out.empty()) heard.push_back(std::move(out));
    }
    else if (s.slow > 1) ns = zero + (ns - zero) * s.slow;
    if (s.every > 1) { if (seen++ % s.every) return false; slot = lastSlot + 1; }
    else slot = std::llround(double(ns - zero) * 1e-9 * s.fps);
    return slot > lastSlot;
}

int Film::take(int64_t ns)
{
    const std::lock_guard held(lock);
    if (!begin(ns)) return -1;
    const int i = own->take();
    lastSlot = slot;
    if (i < 0) { dropped++; return -1; }      // the encoder is behind; the picture before it stays a little longer
    lastNs = s.every > 1 ? zero + slot * 1000000000 / s.fps : ns;
    return i;
}

void Film::give(int i, int64_t ns, int fence)
{
    int64_t at;
    { const std::lock_guard held(lock); at = lastNs; }
    own->give(i, ns < 0 ? -1 : at, fence);
}

// From the encoder's thread.
void Film::piece(const uint8_t *data, size_t size, int64_t ns, bool whole)
{
    const int64_t t = 90000 + (ns - zero) / 100000 * 9 + (ns - zero) % 100000 * 9 / 100000;
    std::string p;
    p.reserve(size + size / 40 + 1000);
    if (whole) {
        table(p, 0, counters[0], bytes({ 0, 0, 0xb0, 0, 0, 1, 0xc1, 0, 0, 0, 1, 0xe0 | kTable >> 8, kTable & 255 }));
        table(p, kTable, counters[1], bytes({ 0, 2, 0xb0, 0, 0, 1, 0xc1, 0, 0, 0xe0 | kVideo >> 8, kVideo & 255, 0xf0, 0, 0x24, 0xe0 | kVideo >> 8, kVideo & 255, 0xf0, 0 }));
    }
    const std::string head = bytes({ 0, 0, 1, 0xe0, 0, 0, 0x84, 0x80, 5, 0x21 | int(t >> 29 & 14), int(t >> 22 & 255), int(t >> 14 & 254) | 1, int(t >> 7 & 255), int(t << 1 & 254) | 1 });
    packets(p, kVideo, counters[2], head, data, size, t, whole);
    const std::lock_guard held(lock);
    pictures++; length = ns - zero + 1000000000 / s.fps;
    pieces.push_back(std::move(p));
    wake.notify_all();
}

void Film::sound(const float *samples, size_t frames, int64_t ns)
{
    if (!s.channels || s.every > 1) return;
    const std::lock_guard held(lock);
    if (ending) return;
    if (!clock.began()) {
        early.push_back({ { samples, samples + frames * size_t(s.channels) }, ns });
        while (early.size() > 1 && ns - early.front().ns > 1000000000) early.pop_front();
        return;
    }
    std::vector<float> out;
    clock.add(samples, frames, ns, out);
    if (!out.empty()) { heard.push_back(std::move(out)); wake.notify_all(); }
}

// With the lock held: when its last picture ends.
int64_t Film::end() const
{
    if (own && s.every <= 1) return lastNs + 1000000000 / s.fps;
    return zero + int64_t(double(lastSlot + 1) / s.fps * 1e9);
}

bool Film::heardAll()
{
    if (!s.channels || s.every > 1) return true;
    const std::lock_guard held(lock);
    return !zero || double(clock.written()) / s.soundRate >= double(end() - zero) * 1e-9 + behind;
}

// The same pieces of picture and sound, only with other times. Where that can't be, the film stays as it is.
void Film::moveSound()
{
    const std::string made = s.path + ".part";
    char by[32]; std::snprintf(by, sizeof by, "%.4f", -behind);
    std::vector<std::string> args{ s.ffmpeg, "-v", "error", "-nostdin", "-y", "-i", s.path, "-itsoffset", by, "-i", s.path, "-map", "0:v", "-map", "1:a", "-c", "copy", "-avoid_negative_ts", "disabled", "-f", "mp4", made };
    std::vector<char *> argv;
    for (std::string &x : args) argv.push_back(x.data());
    argv.push_back(nullptr);
    posix_spawn_file_actions_t actions; ::posix_spawn_file_actions_init(&actions);
    ::posix_spawn_file_actions_addopen(&actions, 0, "/dev/null", O_RDONLY, 0); ::posix_spawn_file_actions_addopen(&actions, 1, "/dev/null", O_WRONLY, 0);
    posix_spawnattr_t attr; ::posix_spawnattr_init(&attr); ::posix_spawnattr_setflags(&attr, POSIX_SPAWN_SETSID);
    pid_t p = -1; int status = -1;
    if (::posix_spawnp(&p, s.ffmpeg.c_str(), &actions, &attr, argv.data(), environ) == 0) while (::waitpid(p, &status, 0) < 0 && errno == EINTR) { }
    ::posix_spawn_file_actions_destroy(&actions); ::posix_spawnattr_destroy(&attr);
    if (p <= 0 || !WIFEXITED(status) || WEXITSTATUS(status) != 0 || ::rename(made.c_str(), s.path.c_str()) != 0) ::unlink(made.c_str());
}

void Film::writePictures()
{
    std::shared_ptr<const std::pair<QByteArray, QByteArray>> last;
    for (;;) {
        Item i;
        {
            std::unique_lock held(lock);
            wake.wait(held, [&] { return !waiting.empty() || !pieces.empty() || ending; });
            if (!pieces.empty()) {
                const std::string p = std::move(pieces.front()); pieces.pop_front();
                held.unlock();
                if (!broken && !writeAll(videoPipe, p.data(), p.size())) broken = true;
                continue;
            }
            if (waiting.empty()) break;
            i = std::move(waiting.front()); waiting.pop_front();
        }
        if (i.picture) last = i.picture;
        if (!last) continue;
        for (int n = 0; n < i.times && !broken; n++) {
            if (!writeAll(videoPipe, last->first.constData(), size_t(s.width) * size_t(s.height)) || !writeAll(videoPipe, last->second.constData(), size_t(s.width) * size_t(s.height) / 2)) broken = true;
            else pictures++;
        }
    }
    ::close(videoPipe);
}

void Film::writeSound()
{
    for (;;) {
        std::vector<float> h;
        {
            std::unique_lock held(lock);
            wake.wait(held, [&] { return !heard.empty() || ending; });
            if (heard.empty()) break;
            h = std::move(heard.front()); heard.pop_front();
        }
        if (!broken && !writeAll(soundPipe, h.data(), h.size() * sizeof(float))) broken = true;
    }
    ::close(soundPipe);
}

std::string Film::finish()
{
    // It still holds a few pictures: their pieces come first.
    const std::string phone = own ? own->finish() : std::string();
    {
        const std::lock_guard held(lock);
        if (finished) return {};
        finished = true;
        if (s.channels && s.every <= 1 && zero) { std::vector<float> rest; clock.fill(end(), rest); if (!rest.empty()) heard.push_back(std::move(rest)); }
        ending = true;
    }
    wake.notify_all();
    if (videoThread.joinable()) videoThread.join();
    if (soundThread.joinable()) soundThread.join();
    int status = 0;
    if (child > 0) while (::waitpid(child, &status, 0) < 0 && errno == EINTR) { }
    child = -1;
    if (errorThread.joinable()) errorThread.join();
    if (!phone.empty()) return phone;
    if (pictures == 0) { ::unlink(s.path.c_str()); return "Nothing was filmed."; }
    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) return errors.empty() ? "The film couldn't be written." : errors.substr(0, errors.find('\n'));
    // Less than a hundredth of a second is nothing, and saves writing it twice.
    if (s.channels && s.every <= 1 && std::fabs(behind) >= 0.01) moveSound();
    return {};
}

}
