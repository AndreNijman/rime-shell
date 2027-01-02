#include "camera.h"
#include <QCoreApplication>
#include <QCryptographicHash>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QProcess>
#include <QStandardPaths>
#include <QUrl>
#include <chrono>
#include <pthread.h>

using namespace rime;

// One press of the shutter: the frames that are still to come, and what their burst's description says.
struct RimeCamera::Take {
    QString dir;
    QJsonObject about;
    QJsonArray frames;
    QStringList args; QString photo;
    int wanted = 1, got = 0, extra = 0;             // extra: longer ones for the dark parts, after the others
    std::optional<Exposure> with, longer;           // taken with this, and not with what the live picture has
    double every = 0, last = 0; int64_t from = 0;   // long ones: seconds between frames
    bool slow = false;                              // the person is told how far it is
    int patience = 0;
    bool lit = false;                               // by a light that only comes for it
    bool failed = false;
};

static QString cacheDir() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/rime-camera"); }
static QString looksDir() { return QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/rime-camera/looks"); }
// A microphone is known outside by this: its name in PipeWire has the address of a Bluetooth device in it, which is nobody else's business.
static QString micId(const std::string &name) { return QString::fromLatin1(QCryptographicHash::hash(QByteArray::fromStdString(name), QCryptographicHash::Sha256).toHex().first(16)); }
// The phone's own encoder where there is one. RIME_CAMERA_ENCODER names one of ffmpeg's instead, or "processor".
static QString encoder()
{
    const QString asked = qEnvironmentVariable("RIME_CAMERA_ENCODER");
    if (asked == QLatin1String("processor")) return {};
    return asked.isEmpty() && Encoder::there() ? QStringLiteral("phone") : asked;
}
static bool about(double a, double b, double by) { return std::fabs(a / b - 1) < by; }

RimeCamera::RimeCamera(QObject *parent) : QObject(parent), m_builtin(builtinLooks())
{
    m_reading.setMaxThreadCount(2);
    m_tilesSoon.setSingleShot(true); m_tilesSoon.setInterval(0);
    connect(&m_tilesSoon, &QTimer::timeout, this, &RimeCamera::readTiles);
    readLooks();
    if (encoder() == QLatin1String("phone") && Encoder::there()) m_finest = 2160, m_quickest = 120;      // the processor is too slow for these
    if (qEnvironmentVariable("RIME_CAMERA_FAKE_FPS").toDouble() >= 120) m_quickest = 120;
    // A list of a folder that isn't there is a list of wherever the app was started.
    QDir().mkpath(folder());
    // What kinds of photo there are, from the one that makes them.
    auto *kinds = new QProcess(this);
    connect(kinds, &QProcess::finished, this, [this, kinds] {
        QStringList l; for (const auto &v : QJsonDocument::fromJson(kinds->readAllStandardOutput()).array()) l << v.toString();
        if (!l.isEmpty() && l != m_formats) { m_formats = l; emit told(); }
        kinds->deleteLater();
    });
    kinds->start(qEnvironmentVariable("RIME_PHOTO", QStringLiteral("rime-photo")), { QStringLiteral("formats") });
    m_levelTimer.setInterval(50);
    // Measured once for each kind of phone: how much later its own microphone is than its pictures.
    m_ownLate = qEnvironmentVariable("RIME_CAMERA_MIC_LATE").toDouble() * 1e-3;
    connect(&m_levelTimer, &QTimer::timeout, this, [this] {
        if (!m_sound) return;
        const auto l = m_sound->loudest();
        m_level = { { QStringLiteral("left"), l[0] }, { QStringLiteral("right"), l[1] }, { QStringLiteral("channels"), m_sound->channels() } };
        emit levelChanged();
    });
    m_eye = std::thread([this] { ::pthread_setname_np(::pthread_self(), "camera-eye"); run(); });
    m_writer = std::thread([this] { ::pthread_setname_np(::pthread_self(), "camera-writer"); write(); });
    QTimer::singleShot(1500, this, &RimeCamera::leftovers);
    connect(this, &RimeCamera::developed, this, &RimeCamera::hold);
    connect(this, &RimeCamera::filmed, this, &RimeCamera::hold);
}

RimeCamera::~RimeCamera()
{
    stopFilm();
    { const std::lock_guard held(m_lock); m_quit = true; }
    m_wake.notify_all();
    m_eye.join();
    { const std::lock_guard held(m_pageLock); }
    m_pageWake.notify_all();
    m_writer.join();
    for (std::thread &t : m_closing) t.join();
}

// ── Asked for ───────────────────────────────────────────────────────────────
void RimeCamera::after()
{
    m_wake.notify_all();
    // The microphone is on only while a film could start, and off with the camera.
    const bool hear = m_want.active && m_want.hearing && m_want.mic != QLatin1String("off");
    if (hear) {
        if (!m_sound) m_sound = std::make_unique<Sound>(Sound::Told{
            [this] { QMetaObject::invokeMethod(this, &RimeCamera::readMics, Qt::QueuedConnection); },
            [this](const Sound::Piece &p) { this->hear(p); },
            [this](const std::string &why) { const QString w = QString::fromStdString(why); QMetaObject::invokeMethod(this, [this, w] { emit failed(w); }, Qt::QueuedConnection); } });
        // While a film is made its microphone stays: another could have fewer channels.
        if (!m_film) m_sound->listen(micName());
        if (!m_levelTimer.isActive()) m_levelTimer.start();
    } else if (m_sound && !m_film) {
        m_sound->stop(); m_levelTimer.stop();
        if (!m_level.isEmpty()) { m_level = {}; emit levelChanged(); }
    }
    if (!m_want.active && m_film) stopFilm();
    emit changed();
}

void RimeCamera::setZoom(qreal z)
{
    z = std::clamp(z, 0.4, 10.0);
    if (z == m_want.zoom) return;
    { const std::lock_guard held(m_lock); m_want.zoom = z; }
    after();
}

// The newest frame, with the look as it is asked for now: that never waits for the sensor. A film
// changes with its frames.
std::shared_ptr<const Shown> RimeCamera::shown() const
{
    const std::lock_guard held(m_lock);
    if (!m_shown || m_film || (m_shown->live.look == m_want.cube && qFuzzyCompare(1 + m_shown->live.strength, 1 + float(m_want.strength)))) return m_shown;
    auto s = std::make_shared<Shown>(*m_shown);
    s->live.look = m_want.cube; s->live.strength = float(m_want.strength); s->lookAsked = m_want.lookAsked;
    return s;
}

// A table that is there already is on the picture with the screen's next drawing. Another is
// read on a thread of its own, and the look before it stays until then: nothing waits.
void RimeCamera::setLook(const QString &id)
{
    if (id == m_want.look) return;
    const auto cube = m_whole.value(id);
    { const std::lock_guard held(m_lock); m_want.look = id; m_want.lookAsked = std::chrono::steady_clock::now().time_since_epoch().count(); if (cube || id.isEmpty()) m_want.cube = cube; }
    if (!cube && !id.isEmpty()) load(id);
    after();
}

void RimeCamera::load(const QString &id)
{
    if (m_loading.contains(id)) return;
    m_loading.insert(id);
    m_reading.start([this, id] {
        std::shared_ptr<Look> whole, small;
        try {
            whole = std::make_shared<Look>(findLook(id.toStdString()));
            whole->packed = atlas(whole->cube);
            small = std::make_shared<Look>();
            constexpr int n = 17;
            small->cube.n = n;
            for (int b = 0; b < n; b++) for (int g = 0; g < n; g++) for (int r = 0; r < n; r++) {
                float c[3] = { float(r) / (n - 1), float(g) / (n - 1), float(b) / (n - 1) };
                whole->cube.apply(c[0], c[1], c[2]);
                small->cube.rgb.insert(small->cube.rgb.end(), c, c + 3);
            }
        } catch (const std::exception &) { whole.reset(); }      // gone, or not a look any more
        QMetaObject::invokeMethod(this, [this, id, whole, small] {
            m_loading.remove(id);
            if (whole) { m_whole.insert(id, whole); m_coarse.insert(id, small); m_tilesSoon.start(); }
            if (m_want.look != id) return;
            if (!whole) return setLook({});
            { const std::lock_guard held(m_lock); m_want.cube = whole; }
            m_wake.notify_all();
            emit frame();
        }, Qt::QueuedConnection);
    });
}

// "Blue 2" before "Blue 10".
static bool before(const QString &a, const QString &b)
{
    qsizetype i = 0, j = 0;
    while (i < a.size() && j < b.size()) {
        if (a[i].isDigit() && b[j].isDigit()) {
            const qsizetype i0 = i, j0 = j;
            while (i < a.size() && a[i].isDigit()) i++;
            while (j < b.size() && b[j].isDigit()) j++;
            const qulonglong x = a.mid(i0, i - i0).toULongLong(), y = b.mid(j0, j - j0).toULongLong();
            if (x != y) return x < y;
        } else {
            const QChar x = a[i++].toCaseFolded(), y = b[j++].toCaseFolded();
            if (x != y) return x < y;
        }
    }
    return a.size() - i != b.size() - j ? a.size() - i < b.size() - j : a < b;
}

// Natural, Rime's, those kept one by one, and then every folder of them, a pack.
void RimeCamera::readLooks()
{
    const auto one = [](const QString &id, const QString &name, bool own, const QString &pack) {
        return QVariantMap{ { QStringLiteral("id"), id }, { QStringLiteral("name"), name }, { QStringLiteral("own"), own }, { QStringLiteral("pack"), pack } };
    };
    m_looks = { one({}, QStringLiteral("Natural"), false, {}) };
    for (const Look &l : m_builtin) m_looks << one(QString::fromStdString(l.id), QString::fromStdString(l.name), false, {});
    const QDir all(looksDir());
    QStringList packs = all.entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    std::sort(packs.begin(), packs.end(), before);
    packs.prepend(QStringLiteral("."));
    for (const QString &pack : std::as_const(packs)) {
        QFileInfoList files = QDir(all.filePath(pack)).entryInfoList({ QStringLiteral("*.cube") }, QDir::Files);
        std::sort(files.begin(), files.end(), [](const QFileInfo &a, const QFileInfo &b) { return before(a.completeBaseName(), b.completeBaseName()); });
        const bool loose = pack == QLatin1String(".");
        for (const QFileInfo &f : std::as_const(files)) m_looks << one(QDir::cleanPath(f.absoluteFilePath()), f.completeBaseName(), true, loose ? QStringLiteral("Yours") : pack);
    }
    emit looksChanged();
}

void RimeCamera::addLooks(const QString &file)
{
    const QUrl url(file);
    const QString from = url.isLocalFile() ? url.toLocalFile() : file;
    QDir().mkpath(looksDir());
    auto *p = new QProcess(this);
    m_adding++; emit looksChanged();
    const auto done = [this, p](bool well) {
        p->deleteLater(); m_adding--;
        const QVariantMap what = QJsonDocument::fromJson(p->readAllStandardOutput()).object().toVariantMap();
        QString why = QString::fromUtf8(p->readAllStandardError()).trimmed().section(QLatin1Char('\n'), -1);
        m_coarse.clear(); m_whole.clear(); m_tilesSoon.start(); readLooks();
        if (well && !what.isEmpty()) return emit looksAdded(what);
        why = why.startsWith(QLatin1String("rime-photo: ")) ? why.mid(12) : QStringLiteral("it can't be read");
        emit notAdded(why);
    };
    connect(p, &QProcess::finished, this, [done](int code, QProcess::ExitStatus s) { done(s == QProcess::NormalExit && code == 0); });
    connect(p, &QProcess::errorOccurred, this, [done](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) done(false); });
    p->start(qEnvironmentVariable("RIME_PHOTO", QStringLiteral("rime-photo")), { QStringLiteral("add"), from, looksDir() });
}

