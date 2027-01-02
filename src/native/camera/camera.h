// The camera as the app sees it (Rime.Camera, for QML). The sensor is looked
// after by a thread of its own; photos are made by rime-photo and films are
// written by ffmpeg, both processes of their own.
#pragma once
#include "film.h"
#include "live.h"
#include "match.h"
#include "sound.h"
#include "source.h"
#include <QHash>
#include <QImage>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QSet>
#include <QThreadPool>
#include <QTimer>
#include <QVariant>
#include <atomic>
#include <condition_variable>
#include <deque>
#include <mutex>
#include <thread>
#include <utility>

namespace rime {
struct Shown { Raw raw; Live live; int64_t lookAsked = 0; uint32_t serial = 0; float noise = 0; Steady::Shift place; };
}

class RimeCamera : public QObject
{
    Q_OBJECT
    // ── What the app wants ──
    Q_PROPERTY(bool active READ active WRITE setActive NOTIFY changed)                  // false lets go of the sensor and stops everything
    Q_PROPERTY(bool front READ front WRITE setFront NOTIFY changed)
    Q_PROPERTY(qreal zoom READ zoom WRITE setZoom NOTIFY changed)                       // against the main camera; under 1 is the wide one
    Q_PROPERTY(QString mode READ mode WRITE setMode NOTIFY changed)                     // photo, night, long, video, pro
    Q_PROPERTY(QString aspect READ aspect WRITE setAspect NOTIFY changed)               // of photos: 4:3, 1:1, any two numbers
    Q_PROPERTY(QString filmAspect READ filmAspect WRITE setFilmAspect NOTIFY changed)
    Q_PROPERTY(QString look READ look WRITE setLook NOTIFY changed)
    Q_PROPERTY(qreal strength READ strength WRITE setStrength NOTIFY changed)
    Q_PROPERTY(qreal ev READ ev WRITE setEv NOTIFY changed)
    Q_PROPERTY(qreal shutter READ shutter WRITE setShutter NOTIFY changed)              // microseconds, 0 by itself
    Q_PROPERTY(qreal iso READ iso WRITE setIso NOTIFY changed)                          // 0 by itself
    Q_PROPERTY(qreal kelvin READ kelvin WRITE setKelvin NOTIFY changed)                 // 0 by itself
    Q_PROPERTY(qreal distance READ distance WRITE setDistance NOTIFY changed)           // 0 far to 1 near, -1 by itself
    Q_PROPERTY(bool locked READ locked WRITE setLocked NOTIFY changed)                  // light and focus stay as they are
    Q_PROPERTY(QString raw READ raw WRITE setRaw NOTIFY changed)                        // a DNG beside each photo: "", "merged" or "sensor"
    Q_PROPERTY(QString format READ format WRITE setFormat NOTIFY changed)               // of photos, one of `formats`
    Q_PROPERTY(QStringList formats READ formats NOTIFY told)
    Q_PROPERTY(bool trails READ trails WRITE setTrails NOTIFY changed)                  // long: light trails, not smooth water
    Q_PROPERTY(int seconds READ seconds WRITE setSeconds NOTIFY changed)                // long: how long
    Q_PROPERTY(bool steady READ steady WRITE setSteady NOTIFY changed)                  // film: the shake taken out
    Q_PROPERTY(int rate READ rate WRITE setRate NOTIFY changed)                         // film: pictures a second, 30, 60 or 120
    Q_PROPERTY(int lines READ lines WRITE setLines NOTIFY changed)                      // film: 1080, or 2160 where finest says so
    Q_PROPERTY(int finest READ finest CONSTANT)
    Q_PROPERTY(int quickest READ quickest CONSTANT)                                     // film: the highest rate there is; 120 is played four times slower
    Q_PROPERTY(int lapse READ lapse WRITE setLapse NOTIFY changed)                      // film: 1, or that many times faster
    Q_PROPERTY(int turn READ turn WRITE setTurn NOTIFY changed)                         // how the phone is held: 0, 90, 180, 270
    Q_PROPERTY(bool tiles READ tiles WRITE setTiles NOTIFY changed)                     // small pictures of every look
    Q_PROPERTY(bool counting READ counting WRITE setCounting NOTIFY changed)            // the histogram
    Q_PROPERTY(bool hearing READ hearing WRITE setHearing NOTIFY changed)               // the microphone is on: for films only
    Q_PROPERTY(QString mic READ mic WRITE setMic NOTIFY changed)                        // "" the usual one, "off" none
    Q_PROPERTY(int micShift READ micShift WRITE setMicShift NOTIFY changed)             // milliseconds the sound comes late, beyond what PipeWire knows
    Q_PROPERTY(bool matching READ matching WRITE setMatching NOTIFY changed)            // film: how late an outside microphone is, found out with the phone's own
    Q_PROPERTY(QVariantMap lates READ lates WRITE setLates NOTIFY changed)              // what was found last, in milliseconds, by microphone
    // ── What it says ──
    Q_PROPERTY(bool ready READ ready NOTIFY told)
    Q_PROPERTY(QString error READ error NOTIFY told)
    Q_PROPERTY(QVariantList lenses READ lenses NOTIFY told)
    Q_PROPERTY(QVariantMap now READ now NOTIFY told)                                    // shutter, iso, kelvin, distance, settled, focused, focusing, dark
    Q_PROPERTY(QVariantList histogram READ histogram NOTIFY told)
    Q_PROPERTY(qreal progress READ progress NOTIFY told)                                // of a photo that takes a while; -1 when none
    Q_PROPERTY(int developing READ developing NOTIFY developed)                         // photos being made
    Q_PROPERTY(bool filming READ filming NOTIFY filmed)
    Q_PROPERTY(qreal filmed READ filmedSeconds NOTIFY told)
    Q_PROPERTY(int late READ late NOTIFY told)
    Q_PROPERTY(QVariantList looks READ looks NOTIFY looksChanged)                       // id, name, own (it can be taken away), pack
    Q_PROPERTY(bool adding READ adding NOTIFY looksChanged)                             // looks are being read out of a file
    Q_PROPERTY(QVariantList mics READ mics NOTIFY micsChanged)                         // id, title, channels, rate, bluetooth, normal, outside
    Q_PROPERTY(QVariantMap level READ level NOTIFY levelChanged)                        // left, right, channels
    Q_PROPERTY(QString folder READ folder CONSTANT)
public:
    explicit RimeCamera(QObject *parent = nullptr);
    ~RimeCamera() override;

