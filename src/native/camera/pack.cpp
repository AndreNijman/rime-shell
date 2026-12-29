// Looks from outside: a .cube file, a folder of them or a whole .zip, tidied and
// kept as <looks>/<pack>/<name>.cube. It runs in rime-photo, a process of its own
// with a limit on memory and time, because a file from anywhere may be broken.
#include "photo.h"
#include <QBuffer>
#include <QCryptographicHash>
#include <QDir>
#include <QDirIterator>
#include <QFileInfo>
#include <QRegularExpression>
#include <QSaveFile>
#include <private/qzipreader_p.h>
#include <cstdio>
#include <stdexcept>
#include <sys/resource.h>

namespace rime {
namespace {
constexpr qint64 kLargest = 64ll << 20;       // one .cube, as text
constexpr int kMost = 3000;                   // looks in one go
constexpr int kSize = 33;                     // as fine as a look has to be, where that shows no difference

struct Found { QString place, name; Cube cube; bool log = false; };
struct Bag { std::vector<Found> looks; int bad = 0, presets = 0, others = 0; std::string why; };

// "LOG_to_709", "S-Log3", "Cinematic - LOG 07": made for flat pictures, not for finished ones.
bool forLog(const QString &words)
{
    static const QRegularExpression r(QStringLiteral("(^|[^a-z])((s|v|c|d|f|n|j|canon|blackmagic)[- _]?)?log(c|[0-9]*)([^a-z]|$)"), QRegularExpression::CaseInsensitiveOption);
    return r.match(words).hasMatch();
}

// A finished picture's colour as a camera's flat log picture would have it: the
// lights a screen can't show are opened up again, then S-Gamut3.Cine and S-Log3,
// whose curve the other makers' are close to.
void toLog(float &r, float &g, float &b)
{
    float c[3] = { r, g, b };
    for (float &v : c) {
        const float l = v <= 0.04045f ? v / 12.92f : std::pow((v + 0.055f) / 1.055f, 2.4f);
        v = l / (1 - 0.75f * l);
    }
    const float s[3] = { 0.6457f * c[0] + 0.2592f * c[1] + 0.0951f * c[2], 0.0875f * c[0] + 0.7596f * c[1] + 0.1529f * c[2], 0.0370f * c[0] + 0.1293f * c[1] + 0.8337f * c[2] };
    const auto curve = [](float x) { return x >= 0.01125f ? (420 + std::log10((x + 0.01f) / 0.19f) * 261.5f) / 1023 : (x * (171.2102946929f - 95) / 0.01125f + 95) / 1023; };
    r = curve(s[0]); g = curve(s[1]); b = curve(s[2]);
}

Cube baked(const Cube &in, int n, bool log)
{
    Cube out;
    out.n = n; out.rgb.reserve(size_t(n) * size_t(n) * size_t(n) * 3);
    const float top = float(n - 1);
    for (int b = 0; b < n; b++) for (int g = 0; g < n; g++) for (int r = 0; r < n; r++) {
        float c[3] = { float(r) / top, float(g) / top, float(b) / top };
        if (log) toLog(c[0], c[1], c[2]);
        in.apply(c[0], c[1], c[2]);
        out.rgb.insert(out.rgb.end(), c, c + 3);
    }
    return out;
}

// Ready for finished pictures, and no finer than makes a difference: a table of 64 steps is 7 MB of text.
Cube tidy(const Cube &in, bool log)
{
    if (log) return baked(in, std::max(kSize, std::min(in.n, 49)), true);
    if (in.n <= kSize) return in;
    Cube small = baked(in, kSize, false);
    float worst = 0;
    for (int i = 0; i < 4096; i++) {
        const float x = float(i % 16) / 15, y = float(i / 16 % 16) / 15, z = float(i / 256) / 15;
        float a[3] = { x, y, z }, b[3] = { x, y, z };
        in.apply(a[0], a[1], a[2]); small.apply(b[0], b[1], b[2]);
        for (int k = 0; k < 3; k++) worst = std::max(worst, std::fabs(a[k] - b[k]));
    }
    return worst < 0.012f ? small : in;
}

QString cleaned(QString s)
{
    s.replace(QLatin1Char('_'), QLatin1Char(' '));
    QString out;
    for (const QChar c : std::as_const(s)) out += c.isPrint() && c != QLatin1Char('/') && c != QChar::ReplacementCharacter ? c : QLatin1Char(' ');
    out = out.simplified();
    while (out.startsWith(QLatin1Char('.'))) out.remove(0, 1);
    return out.left(60).trimmed();
}

// "Gray (3)" is "Gray 3", and "Night - LOG 07" is "Night 07" now that it is made to fit.
QString titled(QString s, bool log)
{
    static const QRegularExpression in(QStringLiteral("\\s*\\((\\d+)\\)$")), word(QStringLiteral("(^|[^\\p{L}\\d])log(?=$|[^\\p{L}\\d])"), QRegularExpression::CaseInsensitiveOption);
    s.replace(in, QStringLiteral(" \\1"));
    if (log) {
        QString without = s;
        without.replace(word, QStringLiteral("\\1")).replace(QRegularExpression(QStringLiteral("\\s+-\\s*(?=\\d|$)|^\\s*-\\s*")), QStringLiteral(" "));
        without = without.simplified();
        if (!without.isEmpty() && !without.at(0).isDigit()) s = without;
    }
    return s;
}

// "LUT - Teal", "LUT - Rose": what every name in a pack begins with says nothing.
void shorten(std::vector<Found *> &of)
{
    if (of.size() < 3) return;
    static const QRegularExpression cut(QStringLiteral("^.*[^0-9 ]( - | |-)(?=[^ -])"));
    QString same = of[0]->name;
    for (const Found *f : of) { qsizetype i = 0; while (i < same.size() && i < f->name.size() && same[i] == f->name[i]) i++; same.truncate(i); }
    const auto m = cut.match(same + QLatin1Char('x'));
    const qsizetype n = m.hasMatch() ? m.capturedLength() : 0;
    if (n) for (Found *f : of) f->name.remove(0, n);
    // Nothing but numbers would be left: they need their word.
    if (n && std::all_of(of.begin(), of.end(), [](const Found *f) { return f->name.at(0).isDigit(); })) {
        const QString word = same.left(n).section(QStringLiteral(" - "), 0, 0).trimmed();
        for (Found *f : of) f->name = word + QLatin1Char(' ') + f->name;
    }
}

void take(Bag &bag, const QString &place, const QByteArray &text)
{
    const QFileInfo f(place);
    const QString end = f.suffix().toLower();
    if (end == QLatin1String("xmp") || end == QLatin1String("lrtemplate")) { bag.presets++; return; }
    if (end != QLatin1String("cube")) { bag.others++; return; }
    if (int(bag.looks.size()) >= kMost) throw std::runtime_error("there are too many looks in it");
    try {
        Cube c = readCube(std::string_view(text.constData(), size_t(text.size())));
        const QString about = place + QLatin1Char(' ') + QString::fromUtf8(text.left(400)).section(QStringLiteral("LUT_3D_SIZE"), 0, 0);
        const bool log = forLog(about);
        bag.looks.push_back({ f.path() == QLatin1String(".") ? QString() : f.path(), titled(cleaned(f.completeBaseName()), log), tidy(c, log), log });
    } catch (const std::exception &e) { bag.bad++; if (bag.why.empty()) bag.why = e.what(); }
}

bool hidden(const QString &path) { return path.startsWith(QLatin1String("__MACOSX")) || path.section(QLatin1Char('/'), -1).startsWith(QLatin1Char('.')); }

void unzip(Bag &bag, QIODevice *from, const QString &under, int deep)
{
    QZipReader z(from);
    const auto files = z.isReadable() ? z.fileInfoList() : QList<QZipReader::FileInfo>();
    if (files.isEmpty()) throw std::runtime_error("the zip can't be opened");
    for (const auto &f : files) {
        if (!f.isFile || hidden(f.filePath)) continue;
        const QString place = QDir::cleanPath(under + f.filePath);
        const QString end = QFileInfo(place).suffix().toLower();
        if (end == QLatin1String("zip") && deep < 2 && f.size < (256ll << 20)) {
            QByteArray inner = z.fileData(f.filePath);
            QBuffer b(&inner); b.open(QIODevice::ReadOnly);
            try { unzip(bag, &b, QFileInfo(place).path() + QLatin1Char('/') + QFileInfo(place).completeBaseName() + QLatin1Char('/'), deep + 1); } catch (const std::runtime_error &) { bag.bad++; }
        } else if (end == QLatin1String("cube")) {
            if (f.size > kLargest) bag.bad++; else take(bag, place, z.fileData(f.filePath));
        } else take(bag, place, {});
    }
}

QByteArray written(const Cube &c)
{
    QByteArray out = "LUT_3D_SIZE " + QByteArray::number(c.n) + '\n';
    out.reserve(qsizetype(c.rgb.size()) * 8 + 200);
    char line[160];
    if (c.low != std::array<float, 3>{ 0, 0, 0 } || c.high != std::array<float, 3>{ 1, 1, 1 }) {
        std::snprintf(line, sizeof line, "DOMAIN_MIN %.6g %.6g %.6g\nDOMAIN_MAX %.6g %.6g %.6g\n", double(c.low[0]), double(c.low[1]), double(c.low[2]), double(c.high[0]), double(c.high[1]), double(c.high[2]));
        out += line;
    }
    for (size_t i = 0; i + 2 < c.rgb.size(); i += 3) { std::snprintf(line, sizeof line, "%.5g %.5g %.5g\n", double(c.rgb[i]), double(c.rgb[i + 1]), double(c.rgb[i + 2])); out += line; }
    return out;
}
}

std::string addLooks(const std::string &file, const std::string &into)
{
    const rlimit memory{ 1ull << 30, 1ull << 30 }, time{ 300, 300 };
    ::setrlimit(RLIMIT_AS, &memory); ::setrlimit(RLIMIT_CPU, &time);
    const QFileInfo from(QString::fromStdString(file));
    const QDir looks(QString::fromStdString(into));
    if (!from.exists()) throw std::runtime_error("the file isn't there");
    Bag bag;
    const bool zip = from.isFile() && from.suffix().toLower() == QLatin1String("zip"), one = from.isFile() && !zip;
    if (zip) {
        QFile f(from.filePath());
        if (!f.open(QIODevice::ReadOnly)) throw std::runtime_error("the zip can't be opened");
        unzip(bag, &f, {}, 0);
    } else if (one) {
        QFile f(from.filePath());
        if (f.size() > kLargest) throw std::runtime_error("the look's file is too large");
        if (!f.open(QIODevice::ReadOnly)) throw std::runtime_error("the look can't be opened");
        take(bag, from.fileName(), f.readAll());
    } else {
        QDirIterator i(from.filePath(), QDir::Files, QDirIterator::Subdirectories);
        while (i.hasNext()) {
            const QString path = i.next(), place = QDir(from.filePath()).relativeFilePath(path);
            QFile f(path);
            if (!hidden(place) && f.size() <= kLargest && f.open(QIODevice::ReadOnly)) take(bag, place, f.readAll());
        }
    }
    if (bag.looks.empty()) {
        if (bag.presets) throw std::runtime_error("these are Lightroom presets, which the camera can't use yet");
        throw std::runtime_error(bag.why.empty() ? "there is no look in it" : bag.why);
    }

    std::stable_sort(bag.looks.begin(), bag.looks.end(), [](const Found &a, const Found &b) { return a.name.compare(b.name, Qt::CaseInsensitive) < 0; });
    // One folder of looks is a pack by the file's own name. More are a pack each, by theirs.
    QStringList places;
    for (const Found &f : bag.looks) if (!places.contains(f.place)) places << f.place;
    const QString whole = cleaned(from.isDir() ? from.fileName() : from.completeBaseName());
    int added = 0, same = 0;
    QString first; QStringList packs;
    QSet<QByteArray> known;
    for (const QString &place : std::as_const(places)) {
        std::vector<Found *> of;
        for (Found &f : bag.looks) if (f.place == place) of.push_back(&f);
        shorten(of);
        const QString last = cleaned(place.section(QLatin1Char('/'), -1));
        const QString pack = one ? QString() : places.size() == 1 || last.isEmpty() ? whole : last;
        const QDir to(pack.isEmpty() ? looks.path() : looks.filePath(pack));
        if (!QDir().mkpath(to.path())) throw std::runtime_error("the look couldn't be kept");
        for (Found *f : of) {
            const QByteArray text = written(f->cube), sum = QCryptographicHash::hash(text, QCryptographicHash::Sha256);
            if (known.contains(sum)) { same++; continue; }
            known.insert(sum);
            const QString name = f->name.isEmpty() ? QStringLiteral("Look") : f->name;
            // The same look again takes its own place. Another one of that name gets a number.
            QString path = to.filePath(name + QStringLiteral(".cube"));
            bool there = false;
            for (int i = 2; QFile::exists(path); i++) {
                QFile old(path);
                if (old.open(QIODevice::ReadOnly) && old.size() == text.size() && old.readAll() == text) { there = true; break; }
                if (one) break;
                path = to.filePath(name + QLatin1Char(' ') + QString::number(i) + QStringLiteral(".cube"));
            }
            if (first.isEmpty()) first = path;
            if (there) { same++; continue; }
            QSaveFile out(path);
            if (!out.open(QIODevice::WriteOnly) || out.write(text) != text.size() || !out.commit()) throw std::runtime_error("the look couldn't be kept");
            added++;
        }
        if (!pack.isEmpty()) packs << pack;
    }
    const auto quoted = [](QString s) { return '"' + s.replace(QLatin1Char('\\'), QLatin1String("\\\\")).replace(QLatin1Char('"'), QLatin1String("\\\"")).toStdString() + '"'; };
    std::string list;
    for (const QString &p : std::as_const(packs)) list += (list.empty() ? "" : ",") + quoted(p);
    return "{\"added\":" + std::to_string(added) + ",\"same\":" + std::to_string(same) + ",\"bad\":" + std::to_string(bag.bad) + ",\"presets\":" + std::to_string(bag.presets) +
           ",\"packs\":[" + list + "],\"first\":" + quoted(first) + "}";
}
}