void RimeCamera::removeLook(const QString &id)
{
    if (!id.startsWith(looksDir() + QLatin1Char('/')) || QDir::cleanPath(id) != id) return;
    QFile::remove(id);
    if (QFileInfo(id).path() != looksDir()) QDir().rmdir(QFileInfo(id).path());      // a pack goes with its last look
    if (m_want.look == id) setLook({});
    readLooks();
}

void RimeCamera::removePack(const QString &pack)
{
    if (pack.isEmpty() || pack.contains(QLatin1Char('/')) || pack.startsWith(QLatin1Char('.'))) return;
    // "Yours" are those kept one by one, unless a pack has that very name.
    const bool loose = pack == QLatin1String("Yours") && !QFileInfo(looksDir() + QLatin1String("/Yours")).isDir();
    const QString dir = loose ? looksDir() : looksDir() + QLatin1Char('/') + pack;
    if (QFileInfo(m_want.look).path() == dir) setLook({});
    for (const QString &f : QDir(dir).entryList({ QStringLiteral("*.cube") }, QDir::Files)) QFile::remove(dir + QLatin1Char('/') + f);
    if (!loose) QDir().rmdir(dir);
    readLooks();
}

QImage RimeCamera::tile(const QString &look) const { const std::lock_guard held(m_lock); return m_tiles.value(look); }

QVariantMap RimeCamera::now() const
{
    return { { QStringLiteral("shutter"), m_said.shutter }, { QStringLiteral("iso"), m_said.iso }, { QStringLiteral("kelvin"), m_said.kelvin }, { QStringLiteral("distance"), m_said.distance },
             { QStringLiteral("settled"), m_said.settled }, { QStringLiteral("focused"), m_said.focused }, { QStringLiteral("focusing"), m_said.focusing }, { QStringLiteral("held"), m_said.held }, { QStringLiteral("dark"), m_said.dark } };
}