    struct Want {
        bool active = false, front = false, locked = false, trails = false, steady = true, matching = true, tiles = false, counting = false, hearing = false;
        qreal zoom = 1, strength = 1, ev = 0, shutter = 0, iso = 0, kelvin = 0, distance = -1;
        int seconds = 4, lapse = 1, rate = 30, lines = 1080, turn = 0, micShift = 0;
        QString mode = QStringLiteral("photo"), aspect = QStringLiteral("4:3"), filmAspect = QStringLiteral("16:9"), raw, format = QStringLiteral("jpg"), look, mic;
        QVariantMap lates;
        std::shared_ptr<const rime::Look> cube;
        int64_t lookAsked = 0;
        std::shared_ptr<const std::vector<std::pair<QString, std::shared_ptr<const rime::Look>>>> all;      // for the tiles
    };
#define RIME_WANT(type, name, setter) type name() const { return m_want.name; } void setter(type v) { if (m_want.name == v) return; { const std::lock_guard held(m_lock); m_want.name = v; } after(); }
    RIME_WANT(bool, active, setActive)
    RIME_WANT(bool, front, setFront)
    RIME_WANT(bool, locked, setLocked)
    RIME_WANT(QString, raw, setRaw)
    RIME_WANT(QString, format, setFormat)
    RIME_WANT(bool, trails, setTrails)
    RIME_WANT(bool, steady, setSteady)
    RIME_WANT(bool, counting, setCounting)
    RIME_WANT(bool, hearing, setHearing)
    RIME_WANT(qreal, strength, setStrength)
    RIME_WANT(qreal, ev, setEv)
    RIME_WANT(qreal, shutter, setShutter)
    RIME_WANT(qreal, iso, setIso)
    RIME_WANT(qreal, kelvin, setKelvin)
    RIME_WANT(qreal, distance, setDistance)
    RIME_WANT(int, seconds, setSeconds)
    RIME_WANT(int, lapse, setLapse)
    RIME_WANT(int, rate, setRate)
    RIME_WANT(int, turn, setTurn)
    RIME_WANT(int, lines, setLines)
    RIME_WANT(int, micShift, setMicShift)
    RIME_WANT(bool, matching, setMatching)
    RIME_WANT(QVariantMap, lates, setLates)
    RIME_WANT(QString, mode, setMode)
    RIME_WANT(QString, aspect, setAspect)
    RIME_WANT(QString, filmAspect, setFilmAspect)
    RIME_WANT(QString, mic, setMic)
#undef RIME_WANT
    bool tiles() const { return m_want.tiles; }
    void setTiles(bool on);
    qreal zoom() const { return m_want.zoom; }
    void setZoom(qreal z);
    QString look() const { return m_want.look; }
    void setLook(const QString &id);

    bool ready() const { return m_said.ready; }
    QString error() const { return m_error; }
    QVariantList lenses() const { return m_lenses; }
    QVariantMap now() const;
    QVariantList histogram() const { return m_said.histogram; }
    qreal progress() const { return m_said.progress; }
    QStringList formats() const { return m_formats; }
    int developing() const { return int(m_jobs.size()); }
    bool filming() const { return bool(m_film); }
    qreal filmedSeconds() const { return m_film ? m_film->seconds() / m_film->settings().slow : 0; }
    int late() const { return m_film ? m_film->late() : 0; }
    QVariantList looks() const { return m_looks; }
    bool adding() const { return m_adding > 0; }
    QVariantList mics() const { return m_mics; }
    QVariantMap level() const { return m_level; }
    QString folder() const;
    int finest() const { return m_finest; }
    int quickest() const { return m_quickest; }

