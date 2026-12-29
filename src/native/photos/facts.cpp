#include "facts.h"
#include <QDateTime>
#include <QFile>
#include <QHash>
#include <QImageReader>
#include <QTimeZone>
#include <QtEndian>
#include <array>
#include <cmath>
#include <cstring>

Kind kindOf(const QString &path)
{
    static const QHash<QString, Kind> kinds = [] {
        QHash<QString, Kind> h;
        for (const char *e : { "jpg", "jpeg", "png", "webp", "gif", "heic", "heif", "avif", "jxl", "bmp", "tif", "tiff" }) h.insert(QString::fromLatin1(e), Kind::Photo);
        for (const char *e : { "dng", "arw", "cr2", "cr3", "nef", "raf", "orf", "rw2" }) h.insert(QString::fromLatin1(e), Kind::Raw);
        for (const char *e : { "mp4", "mov", "m4v", "mkv", "webm", "3gp", "avi" }) h.insert(QString::fromLatin1(e), Kind::Film);
        return h;
    }();
    return kinds.value(path.section(u'/', -1).section(u'.', 1).section(u'.', -1).toLower(), Kind::None);
}

namespace {

// A TIFF: what EXIF is written as, and what most raw photos are. Every offset comes from the file, so each is checked.
class Tiff {
public:
    explicit Tiff(QByteArrayView b) : m_b(b)
    {
        if (b.size() < 8) return;
        m_big = b[0] == 'M';
        if (!m_big && b[0] != 'I') return;
        m_ok = u16(2) == 42;
    }
    bool ok() const { return m_ok; }
    quint32 first() const { return u32(4); }
    // The value of a number, or where longer ones are. false when the entry isn't there.
    bool find(quint32 dir, quint16 tag, quint32 &value, quint32 *count = nullptr) const
    {
        if (dir == 0 || dir + 2 > quint64(m_b.size())) return false;
        const int n = u16(dir);
        for (int i = 0; i < n; i++) {
            const quint64 at = quint64(dir) + 2 + 12 * quint64(i);
            if (at + 12 > quint64(m_b.size())) return false;
            if (u16(at) != tag) continue;
            const quint16 type = u16(at + 2);
            if (count) *count = u32(at + 4);
            value = type == 3 ? u16(at + 8) : u32(at + 8);
            return true;
        }
        return false;
    }
    QByteArray text(quint32 dir, quint16 tag) const
    {
        quint32 at = 0, n = 0;
        if (!find(dir, tag, at, &n) || n < 5 || n > 64 || quint64(at) + n > quint64(m_b.size())) return {};
        QByteArray out(m_b.data() + at, n);
        out.truncate(qstrnlen(out.constData(), out.size()));
        return out;
    }

private:
    quint16 u16(quint64 at) const { return at + 2 > quint64(m_b.size()) ? 0 : m_big ? qFromBigEndian<quint16>(m_b.data() + at) : qFromLittleEndian<quint16>(m_b.data() + at); }
    quint32 u32(quint64 at) const { return at + 4 > quint64(m_b.size()) ? 0 : m_big ? qFromBigEndian<quint32>(m_b.data() + at) : qFromLittleEndian<quint32>(m_b.data() + at); }
    QByteArrayView m_b;
    bool m_big = false, m_ok = false;
};

qint64 when(const Tiff &t, quint32 exif)
{
    QByteArray at = t.text(exif, 0x9003);           // DateTimeOriginal
    if (at.isEmpty()) at = t.text(t.first(), 0x0132);
    QDateTime d = QDateTime::fromString(QString::fromLatin1(at), QStringLiteral("yyyy:MM:dd HH:mm:ss"));
    if (!d.isValid()) return 0;
    // Its offset from UTC, or else this phone's own zone: a day on the screen is the day it was there.
    const QByteArray off = t.text(exif, 0x9011);
    if (off.size() == 6) {
        const int s = (off.mid(1, 2).toInt() * 60 + off.mid(4, 2).toInt()) * 60;
        if (s <= 14 * 3600) d.setTimeZone(QTimeZone::fromSecondsAheadOfUtc(off[0] == '-' ? -s : s));
    }
    return d.toMSecsSinceEpoch();
}

int fromTiff(QByteArrayView b, Facts &f)
{
    const Tiff t(b);
    if (!t.ok()) return 1;
    quint32 exif = 0, way = 1;
    t.find(t.first(), 0x8769, exif);
    t.find(t.first(), 0x0112, way);
    f.taken = when(t, exif);
    return int(way);
}

void fromJpeg(QFile &file, Facts &f)
{
    const auto pair = [](const char *p) { return uchar(p[0]) << 8 | uchar(p[1]); };
    int way = 1;
    qint64 at = 2;
    char m[9];
    for (int i = 0; i < 200 && file.seek(at); i++) {
        if (file.read(m, 9) < 9 || uchar(m[0]) != 0xff) break;
        const uchar mark = uchar(m[1]);
        if (mark == 0xff) { at++; continue; }
        const int length = pair(m + 2);
        if (mark == 0xe1 && f.taken == 0) {
            file.seek(at + 4);
            const QByteArray exif = file.read(qMin(length, 65533));
            if (exif.startsWith(QByteArrayView("Exif\0", 5))) way = fromTiff(QByteArrayView(exif).sliced(qMin(qsizetype(6), exif.size())), f);
        }
        if (mark >= 0xc0 && mark <= 0xcf && mark != 0xc4 && mark != 0xc8 && mark != 0xcc) {
            f.height = pair(m + 5); f.width = pair(m + 7);
            break;
        }
        if (mark == 0xda || length < 2) break;
        at += 2 + length;
    }
    if (way >= 5 && way <= 8) std::swap(f.width, f.height);
}

// An MP4 or MOV is boxes in boxes. moov may be after hours of film: its place is found by jumping over the rest.
void fromMp4(QFile &file, Facts &f)
{
    const auto box = [&](qint64 at, qint64 end, qint64 &size, qint64 &head, QByteArray &name) {
        if (at + 8 > end || !file.seek(at)) return false;
        const QByteArray b = file.read(16);
        if (b.size() < 8) return false;
        size = qFromBigEndian<quint32>(b.constData()); name = b.mid(4, 4); head = 8;
        if (size == 1 && b.size() == 16) { size = qint64(qFromBigEndian<quint64>(b.constData() + 8)); head = 16; }
        else if (size == 0) size = end - at;
        return size >= head && at + size <= end;
    };
    std::array<std::pair<qint64, qint64>, 8> stack;
    int deep = 0;
    stack[0] = { 0, file.size() };
    for (int i = 0; i < 400 && deep >= 0; i++) {
        auto &[at, end] = stack[size_t(deep)];
        qint64 size = 0, head = 0; QByteArray name;
        if (!box(at, end, size, head, name)) { deep--; continue; }
        const qint64 in = at + head, out = at + size;
        at = out;
        if ((name == "moov" || name == "trak") && deep < 6) { stack[size_t(++deep)] = { in, out }; continue; }
        if (name == "mvhd") {
            file.seek(in); const QByteArray b = file.read(32);
            if (b.size() < 32) continue;
            const bool wide = b[0] == 1;
            const quint64 made = wide ? qFromBigEndian<quint64>(b.constData() + 4) : qFromBigEndian<quint32>(b.constData() + 4);
            const quint32 scale = qFromBigEndian<quint32>(b.constData() + (wide ? 20 : 12));
            const quint64 length = wide ? qFromBigEndian<quint64>(b.constData() + 24) : qFromBigEndian<quint32>(b.constData() + 16);
            if (scale > 0) f.seconds = int(qMin<quint64>((length + scale / 2) / scale, 360000));
            // Counted from 1904. Many leave it at nothing.
            if (made > 2082844800u && made < 2082844800u + 4102444800u) f.taken = qint64(made - 2082844800u) * 1000;
        }
        if (name == "tkhd" && f.width == 0) {
            file.seek(in); const QByteArray b = file.read(96);
            const int m = b.size() > 0 && b[0] == 1 ? 52 : 40;
            if (b.size() < m + 44) continue;
            const auto part = [&](int k) { return qFromBigEndian<qint32>(b.constData() + m + 4 * k); };
            f.width = part(9) >> 16; f.height = part(10) >> 16;
            if (std::abs(part(1)) > std::abs(part(0))) std::swap(f.width, f.height);     // turned a quarter
        }
    }
}

}

Facts factsOf(const QString &path, Kind kind)
{
    Facts f;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) return f;
    const QByteArray start = file.peek(16);
    if (kind == Kind::Film) {
        if (start.mid(4, 4) == "ftyp") fromMp4(file, f);
    } else if (start.startsWith("\xff\xd8")) {
        fromJpeg(file, f);
    } else {
        int way = 1;
        const bool tiff = start.startsWith("II*") || start.startsWith(QByteArrayView("MM\0*", 4));
        if (tiff) way = fromTiff(file.peek(256 * 1024), f);
        QImageReader r(path);
        r.setDecideFormatFromContent(true);
        QSize s = r.size();
        if (tiff ? way >= 5 && way <= 8 : r.transformation().testFlag(QImageIOHandler::TransformationRotate90)) s.transpose();
        if (s.isValid()) { f.width = s.width(); f.height = s.height(); }
    }
    if (f.width < 0 || f.height < 0 || f.width > 100000 || f.height > 100000) f.width = f.height = 0;
    return f;
}