// From PipeWire's thread.
void RimeCamera::hear(const Sound::Piece &p)
{
    std::shared_ptr<Hearing> now, ended; double shift;
    { const std::lock_guard held(m_lock); now = m_hearing; ended = m_ended; shift = m_want.micShift * 1e-3 + m_ownLate; }
    for (Hearing *h : { ended.get(), now.get() }) {
        if (!h) continue;
        double late = shift;
        {
            const std::lock_guard held(h->lock);
            if (p.beside || !p.own) h->match.add(p.beside, p.samples, p.frames, p.channels, p.ns);
            if (p.beside) continue;
            const std::optional<double> found = h->match.late();
            if (found && !h->sure) { h->sure = true; h->first = *found; }
            // The film so far keeps the time it was given until it is closed, and then all of it moves. Only what changes from here on is followed.
            // Earbuds that went away leave the phone's own microphone, which mustn't move with them.
            late += p.own ? -h->wrong() : h->guess + (found ? *found - h->first : 0);
        }
        // Another microphone may have taken over, with more or fewer channels.
        const float *s = p.samples; std::vector<float> other;
        if (p.channels != h->channels) {
            other.reserve(p.frames * size_t(h->channels));
            for (size_t i = 0; i < p.frames; i++) {
                const float *a = p.samples + i * size_t(p.channels);
                if (h->channels == 2) { other.push_back(a[0]); other.push_back(a[0]); } else other.push_back(0.5f * (a[0] + a[1]));
            }
            s = other.data();
        }
        h->film->sound(s, p.frames, p.ns - int64_t(late * 1e9));
    }
}

std::string RimeCamera::micName() const
{
    if (m_sound && !m_want.mic.isEmpty()) for (const Mic &m : m_sound->mics()) if (micId(m.id) == m_want.mic) return m.id;
    return {};
}

void RimeCamera::readMics()
{
    QVariantList out;
    if (m_sound) for (const Mic &m : m_sound->mics())
        out << QVariantMap{ { QStringLiteral("id"), micId(m.id) }, { QStringLiteral("title"), QString::fromStdString(m.title) }, { QStringLiteral("channels"), m.channels }, { QStringLiteral("rate"), m.rate }, { QStringLiteral("bluetooth"), m.bluetooth }, { QStringLiteral("normal"), m.normal }, { QStringLiteral("outside"), m.outside } };
    if (out == m_mics) return;
    m_mics = out;
    // The one that was chosen may have come only now.
    if (m_sound && !m_film && m_want.active && m_want.hearing && m_want.mic != QLatin1String("off")) m_sound->listen(micName());
    emit micsChanged();
}

QString RimeCamera::folder() const { return QStandardPaths::writableLocation(QStandardPaths::PicturesLocation) + QStringLiteral("/Camera"); }

QString RimeCamera::freshName(const char *ending) const
{
    QDir().mkpath(folder());
    const QString base = folder() + QLatin1Char('/') + QDateTime::currentDateTime().toString(QStringLiteral("yyyyMMdd_HHmmss"));
    QString name = base;
    const auto taken = [&](const QString &n) {
        for (const char *e : { ".jpg", ".heic", ".avif", ".jxl", ".dng", ".mp4" }) if (QFile::exists(n + QLatin1String(e))) return true;
        for (const Developing &j : m_jobs) if (j.photo.startsWith(n + QLatin1Char('.'))) return true;
        return false;
    };
    for (int i = 2; taken(name); i++) name = base + QLatin1Char('_') + QString::number(i);
    return name + QLatin1String(ending);
}

void RimeCamera::setTiles(bool on)
{
    if (on == m_want.tiles) return;
    { const std::lock_guard held(m_lock); m_want.tiles = on; }
    readTiles();
    after();
}

void RimeCamera::showTile(const QString &look, int by)
{
    int &n = m_shows[look];
    n += by;
    if (n <= 0) m_shows.remove(look);
    m_tilesSoon.start();
}

// Only the small pictures somebody can see are made, and the ones beside them:
// there may be hundreds of looks. Their whole tables stay at hand for a tap.
void RimeCamera::readTiles()
{
    auto all = std::make_shared<std::vector<std::pair<QString, std::shared_ptr<const Look>>>>();
    if (m_want.tiles) for (auto i = m_shows.cbegin(); i != m_shows.cend(); ++i) {
        const QString &id = i.key();
        if (id.isEmpty() || m_coarse.contains(id)) all->push_back({ id, m_coarse.value(id) });
        if (!id.isEmpty() && !m_whole.contains(id)) load(id);
    }
    m_whole.removeIf([this](const auto &i) { return !m_shows.contains(i.key()) && i.key() != m_want.look; });
    const std::lock_guard held(m_lock);
    m_want.all = all;
}

void RimeCamera::lookAt(qreal x, qreal y)
{
    { const std::lock_guard held(m_lock); m_want.locked = false; m_ask.spot = true; m_ask.around = false; m_ask.x = x; m_ask.y = y; }
    after();
}
void RimeCamera::lookAround()
{
    { const std::lock_guard held(m_lock); m_want.locked = false; m_ask.around = true; m_ask.spot = false; }
    after();
}

void RimeCamera::shoot(bool lit)
{
    if (!m_said.ready) return;
    auto t = std::make_shared<Take>();
    t->lit = lit;
    const QString name = freshName("");
    // One that is not there any more, or never was on this phone.
    t->photo = name + QLatin1Char('.') + (m_formats.contains(m_want.format) ? m_want.format : QStringLiteral("jpg"));
    t->dir = cacheDir() + QStringLiteral("/burst-") + QFileInfo(t->photo).completeBaseName();
    t->args = { QStringLiteral("--photo"), t->photo };
    if (!m_want.raw.isEmpty()) t->args << (m_want.raw == QLatin1String("sensor") ? QStringLiteral("--raw") : QStringLiteral("--dng")) << name + QStringLiteral(".dng");
    m_jobs.append(Developing{ {}, t->photo, {} });      // its name is taken until the photo is there
    { const std::lock_guard held(m_lock); m_ask.takes.push_back(t); }
    m_wake.notify_all();
    emit developed();
}

// ── The sensor's thread ─────────────────────────────────────────────────────
void RimeCamera::say(const QString &error)
{
    QMetaObject::invokeMethod(this, [this, error] { if (m_error != error) { m_error = error; emit told(); } }, Qt::QueuedConnection);
}

