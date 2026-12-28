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

Film::Film(FilmSettings settings) : s(std::move(settings)), clock(std::max(s.channels, 1), s.soundRate)
{
    // The program closing the pipe must not take the app with it.
    ::signal(SIGPIPE, SIG_IGN);
    int v[2], a[2] = { -1, -1 }, e[2];
    if (::pipe2(v, O_CLOEXEC) || ::pipe2(e, O_CLOEXEC) || (s.channels && ::pipe2(a, O_CLOEXEC))) throw std::runtime_error("The film can't be started: no pipes left.");
    ::fcntl(v[1], F_SETPIPE_SZ, 1 << 20);
    std::vector<std::string> args{ s.ffmpeg, "-hide_banner", "-loglevel", "error", "-nostdin", "-y",
        "-f", "rawvideo", "-pix_fmt", "nv12", "-s", std::to_string(s.width) + "x" + std::to_string(s.height), "-r", std::to_string(s.fps),
        "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-thread_queue_size", "8", "-i", "pipe:0" };
    const auto add = [&](std::initializer_list<std::string> l) { args.insert(args.end(), l); };
    if (s.channels) add({ "-f", "f32le", "-ar", std::to_string(s.soundRate), "-ac", std::to_string(s.channels), "-thread_queue_size", "64", "-i", "pipe:3", "-map", "0:v", "-map", "1:a", "-c:a", "aac", "-b:a", s.channels > 1 ? "256k" : "128k" });
    if (s.encoder.empty()) add({ "-c:v", "libx264", "-preset", "ultrafast", "-crf", std::to_string(s.quality), "-tune", "zerolatency", "-g", std::to_string(s.fps * 2), "-pix_fmt", "yuv420p", "-bf", "0" });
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
    const std::lock_guard held(lock);
    if (ending) return;
    if (!zero) {
        zero = ns; clock.begin(ns);
        std::vector<float> out;
        for (const Early &e : early) clock.add(e.samples.data(), e.samples.size() / size_t(s.channels), e.ns, out);
        early.clear();
        if (!out.empty()) heard.push_back(std::move(out));
    }
    int64_t slot;
    if (s.every > 1) { if (seen++ % s.every) return; slot = lastSlot + 1; }
    else slot = std::llround(double(ns - zero) * 1e-9 * s.fps);
    if (slot <= lastSlot) return;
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

void Film::writePictures()
{
    std::shared_ptr<const std::pair<QByteArray, QByteArray>> last;
    for (;;) {
        Item i;
        {
            std::unique_lock held(lock);
            wake.wait(held, [&] { return !waiting.empty() || ending; });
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
    {
        const std::lock_guard held(lock);
        if (finished) return {};
        finished = true;
        if (s.channels && s.every <= 1 && zero) { std::vector<float> rest; clock.fill(zero + int64_t(double(lastSlot + 1) / s.fps * 1e9), rest); if (!rest.empty()) heard.push_back(std::move(rest)); }
        ending = true;
    }
    wake.notify_all();
    if (videoThread.joinable()) videoThread.join();
    if (soundThread.joinable()) soundThread.join();
    int status = 0;
    if (child > 0) while (::waitpid(child, &status, 0) < 0 && errno == EINTR) { }
    child = -1;
    if (errorThread.joinable()) errorThread.join();
    if (pictures == 0) { ::unlink(s.path.c_str()); return "Nothing was filmed."; }
    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) return errors.empty() ? "The film couldn't be written." : errors.substr(0, errors.find('\n'));
    return {};
}

}
