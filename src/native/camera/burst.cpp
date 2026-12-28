// A burst on disk: burst.json and one file of packed 10 bit raw for each frame.
#include "photo.h"
#include <QFile>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <mutex>
#include <stdexcept>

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

template <size_t N> static void numbers(const QJsonObject &o, const char *name, std::array<float, N> &out)
{
    if (!o.contains(QLatin1String(name))) return;
    const QJsonArray a = o[QLatin1String(name)].toArray();
    if (a.size() != qsizetype(N)) bad(std::string("the burst's ") + name + " has the wrong number of values");
    for (size_t i = 0; i < N; i++) {
        out[i] = float(a[qsizetype(i)].toDouble(NAN));
        if (!std::isfinite(out[i])) bad(std::string("the burst's ") + name + " is not made of numbers");
    }
}

Burst readBurst(const std::string &dir)
{
    QFile f(QString::fromStdString(dir + "/burst.json"));
    if (!f.open(QIODevice::ReadOnly)) bad("there is no burst in " + dir);
    const QJsonObject o = QJsonDocument::fromJson(f.readAll()).object();
    if (o["version"].toInt() != 1) bad("this burst is of a kind this program does not know");
    Burst b;
    b.dir = dir;
    b.width = o["width"].toInt(); b.height = o["height"].toInt(); b.stride = o["stride"].toInt();
    if (b.width < 64 || b.height < 64 || b.width > 16384 || b.height > 16384 || b.width % 4 || b.height % 2 || b.stride < b.width / 4 * 5 || b.stride > 65536)
        bad("the burst's size makes no sense");
    if (o["format"].toString() != QLatin1String("raw10")) bad("only packed 10 bit raw is understood");
    const std::string cfa = o["cfa"].toString().toStdString();
    if (cfa != "RGGB" && cfa != "BGGR" && cfa != "GRBG" && cfa != "GBRG") bad("the burst's colour order is unknown");
    for (size_t i = 0; i < 4; i++) b.cfa[i] = cfa[i] == 'R' ? 0 : cfa[i] == 'G' ? 1 : 2;
    b.white = float(o["white"].toDouble(1023));
    numbers(o, "black", b.black);
    for (float v : b.black) if (v < 0 || v > b.white / 2) bad("the burst's black level makes no sense");
    numbers(o, "wb", b.wb);
    for (float v : b.wb) if (v < 0.1f || v > 16) bad("the burst's white balance makes no sense");
    numbers(o, "ccm", b.ccm);
    if (o.contains("noise")) {
        std::array<float, 2> n{}; numbers(o, "noise", n);
        b.noise = { std::clamp(n[0], 0.f, 1.f), std::clamp(n[1], 0.f, 1.f) };
    }
    if (o.contains("shading")) {
        const QJsonObject s = o["shading"].toObject();
        b.shading.w = s["width"].toInt(); b.shading.h = s["height"].toInt();
        const QJsonArray g = s["gains"].toArray();
        if (b.shading.w < 2 || b.shading.h < 2 || b.shading.w > 256 || b.shading.h > 256 || g.size() != qsizetype(b.shading.w) * b.shading.h * 4) bad("the burst's lens shading makes no sense");
        for (const auto &v : g) b.shading.gains.push_back(float(std::clamp(v.toDouble(1), 0.5, 16.0)));
    }
    b.rotate = o["rotate"].toInt();
    if (b.rotate != 0 && b.rotate != 90 && b.rotate != 180 && b.rotate != 270) bad("the burst's turn makes no sense");
    b.mirror = o["mirror"].toBool();
    std::array<float, 4> crop{ 0, 0, 1, 1 }; numbers(o, "crop", crop);
    if (crop[0] < 0 || crop[1] < 0 || crop[2] < 0.02f || crop[3] < 0.02f || crop[0] + crop[2] > 1.001f || crop[1] + crop[3] > 1.001f) bad("the burst's crop makes no sense");
    for (size_t i = 0; i < 4; i++) b.crop[i] = crop[i];
    const QString mode = o["mode"].toString("photo");
    b.mode = mode == QLatin1String("silk") ? Mode::Silk : mode == QLatin1String("trails") ? Mode::Trails : Mode::Photo;
    b.ev = float(std::clamp(o["ev"].toDouble(), -4.0, 4.0));
    b.look = o["look"].toString().toStdString(); b.strength = float(std::clamp(o["strength"].toDouble(1), 0.0, 1.0));
    const QJsonObject l = o["lens"].toObject();
    b.lens = { l["make"].toString().toStdString(), l["model"].toString().toStdString(), l["focal"].toDouble(), l["focal35"].toDouble(), l["fnumber"].toDouble(), l["base_iso"].toDouble(50) };
    b.takenMs = qint64(o["taken_ms"].toDouble()); b.zoneMinutes = o["zone_minutes"].toInt();
    for (const auto &v : o["frames"].toArray()) {
        const QJsonObject e = v.toObject();
        Frame fr;
        fr.file = e["file"].toString().toStdString();
        if (fr.file.empty() || fr.file.find('/') != std::string::npos) bad("a frame's file name makes no sense");
        fr.exposureUs = e["exposure_us"].toDouble(); fr.gain = e["gain"].toDouble(1);
        if (!(fr.exposureUs > 0) || !(fr.gain > 0)) bad("a frame says nothing about its exposure");
        b.frames.push_back(fr);
    }
    if (b.frames.empty()) bad("the burst has no frames");
    return b;
}

void readFrame(const Burst &b, Frame &f)
{
    QFile in(QString::fromStdString(b.dir + "/" + f.file));
    if (!in.open(QIODevice::ReadOnly)) bad("the frame " + f.file + " is missing");
    const qint64 size = qint64(b.stride) * b.height;
    if (in.size() < size) bad("the frame " + f.file + " is cut short");
    const uchar *data = in.map(0, size);
    QByteArray copy;
    if (!data) { copy = in.read(size); if (copy.size() != size) bad("the frame " + f.file + " can't be read"); data = reinterpret_cast<const uchar *>(copy.constData()); }
    f.raw = Plane<uint16_t>(b.width, b.height);
    parallel(b.height, [&](int from, int to) {
        for (int y = from; y < to; y++) {
            const uint8_t *s = data + size_t(y) * size_t(b.stride);
            uint16_t *d = f.raw.row(y);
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