static size_t pick(const std::vector<LensInfo> &lenses, const RimeCamera::Want &w)
{
    size_t main = 0; std::optional<size_t> wide, front;
    for (size_t i = 0; i < lenses.size(); i++) { if (lenses[i].role == "main") main = i; else if (lenses[i].role == "wide") wide = i; else if (lenses[i].role == "front") front = i; }
    if (w.front && front) return *front;
    return w.zoom < 0.999 && wide ? *wide : main;
}

// "4:3" is 1.33, and so is "3:4": the long side of a picture is the phone's.
static float ratio(const QString &words)
{
    const qsizetype at = words.indexOf(QLatin1Char(':'));
    const float a = words.left(at).toFloat(), b = at < 0 ? 0 : words.mid(at + 1).toFloat();
    return a > 0 && b > 0 ? std::min(std::max(a, b) / std::min(a, b), 2.4f) : 4 / 3.f;
}
static bool isSlow(const RimeCamera::Want &w, int quickest) { return w.mode == QLatin1String("video") && w.rate >= 120 && quickest >= 120 && w.lapse <= 1; }
static bool isFine(const RimeCamera::Want &w, int finest) { return w.mode == QLatin1String("video") && w.lines > 1080 && finest > 1080 && w.filmAspect == QLatin1String("16:9"); }

// What of the sensor is wanted, as it lies.
static Box cropOf(const RimeCamera::Want &w, const LensInfo &lens, int width, int height, float room)
{
    const bool film = w.mode == QLatin1String("video");
    const float z = std::max(float(w.zoom / lens.zoom), 1.f), long2short = ratio(film ? w.filmAspect : w.aspect);
    const bool lying = lens.rotate == 90 || lens.rotate == 270;
    // The long side of the picture runs along the sensor's.
    float cw = 1, ch = 1; const float have = float(width) / float(height), want = lying ? long2short : 1 / long2short;
    if (want > have) ch = have / want; else cw = want / have;
    const float k = (1 - 2 * room) / z;
    cw *= k; ch *= k;
    return { (1 - cw) / 2, (1 - ch) / 2, cw, ch };
}

void RimeCamera::plan(Take &t, const Want &w, const LensInfo &lens, const Live &live, const Raw &r, double needed, qreal toneEv, bool restful)
{
    // In the dark the live picture has less light than it should: the photo may take the rest, and counts as that much darker.
    const double light = r.taken.light(), wanted = w.iso > 0 || w.shutter > 0 ? light : std::max(light, needed), gain = r.taken.gain * wanted / light;
    const double longest = std::min(lens.longestUs, restful ? 250000.0 : 100000.0);
    double scale = 1; QString mode = QStringLiteral("photo");
    const bool small = r.view.width < 3000;
    if (w.mode == QLatin1String("night")) {
        const double us = w.shutter > 0 ? w.shutter : std::clamp(wanted / 1.5, r.taken.us, longest);
        t.with = Exposure{ us, std::clamp(wanted / us, lens.range.minGain, lens.range.maxGain) };
        t.wanted = restful ? 14 : 12; t.slow = us * t.wanted > 500000;
    } else if (w.mode == QLatin1String("long")) {
        mode = w.trails ? QStringLiteral("trails") : QStringLiteral("silk");
        const double us = std::clamp(wanted, lens.range.minUs, std::min(lens.longestUs, 250000.0));
        t.with = Exposure{ us, std::clamp(wanted / us, lens.range.minGain, lens.range.maxGain) };
        const double all = std::clamp(w.seconds, 1, 60);
        t.wanted = std::clamp(int(all * 1e6 / std::max(us, 33000.0)), 4, 48);
        t.every = all / t.wanted; t.slow = true;
    } else {
        // Noise falls with the square root of the frames: more of them the darker it is.
        t.wanted = gain < 1.6 ? 6 : gain < 4 ? 8 : gain < 8 ? 10 : 13;
        // A frame or two more for the dark parts, where the sky took all the exposure there was.
        const bool own = w.shutter > 0 || w.iso > 0;
        if (!own && live.tone.lift > 2.4f && gain < 4) { t.extra = 2; const double more = std::min(4.0, 40000 * lens.range.maxGain / 4 / light); t.longer = divide(light * more, { r.taken.us, std::max(40000.0, r.taken.us), lens.range.maxGain, lens.range.minGain }, 0); }
        if (small && gain < 6) scale = 1.5;
    }
    if (small && mode == QLatin1String("photo") && w.mode == QLatin1String("night") && gain < 4) scale = 1.5;
    t.args << QStringLiteral("--scale") << QString::number(scale);
    const auto list = [](const auto &v) { QJsonArray a; for (auto x : v) a << double(x); return a; };
    static const char *const names[] = { "R", "G", "B" };
    QString cfa; for (int c : r.view.cfa) cfa += QLatin1String(names[c]);
    // The crop as it is without the steadying of films.
    const Box c = cropOf(w, lens, r.view.width, r.view.height, 0);
    t.about = {
        { QStringLiteral("version"), 1 }, { QStringLiteral("width"), r.view.width }, { QStringLiteral("height"), r.view.height }, { QStringLiteral("stride"), r.view.stride }, { QStringLiteral("format"), QStringLiteral("raw10") },
        { QStringLiteral("cfa"), cfa }, { QStringLiteral("white"), r.view.white }, { QStringLiteral("black"), QJsonArray{ r.view.black, r.view.black, r.view.black, r.view.black } },
        { QStringLiteral("wb"), list(live.wb) }, { QStringLiteral("ccm"), list(live.ccm) }, { QStringLiteral("rotate"), (lens.rotate + w.turn) % 360 }, { QStringLiteral("mirror"), false },
        { QStringLiteral("crop"), QJsonArray{ c.x, c.y, c.w, c.h } }, { QStringLiteral("mode"), mode }, { QStringLiteral("ev"), toneEv }, { QStringLiteral("look"), w.look }, { QStringLiteral("strength"), w.strength },
        { QStringLiteral("lens"), QJsonObject{ { QStringLiteral("make"), QString::fromStdString(lens.lens.make) }, { QStringLiteral("model"), QString::fromStdString(lens.lens.model) }, { QStringLiteral("focal"), lens.lens.focal }, { QStringLiteral("focal35"), lens.lens.focal35 }, { QStringLiteral("fnumber"), lens.lens.fnumber }, { QStringLiteral("base_iso"), lens.lens.baseIso } } },
        { QStringLiteral("taken_ms"), double(QDateTime::currentMSecsSinceEpoch()) }, { QStringLiteral("zone_minutes"), QDateTime::currentDateTime().offsetFromUtc() / 60 } };
}