    Q_INVOKABLE void shoot(bool lit = false);       // lit: by a light that should be out again soon, so only a few frames
    Q_INVOKABLE void lookAt(qreal x, qreal y);      // focus and light by this place on the live picture, 0 to 1
    Q_INVOKABLE void lookAround();                  // by itself again
    Q_INVOKABLE bool startFilm();
    Q_INVOKABLE void stopFilm();
    Q_INVOKABLE void addLooks(const QString &file);        // a .cube, a folder of them or a .zip; looksAdded or notAdded says how it went
    Q_INVOKABLE void removeLook(const QString &id);
    Q_INVOKABLE void removePack(const QString &pack);
    void showTile(const QString &look, int by);            // one more, or one less, place shows this look's small picture
    QImage tile(const QString &look) const;
    Q_INVOKABLE qreal tilesTook() const { return double(m_tilesTook); }

    // For the view, from the drawing thread.
    std::shared_ptr<const rime::Shown> shown() const;
    // Every frame of a slow film since the last call, the oldest first; empty otherwise.
    std::deque<std::shared_ptr<const rime::Shown>> undrawn() { const std::lock_guard held(m_lock); return std::exchange(m_undrawn, {}); }
    std::shared_ptr<rime::Film> film() const { const std::lock_guard held(m_lock); return m_film; }

signals:
    void changed(); void told(); void developed(); void filmed(); void looksChanged(); void micsChanged(); void levelChanged(); void tilesChanged();
    void frame();
    void caught();                                  // its last frame is there: a light may go out
    void took();                                    // the moment the picture was taken: blink now
    void saved(const QString &path, const QString &kind);      // photo or film
    void failed(const QString &why);
    void looksAdded(const QVariantMap &what);       // added, same, bad, presets, packs, first
    void notAdded(const QString &why);

private:
    struct Said { bool ready = false, settled = false, focused = false, focusing = false, held = false, dark = false; qreal shutter = 0, iso = 0, kelvin = 0, distance = 0, progress = -1; QVariantList histogram; };
    struct Take;
    struct Developing { QString dir, photo; QStringList args; };
    void after();
    void run();
    void say(const QString &error);
    void keep(const std::shared_ptr<Take> &t, const rime::Raw &r, bool last);
    static void plan(Take &t, const Want &w, const rime::LensInfo &lens, const rime::Live &live, const rime::Raw &r, double needed, qreal toneEv, bool restful);
    void write();
    void develop();
    void leftovers();
    void hold();
    void readLooks();
    void readTiles();
    void readMics();
    void hear(const rime::Sound::Piece &p);
    std::string micName() const;        // of the one that is wanted, for PipeWire
    QString freshName(const char *ending) const;
    void load(const QString &id);

    mutable std::mutex m_lock;
    std::condition_variable m_wake;
    Want m_want;
    struct Ask { bool spot = false, around = false; qreal x = 0, y = 0; std::deque<std::shared_ptr<Take>> takes; } m_ask;      // for the sensor's thread
    std::shared_ptr<const rime::Shown> m_shown;
    std::shared_ptr<rime::Film> m_film;
    // One film's sound. A film that has ended still waits for the sound of its last moments.
    struct Hearing {
        std::shared_ptr<rime::Film> film; int channels = 0; QString mic;
        std::mutex lock;
        rime::Match match;
        double guess = 0, first = 0; bool sure = false;      // seconds: what was taken off from the start, and what it should have been
        double wrong() const { return sure ? first - guess : 0; }
    };
    std::shared_ptr<Hearing> m_hearing, m_ended;
    double m_ownLate = 0;                           // of the phone's own microphone, in seconds
    Said m_saidThere, m_said;
    int m_finest = 1080, m_quickest = 60;
    std::deque<std::shared_ptr<const rime::Shown>> m_undrawn;      // of a slow film: more of them come than the screen shows
    QStringList m_formats{ QStringLiteral("jpg") };
    bool m_quit = false;
    QString m_error;
    QVariantList m_lenses, m_looks, m_mics;
    QHash<QString, QImage> m_tiles;
    // What the small pictures need: who shows which, and coarse tables, read on a thread of their own.
    QHash<QString, int> m_shows;
    QHash<QString, std::shared_ptr<const rime::Look>> m_coarse, m_whole;
    QSet<QString> m_loading;
    QTimer m_tilesSoon;
    int m_adding = 0;
    std::atomic<float> m_tilesTook = 0;             // ms, all of them once
    std::vector<rime::Look> m_builtin;
    std::unique_ptr<rime::Sound> m_sound;
    QVariantMap m_level;
    QTimer m_levelTimer;
    QList<Developing> m_jobs; bool m_busy = false;
    struct Page { std::shared_ptr<Take> take; rime::Raw raw; bool last; };
    std::deque<Page> m_pages; std::condition_variable m_pageWake; std::mutex m_pageLock;
    std::thread m_eye, m_writer;
    std::vector<std::thread> m_closing;             // films being finished
    int m_unsaved = 0;                              // how many of them aren't whole yet
    QPointer<QProcess> m_hold;
    QThreadPool m_reading;                          // last: it is waited for before the rest goes
};