void RimeCamera::run()
{
    std::unique_ptr<Source> source;
    std::vector<LensInfo> lenses;
    std::optional<size_t> open;
    Meter meter; Measured measured; Whites whites; Focus focus; Steady steady;
    std::optional<Box> spot; Box focusBox{ 0.36f, 0.36f, 0.28f, 0.28f };
    std::deque<Raw> ring;
    std::deque<std::shared_ptr<Take>> takes; bool planned = false; qreal progress = -1;
    std::shared_ptr<const Shown> before;
    std::array<float, 3> wb{ 1.9f, 1, 1.7f };
    Exposure asked{ 10000, 1 }; double light = 0;
    int ran = 0; uint32_t serial = 0; int empty = 0; double restless = 1, paced = 0;
    int64_t toldAt = 0, tilesAt = 0;
    const void *tiled = nullptr;      // the looks the small pictures were last made for

    const auto drop = [&] {
        // What a photo has is what it is made of: the app may be gone from the screen in the middle of it.
        for (const auto &t : takes) keep(t, {}, true);
        takes.clear(); planned = false; progress = -1; ring.clear();
    };
    const auto tell = [&](const Said &s) {
        { const std::lock_guard held(m_lock); m_saidThere = s; }
        QMetaObject::invokeMethod(this, [this] { { const std::lock_guard held(m_lock); m_said = m_saidThere; } if (m_film && m_film->failed()) stopFilm(); emit told(); }, Qt::QueuedConnection);
    };
    const auto close = [&] {
        drop(); before.reset();
        { const std::lock_guard held(m_lock); m_shown.reset(); m_undrawn.clear(); }
        if (open && source) source->stop();
        open.reset(); tell({});
    };

    for (;;) {
        Want w; Ask ask; bool filming;
        {
            std::unique_lock held(m_lock);
            m_wake.wait(held, [&] { return m_quit || m_want.active || open || !m_ask.takes.empty(); });
            if (m_quit) break;
            w = m_want; ask = std::exchange(m_ask, {}); filming = bool(m_film);
        }
        for (auto &t : ask.takes) takes.push_back(t);
        if (!w.active) { close(); QMetaObject::invokeMethod(this, &RimeCamera::frame, Qt::QueuedConnection); continue; }
        try {
            if (!source) {
                const QByteArray fake = qgetenv("RIME_CAMERA_FAKE");
                source = fake.isEmpty() ? makeV4l2Source() : makeFakeSource(fake.toStdString());
                lenses = source->lenses();
                if (lenses.empty()) { source.reset(); throw std::runtime_error("No camera was found."); }
                QVariantList l;
                for (const LensInfo &i : lenses) l << QVariantMap{ { QStringLiteral("role"), QString::fromStdString(i.role) }, { QStringLiteral("name"), QString::fromStdString(i.name) }, { QStringLiteral("zoom"), i.zoom }, { QStringLiteral("focal"), i.lens.focal35 }, { QStringLiteral("focuses"), i.focuses } };
                QMetaObject::invokeMethod(this, [this, l] { m_lenses = l; emit told(); }, Qt::QueuedConnection);
            }
            const size_t which = pick(lenses, w);
            // Every pixel of 4K is worked for and warms the phone: only for a film of it.
            const bool fine = isFine(w, m_finest);
            const bool slow = !fine && isSlow(w, m_quickest);
            const int across = fine ? 3840 : slow ? 1920 : 0;      // the smallest a film can be made of is the quickest
            if (!open || *open != which || across != ran) {
                const bool same = open && *open == which;
                drop(); before.reset(); spot.reset();
                if (open) source->stop();
                open.reset();
                source->start(which, across);
                open = which; ran = across;
                lenses = source->lenses();
                steady.reset();
                if (!same) {
                    meter.reset(); whites = Whites(lenses[which].whites); asked = { 10000, 1 };
                    focus = Focus(lenses[which].farthest, std::max(lenses[which].nearest, lenses[which].farthest));
                }
                empty = 0; restless = 1; paced = 0;
                source->expose(asked);
                say({});
            }
            const LensInfo &lens = lenses[*open];
            // A film's own number, so that none is drawn to be thrown away; for the screen, what a screen shows.
            const double pace = w.mode == QLatin1String("video") && (w.rate < 60 || w.lapse > 1 || fine) ? 30 : slow && filming ? 120 : 60;
            if (pace != paced) { source->pace(pace); paced = pace; }

            const Raw r = source->next(200);
            if (!r) {
                if (++empty > 20) { empty = 0; throw std::runtime_error("The camera stopped sending pictures."); }
                continue;
            }
            empty = 0;

            // ── What this frame says ────────────────────────────────────────
            if (ask.around) { spot.reset(); focusBox = { 0.36f, 0.36f, 0.28f, 0.28f }; focus.free(); focus.search(); }
            if (ask.spot && before) {
                const auto p = placing(before->live);
                const auto x = float(p[0] * ask.x + p[1] * ask.y + p[2]), y = float(p[3] * ask.x + p[4] * ask.y + p[5]);
                const float bw = 0.14f * before->live.crop.w + 0.03f, bh = 0.14f * before->live.crop.h + 0.03f;
                spot = Box{ std::clamp(x - bw / 2, 0.f, 1 - bw), std::clamp(y - bh / 2, 0.f, 1 - bh), bw, bh };
                focusBox = *spot; focus.free(); focus.search();
            }
            // At 120 a second every fourth one says enough.
            const bool pass = slow && filming && before && serial % 4;
            if (!pass) measured = measure(r.view, focusBox);
            const Measured &m = measured;
            const bool busy = pass || !takes.empty();
            const double ev = w.ev;
            Range range = lens.range;
            if (w.mode == QLatin1String("night")) range.maxUs = std::min(lens.longestUs, 66000.0);
            // A film of 60 has no time for more light.
            if (w.mode == QLatin1String("video") && pace > 30) range.maxUs = std::min(range.maxUs, slow ? 8000.0 : 16000.0);
            if (!busy) {
                if (!w.locked || light <= 0) light = meter.next(m, r.taken, spot, float(ev));
                Exposure e = divide(light, range, 10000);
                if (w.shutter > 0) { e.us = std::clamp(double(w.shutter), range.minUs, lens.longestUs); e.gain = std::clamp(light / e.us, range.minGain, range.maxGain); }
                if (w.iso > 0) { e.gain = std::clamp(w.iso / lens.lens.baseIso, range.minGain, range.maxGain); if (w.shutter <= 0) e.us = std::clamp(light / e.gain, range.minUs, range.maxUs); }
                if (!about(e.us, asked.us, 0.001) || !about(e.gain, asked.gain, 0.001)) { asked = e; source->expose(e); }
                if (w.kelvin > 0) wb = whites.at(float(w.kelvin)); else if (!w.locked) wb = whites.next(m);
                if (lens.focuses) {
                    if (w.distance >= 0) focus.hold(int(lens.farthest + w.distance * (lens.nearest - lens.farthest)));
                    else if (!w.locked) {
                        focus.free();
                        const bool was = focus.searching();
                        // A film may not lose its focus to look for a better one, unless it was asked to.
                        if (was || !filming) focus.next(m.detail);
                        if (!was && focus.searching() && spot) { spot.reset(); focusBox = { 0.36f, 0.36f, 0.28f, 0.28f }; }
                    }
                    source->focus(focus.position());
                }
            }

            // ── The live picture ────────────────────────────────────────────
            const bool film = w.mode == QLatin1String("video");
            // A film of 4K has no pixels to spare around it: there the lens steadies alone.
            const float room = film && w.steady && !fine && !slow ? 0.05f : 0;
            auto s = std::make_shared<Shown>();
            s->raw = r; s->serial = ++serial;
            s->lookAsked = w.lookAsked;
            Live &l = s->live;
            l.wb = wb; l.ccm = lens.ccm; l.look = w.cube; l.strength = float(w.strength);
            l.rotate = lens.rotate; l.mirror = lens.mirror;
            l.crop = cropOf(w, lens, r.view.width, r.view.height, room);
            const Steady::Shift shift = steady.next(m, 0.05f);
            s->place = steady.place();
            // As it was measured last, where two frames were not taken alike.
            const float gained = before ? float(std::sqrt(r.taken.gain / before->raw.taken.gain)) : 1;
            const float fresh = before && !pass && about(r.taken.us, before->raw.taken.us, 0.01) && about(r.taken.gain, before->raw.taken.gain, 0.01) ? noise(before->raw.view, r.view) : 0;
            s->noise = !before ? fresh : fresh > 0 ? (before->noise > 0 ? before->noise + 0.2f * (fresh - before->noise) : fresh) : before->noise * gained;
            restless += 0.1 * (std::hypot(shift.x, shift.y) - restless);
            if (room > 0) { l.crop.x = std::clamp(l.crop.x + shift.x, 0.f, 1 - l.crop.w); l.crop.y = std::clamp(l.crop.y + shift.y, 0.f, 1 - l.crop.h); }
            double toneEv = ev;
            rime::look(m, 0, l, nullptr);
            if (spot) {
                // The place that was touched comes out as bright as a whole picture would; the tone of the rest goes with it.
                double logs = 0; int n = 0;
                for (int y = 0; y < Measured::kH; y++) for (int x = 0; x < Measured::kW; x++) {
                    const float px = (float(x) + 0.5f) / Measured::kW, py = (float(y) + 0.5f) / Measured::kH;
                    if (px < spot->x || py < spot->y || px > spot->x + spot->w || py > spot->y + spot->h) continue;
                    logs += std::log(double(l.around[size_t(y * Measured::kW + x)]) + 1e-4); n++;
                }
                if (n) toneEv += std::clamp(std::log2(0.19 / (std::exp(logs / n) * double(l.tone.gain) * std::sqrt(double(l.tone.lift)))), -2.0, 2.0);
            }
            rime::look(m, float(toneEv), l, before ? &before->live : nullptr);
            before = s;
            {
                const std::lock_guard held(m_lock);
                m_shown = s;
                if (slow && m_film) { m_undrawn.push_back(s); if (m_undrawn.size() > 6) m_undrawn.pop_front(); } else m_undrawn.clear();
            }
            QMetaObject::invokeMethod(this, &RimeCamera::frame, Qt::QueuedConnection);

            // ── Photos ──────────────────────────────────────────────────────
            if (!takes.empty()) {
                const std::shared_ptr<Take> t = takes.front();
                if (!planned) {
                    planned = true;
                    plan(*t, w, lens, l, r, light, toneEv, restless < 0.0015);
                    if (t->lit) { t->wanted = std::min(t->wanted, std::max(1, int(200000 / std::max(r.taken.us, 33000.0)))); t->extra = 0; t->longer.reset(); }
                    if (t->with) { asked = *t->with; source->expose(asked); }
                    else if (!t->lit) {
                        // The moment was before the finger came down: frames from then count, if nothing was changing.
                        for (const Raw &o : ring) if (t->got < t->wanted - 1 && about(o.taken.light(), r.taken.light(), 0.02) && about(o.taken.us, r.taken.us, 0.02) && o.focus == r.focus && r.ns - o.ns < 400000000) { keep(t, o, false); t->got++; }
                    }
                    ring.clear();
                    t->from = r.ns;
                    QMetaObject::invokeMethod(this, &RimeCamera::took, Qt::QueuedConnection);
                }
                const std::optional<Exposure> want = t->got >= t->wanted ? t->longer : t->with;
                const bool fits = !want || (about(r.taken.us, want->us, 0.05) && about(r.taken.gain, want->gain, 0.08));
                if (fits && double(r.ns - t->from) * 1e-9 >= t->every * t->got) {
                    t->got++; t->patience = 0;
                    const bool last = t->got >= t->wanted + t->extra;
                    keep(t, r, last);
                    if (!last && t->got == t->wanted) { asked = *t->longer; source->expose(asked); }
                    progress = t->slow ? double(t->got) / (t->wanted + t->extra) : -1;
                    if (last) { takes.pop_front(); planned = false; progress = -1; QMetaObject::invokeMethod(this, &RimeCamera::caught, Qt::QueuedConnection); }
                } else if (!fits && ++t->patience > 20) {
                    // The sensor won't take that exposure: with what there is.
                    keep(t, r, true); takes.pop_front(); planned = false; progress = -1;
                    QMetaObject::invokeMethod(this, &RimeCamera::caught, Qt::QueuedConnection);
                }
            } else {
                const size_t most = slow && filming ? 0 : std::min<size_t>(source->spare() / 2, 6);
                ring.push_back(r);
                while (ring.size() > most) ring.pop_front();
            }

            // ── For the screen, not at every frame ──────────────────────────
            if (r.ns - toldAt > 100000000 || progress >= 0) {
                toldAt = r.ns;
                Said a;
                a.ready = true; a.settled = meter.settled(); a.focused = !lens.focuses || focus.found(); a.focusing = lens.focuses && focus.searching() && w.distance < 0; a.held = spot.has_value();
                a.shutter = r.taken.us; a.iso = r.taken.gain * lens.lens.baseIso; a.dark = a.iso >= 800 || light > r.taken.light() * 1.6; a.kelvin = w.kelvin > 0 ? w.kelvin : double(whites.kelvin());
                a.distance = lens.nearest != lens.farthest ? double(r.focus - lens.farthest) / (lens.nearest - lens.farthest) : 0;
                a.progress = progress;
                if (w.counting) {
                    std::array<int, 40> h{};
                    for (size_t i = 0; i < m.cells.size(); i++) {
                        const auto c = rime::shown(coloured({ m.cells[i].r, m.cells[i].g, m.cells[i].b }, l), l.around[i], l);
                        h[size_t(std::clamp(int((0.2126f * c[0] + 0.7152f * c[1] + 0.0722f * c[2]) * 40), 0, 39))]++;
                    }
                    const int top = std::max(*std::max_element(h.begin(), h.end()), 1);
                    for (int v : h) a.histogram << double(v) / top;
                }
                tell(a);
            }
            if (w.tiles && w.all && (r.ns - tilesAt > 350000000 || tiled != w.all.get())) {
                tilesAt = r.ns; tiled = w.all.get();
                Live plain = l; plain.look.reset();
                // As tall as they are shown; the looks are put on afterwards, one after the other.
                const int64_t began = std::chrono::steady_clock::now().time_since_epoch().count();
                const std::vector<uint32_t> base = small(r.view, plain, 72, 96);
                QHash<QString, QImage> tiles;
                for (const auto &[id, look] : *w.all) {
                    QImage i(72, 96, QImage::Format_RGBA8888);
                    for (int y = 0; y < 96; y++) {
                        uchar *d = i.scanLine(y);
                        for (int x = 0; x < 72; x++, d += 4) {
                            const uint32_t v = base[size_t(y * 72 + x)];
                            float c[3] = { float(v & 255) / 255, float(v >> 8 & 255) / 255, float(v >> 16 & 255) / 255 };
                            if (look && look->cube.n) look->cube.apply(c[0], c[1], c[2]);
                            for (int k = 0; k < 3; k++) d[k] = uchar(std::clamp(c[k], 0.f, 1.f) * 255 + 0.5f);
                            d[3] = 255;
                        }
                    }
                    tiles.insert(id, i);
                }
                { const std::lock_guard held(m_lock); m_tiles.swap(tiles); }
                m_tilesTook = float(std::chrono::steady_clock::now().time_since_epoch().count() - began) / 1e6f;
                QMetaObject::invokeMethod(this, &RimeCamera::tilesChanged, Qt::QueuedConnection);
            }
        } catch (const std::exception &e) {
            close();
            source.reset();
            say(QString::fromUtf8(e.what()));
            // Another app may have it for the moment.
            std::unique_lock held(m_lock);
            m_wake.wait_for(held, std::chrono::milliseconds(1500), [&] { return m_quit || !m_want.active; });
        }
    }
    close();
}

// ── Bursts, to disk and to photos ───────────────────────────────────────────
void RimeCamera::keep(const std::shared_ptr<Take> &t, const Raw &r, bool last)
{
    { const std::lock_guard held(m_pageLock); m_pages.push_back({ t, r, last }); }
    m_pageWake.notify_all();
}

void RimeCamera::write()
{
    for (;;) {
        Page p;
        {
            std::unique_lock held(m_pageLock);
            const auto quit = [this] { const std::lock_guard h(m_lock); return m_quit; };
            m_pageWake.wait(held, [&] { return !m_pages.empty() || quit(); });
            if (m_pages.empty()) return;
            p = std::move(m_pages.front()); m_pages.pop_front();
        }
        Take &t = *p.take;
        if (p.raw && !t.failed) {
            if (t.frames.isEmpty()) QDir().mkpath(t.dir);
            const QString name = QStringLiteral("frame-%1.raw").arg(t.frames.size(), 2, 10, QLatin1Char('0'));
            QFile f(t.dir + QLatin1Char('/') + name);
            const qint64 size = qint64(p.raw.view.stride) * p.raw.view.height;
            t.failed = !f.open(QIODevice::WriteOnly) || f.write(reinterpret_cast<const char *>(p.raw.data.get()), size) != size || !f.flush();
            t.frames << QJsonObject{ { QStringLiteral("file"), name }, { QStringLiteral("exposure_us"), p.raw.taken.us }, { QStringLiteral("gain"), p.raw.taken.gain } };
            p.raw = {};
        }
        if (!p.last) continue;
        QString wrong;
        if (t.failed) wrong = QStringLiteral("There isn't enough room for the photo.");
        else if (t.frames.isEmpty()) wrong = QStringLiteral("The camera closed before the photo was taken.");
        else {
            t.about[QStringLiteral("frames")] = t.frames;
            const auto put = [&](const char *name, const QJsonObject &o) { QFile f(t.dir + QLatin1Char('/') + QLatin1String(name)); const QByteArray d = QJsonDocument(o).toJson(QJsonDocument::Compact); return f.open(QIODevice::WriteOnly) && f.write(d) == d.size() && f.flush(); };
            // The description last: a burst with one is whole.
            if (!put("job.json", { { QStringLiteral("photo"), t.photo }, { QStringLiteral("args"), QJsonArray::fromStringList(t.args) } }) || !put("burst.json", t.about)) wrong = QStringLiteral("There isn't enough room for the photo.");
        }
        if (!wrong.isEmpty()) QDir(t.dir).removeRecursively();
        const Developing d{ t.dir, t.photo, t.args };
        QMetaObject::invokeMethod(this, [this, d, wrong] {
            for (qsizetype i = 0; i < m_jobs.size(); i++) if (m_jobs[i].photo == d.photo) { if (wrong.isEmpty()) m_jobs[i] = d; else m_jobs.removeAt(i); break; }
            if (!wrong.isEmpty()) { emit failed(wrong); emit developed(); }
            develop();
        }, Qt::QueuedConnection);
    }
}

void RimeCamera::develop()
{
    if (m_busy || m_jobs.isEmpty() || m_jobs.first().dir.isEmpty()) return;
    m_busy = true;
    const Developing d = m_jobs.first();
    QDir().mkpath(folder());
    { QFile f(d.dir + QStringLiteral("/tried")); std::ignore = f.open(QIODevice::WriteOnly); }
    auto *p = new QProcess(this);
    p->setProcessChannelMode(QProcess::SeparateChannels);
    const auto done = [this, p, d](bool well) {
        p->deleteLater();
        if (!well) { qWarning("rime-photo: %s", p->readAllStandardError().trimmed().constData()); QDir(d.dir).removeRecursively(); }
        m_busy = false; m_jobs.removeFirst();
        if (well) emit saved(d.photo, QStringLiteral("photo")); else emit failed(QStringLiteral("The photo couldn't be made."));
        emit developed();
        develop();
    };
    connect(p, &QProcess::finished, this, [done, d](int code, QProcess::ExitStatus s) { done(s == QProcess::NormalExit && code == 0 && QFile::exists(d.photo)); });
    connect(p, &QProcess::errorOccurred, this, [done](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) done(false); });
    p->start(qEnvironmentVariable("RIME_PHOTO", QStringLiteral("rime-photo")), QStringList{ QStringLiteral("develop"), d.dir, QStringLiteral("--remove") } + d.args);
}

// While something is filmed, taken or saved the phone doesn't fall asleep, its screen doesn't dim or lock (a locked phone
// stops the film), and the app isn't closed for its memory: rime-memory spares whatever holds off sleep. The lock
// goes when its helper's input ends, which it does with this app too, however that ends.
void RimeCamera::hold()
{
    const bool busy = m_film || m_unsaved > 0 || !m_jobs.isEmpty();
    if (busy == bool(m_hold)) return;
    if (!busy) { QProcess *p = m_hold; m_hold.clear(); p->closeWriteChannel(); return; }
    auto *p = new QProcess(this);
    m_hold = p;
    p->setStandardOutputFile(QProcess::nullDevice());
    connect(p, &QProcess::finished, p, &QObject::deleteLater);
    connect(p, &QProcess::errorOccurred, p, [p](QProcess::ProcessError e) { if (e == QProcess::FailedToStart) p->deleteLater(); });
    p->start(QStringLiteral("systemd-inhibit"), { QStringLiteral("--what=sleep:idle"), QStringLiteral("--mode=block"), QStringLiteral("--who=Camera"), QStringLiteral("--why=A film or photo is being saved"), QStringLiteral("cat") });
}

// Photos that were not finished when the app was closed. One that was tried already broke the maker, and is let go.
void RimeCamera::leftovers()
{
    if (!m_film && m_closing.empty()) for (const QFileInfo &i : QDir(folder()).entryInfoList({ QStringLiteral("*.mp4.part") }, QDir::Files)) QFile::remove(i.absoluteFilePath());
    const QFileInfoList dirs = QDir(cacheDir()).entryInfoList({ QStringLiteral("burst-*") }, QDir::Dirs | QDir::NoDotAndDotDot, QDir::Name);
    for (const QFileInfo &i : dirs) {
        const QString dir = i.absoluteFilePath();
        if (std::any_of(m_jobs.cbegin(), m_jobs.cend(), [&](const Developing &d) { return QStringLiteral("burst-") + QFileInfo(d.photo).completeBaseName() == i.fileName(); })) continue;
        QFile job(dir + QStringLiteral("/job.json"));
        const QJsonObject o = job.open(QIODevice::ReadOnly) ? QJsonDocument::fromJson(job.readAll()).object() : QJsonObject();
        QStringList args; for (const auto &a : o[QStringLiteral("args")].toArray()) args << a.toString();
        const QString tried = dir + QStringLiteral("/tried");
        if (!QFile::exists(dir + QStringLiteral("/burst.json")) || args.isEmpty()) { QDir(dir).removeRecursively(); continue; }
        if (QFile::exists(tried)) { QFile f(dir + QStringLiteral("/again")); if (f.exists()) { QDir(dir).removeRecursively(); continue; } std::ignore = f.open(QIODevice::WriteOnly); }
        m_jobs.append({ dir, o[QStringLiteral("photo")].toString(), args });
    }
    if (!m_jobs.isEmpty()) { emit developed(); develop(); }
}

// ── Films ───────────────────────────────────────────────────────────────────
bool RimeCamera::startFilm()
{
    if (m_film || !m_said.ready) return false;
    FilmSettings s;
    s.path = freshName(".mp4").toStdString();
    const bool lying = m_want.turn == 90 || m_want.turn == 270;
    // As fine as 1080p allows, in the steps every encoder takes.
    const float r = ratio(m_want.filmAspect);
    const auto step = [](float v) { return int(std::lround(v / 8)) * 8; };
    const int across = r >= 1.77f ? 1920 : step(1080 * r), down = r > 1.78f ? step(1920 / r) : 1080;
    s.width = lying ? across : down; s.height = lying ? down : across; s.turn = m_want.turn;
    s.every = std::clamp(m_want.lapse, 1, 120);
    std::shared_ptr<const Shown> live = shown();
    const bool fine = isFine(m_want, m_finest) && live;
    if (fine) {
        // As the sensor lies, which is the only way the encoder takes 4K: a player turns it.
        s.width = 3840; s.height = 2160;
        s.shown = (live->live.rotate + m_want.turn) % 360; s.turn = (m_want.turn - s.shown + 360) % 360;
    }
    // A time lapse leaves most of them out anyway.
    s.fps = m_want.rate >= 60 && s.every == 1 && !fine ? 60 : 30;
    if (!fine && isSlow(m_want, m_quickest)) { s.fps = 30; s.slow = 4; }
    if (m_sound && s.every == 1 && s.slow == 1) s.channels = std::clamp(m_sound->channels(), 0, 2);
    s.ffmpeg = qEnvironmentVariable("RIME_FFMPEG", QStringLiteral("ffmpeg")).toStdString();
    s.encoder = encoder().toStdString();
    try {
        auto f = std::make_shared<Film>(s);
        auto h = std::make_shared<Hearing>();
        h->film = f; h->channels = s.channels;
        if (s.channels) {
            h->mic = micId(m_sound->from());
            if (m_want.matching) h->guess = m_want.lates.value(h->mic).toDouble() * 1e-3;
            m_sound->beside(m_want.matching);
        }
        const std::lock_guard held(m_lock);
        m_film = f; m_hearing = s.channels ? h : nullptr;
    } catch (const std::exception &e) { emit failed(QString::fromUtf8(e.what())); return false; }
    emit filmed(); emit told();
    return true;
}

void RimeCamera::stopFilm()
{
    std::shared_ptr<Film> f;
    std::shared_ptr<Hearing> h;
    { const std::lock_guard held(m_lock); f = std::exchange(m_film, nullptr); h = std::exchange(m_hearing, nullptr); if (f) m_ended = h; }
    if (!f) return;
    if (h) m_sound->beside(false);
    m_unsaved++;
    m_closing.emplace_back([this, f, h] {
        if (h) {
            const auto settle = [&] { const std::lock_guard held(h->lock); f->late(h->wrong()); };
            settle();
            for (int i = 0; i < 80 && !f->heardAll(); i++) { std::this_thread::sleep_for(std::chrono::milliseconds(20)); settle(); }
            { const std::lock_guard held(m_lock); if (m_ended == h) m_ended = nullptr; }
            const std::lock_guard held(h->lock);
            if (const auto found = h->match.late()) QMetaObject::invokeMethod(this, [this, mic = h->mic, ms = qRound(*found * 1000)] {
                QVariantMap l = m_want.lates; l.insert(mic, ms); setLates(l);
            }, Qt::QueuedConnection);
        }
        const std::string wrong = f->finish();
        const QString path = QString::fromStdString(f->settings().path), why = QString::fromStdString(wrong);
        QMetaObject::invokeMethod(this, [this, path, why] { m_unsaved--; hold(); if (why.isEmpty()) emit saved(path, QStringLiteral("film")); else { qWarning("film: %s", qPrintable(why)); emit failed(QStringLiteral("The film couldn't be saved.")); } }, Qt::QueuedConnection);
    });
    emit filmed(); emit told();
    after();
}
