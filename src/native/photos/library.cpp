#include "library.h"
#include <cmath>
#include <QCoreApplication>
#include <QDataStream>
#include <QDateTime>
#include <QDir>
#include <QDirIterator>
#include <QLocale>
#include <QPointer>
#include <QSaveFile>
#include <QStandardPaths>
#include <QThreadPool>
#include <algorithm>

namespace {

constexpr quint32 INDEX = 0x52500001;       // the index file's own number: a new one when what is kept changes

QString cacheDir() { return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/rime-photos"); }

QStringList roots()
{
    const QStringList out { QStandardPaths::writableLocation(QStandardPaths::PicturesLocation), QStandardPaths::writableLocation(QStandardPaths::MoviesLocation),
                            QStandardPaths::writableLocation(QStandardPaths::DownloadLocation) };
    return out;
}

struct Known { qint64 bytes, changed; Facts facts; };

QHash<QString, Known> readIndex()
{
    QHash<QString, Known> out;
    QFile f(cacheDir() + QStringLiteral("/index"));
    if (!f.open(QIODevice::ReadOnly)) return out;
    QDataStream s(&f);
    quint32 number = 0, n = 0;
    s >> number >> n;
    if (number != INDEX || n > 2000000) return out;
    for (quint32 i = 0; i < n; i++) {
        QByteArray path; Known k;
        s >> path >> k.bytes >> k.changed >> k.facts.width >> k.facts.height >> k.facts.taken >> k.facts.seconds;
        if (s.status() != QDataStream::Ok) { out.clear(); return out; }
        out.insert(QString::fromUtf8(path), k);
    }
    return out;
}

void writeIndex(const QHash<QString, Known> &all)
{
    QDir().mkpath(cacheDir());
    QSaveFile f(cacheDir() + QStringLiteral("/index"));
    if (!f.open(QIODevice::WriteOnly)) return;
    QDataStream s(&f);
    s << INDEX << quint32(all.size());
    for (auto it = all.cbegin(); it != all.cend(); ++it)
        s << it.key().toUtf8() << it->bytes << it->changed << it->facts.width << it->facts.height << it->facts.taken << it->facts.seconds;
    f.commit();
}

// Everything there is, newest first. Only files that are new or changed since the last time are opened.
void scan(QList<Item> &items, QStringList &dirs)
{
    const QHash<QString, Known> had = readIndex();
    QHash<QString, Known> have;
    QHash<QString, Item> raws;      // by the path without its ending
    bool news = false;
    for (const QString &root : roots()) {
        if (root.isEmpty() || root == QDir::homePath() || !QFileInfo::exists(root)) continue;
        QStringList todo { root };
        while (!todo.isEmpty()) {
            const QString dir = todo.takeLast();
            if (dirs.contains(dir)) continue;
            dirs << dir;
            QDirIterator it(dir, QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::NoSymLinks);
            while (it.hasNext()) {
                const QFileInfo i = it.nextFileInfo();
                if (i.isDir()) { todo << i.filePath(); continue; }
                const Kind kind = kindOf(i.fileName());
                if (kind == Kind::None || i.size() == 0) continue;
                Item x;
                x.path = i.filePath(); x.bytes = i.size(); x.changed = i.lastModified().toMSecsSinceEpoch(); x.kind = kind;
                Known k = had.value(x.path);
                if (k.bytes != x.bytes || k.changed != x.changed) { k = { x.bytes, x.changed, factsOf(x.path, kind) }; news = true; }
                have.insert(x.path, k);
                x.width = k.facts.width; x.height = k.facts.height; x.seconds = k.facts.seconds;
                x.time = k.facts.taken > 0 ? k.facts.taken : x.changed;
                if (kind == Kind::Raw) raws.insert(x.path.section(u'.', 0, -2), x); else items << x;
            }
        }
    }
    // A photo and the raw one taken with it are one thing to look at.
    for (Item &x : items)
        if (x.kind == Kind::Photo) if (const auto r = raws.constFind(x.path.section(u'.', 0, -2)); r != raws.cend()) { x.raw = r->path; raws.erase(r); }
    items << raws.values();
    std::sort(items.begin(), items.end(), [](const Item &a, const Item &b) { return a.time != b.time ? a.time > b.time : a.path > b.path; });
    if (news || have.size() != had.size()) writeIndex(have);
}

}

Library::Library(QObject *parent) : QAbstractListModel(parent)
{
    // A camera that saves, or a download, changes a folder many times over.
    m_soon.setSingleShot(true); m_soon.setInterval(500);
    connect(&m_soon, &QTimer::timeout, this, &Library::look);
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, [this] { m_stale = true; if (m_watching) m_soon.start(); });
    m_relay.setSingleShot(true); m_relay.setInterval(0);
    connect(&m_relay, &QTimer::timeout, this, &Library::lay);
}

Library::~Library() = default;

QHash<int, QByteArray> Library::roleNames() const { return { { Title, "title" }, { Tiles, "tiles" }, { Tall, "tall" }, { Time, "time" } }; }

void Library::setWatching(bool on)
{
    if (m_watching == on) return;
    m_watching = on;
    if (on && m_stale) look();
    emit watchingChanged();
}

void Library::look()
{
    if (m_looking) { m_again = true; return; }
    m_looking = true; m_stale = false;
    QThreadPool::globalInstance()->start([self = QPointer(this)] {
        QList<Item> items; QStringList dirs;
        scan(items, dirs);
        QMetaObject::invokeMethod(qApp, [self, items, dirs] { if (self) self->take(items, dirs); });
    });
}

void Library::take(const QList<Item> &items, const QStringList &dirs)
{
    m_looking = false;
    const QStringList old = m_watcher.directories();
    QStringList add, gone;
    for (const QString &d : dirs) if (!old.contains(d)) add << d;
    for (const QString &d : old) if (!dirs.contains(d)) gone << d;
    if (!add.isEmpty()) m_watcher.addPaths(add);
    if (!gone.isEmpty()) m_watcher.removePaths(gone);

    const bool same = m_ready && items.size() == m_items.size()
        && std::equal(items.cbegin(), items.cend(), m_items.cbegin(), [](const Item &a, const Item &b) { return a.path == b.path && a.changed == b.changed && a.raw == b.raw; });
    if (!same) { m_items = items; m_ready = true; sift(); }
    if (m_again) { m_again = false; look(); }
}

void Library::forget(const QStringList &paths)
{
    const auto n = m_items.size();
    m_items.removeIf([&](const Item &x) { return paths.contains(x.path); });
    if (m_items.size() != n) sift();
}

void Library::setFilter(const QVariantMap &f)
{
    if (f == m_filter) return;
    m_filter = f;
    emit filterChanged();
    if (m_ready) sift();
}

void Library::sift()
{
    // The folders, whatever is being looked for: the one with the newest picture first.
    m_folders.clear();
    QHash<QString, int> at;
    const QStringList tops = roots();
    for (const Item &x : std::as_const(m_items)) {
        const QString dir = x.path.section(u'/', 0, -2);
        if (const auto i = at.constFind(dir); i != at.cend()) {
            QVariantMap m = m_folders[*i].toMap(); m[QStringLiteral("count")] = m[QStringLiteral("count")].toInt() + 1; m_folders[*i] = m;
            continue;
        }
        at.insert(dir, int(m_folders.size()));
        m_folders << QVariantMap { { QStringLiteral("name"), dir.section(u'/', -1) }, { QStringLiteral("path"), dir }, { QStringLiteral("count"), 1 },
                                   { QStringLiteral("cover"), x.path }, { QStringLiteral("changed"), x.changed }, { QStringLiteral("top"), tops.contains(dir) } };
    }

    const QString folder = m_filter.value(QStringLiteral("folder")).toString(), kind = m_filter.value(QStringLiteral("kind")).toString();
    const qint64 from = m_filter.value(QStringLiteral("from")).toLongLong(), to = m_filter.value(QStringLiteral("to")).toLongLong();
    const QStringList words = m_filter.value(QStringLiteral("words")).toStringList();
    m_shown.clear();
    const QString home = QDir::homePath() + u'/';
    for (int i = 0; i < m_items.size(); i++) {
        const Item &x = m_items[i];
        if (!folder.isEmpty() && x.path.section(u'/', 0, -2) != folder) continue;
        if (from > 0 && x.time < from) continue;
        if (to > 0 && x.time >= to) continue;
        if (kind == u"film" && x.kind != Kind::Film) continue;
        if (kind == u"photo" && x.kind == Kind::Film) continue;
        if (kind == u"raw" && x.kind != Kind::Raw && x.raw.isEmpty()) continue;
        const QString name = x.path.startsWith(home) ? x.path.mid(home.size()) : x.path;
        if (!std::all_of(words.cbegin(), words.cend(), [&](const QString &w) { return name.contains(w, Qt::CaseInsensitive); })) continue;
        m_shown << i;
    }
    lay();
    emit changed();
}

QString Library::dayName(const QDate &d)
{
    const QDate today = QDate::currentDate();
    if (d == today) return QStringLiteral("Today");
    if (d == today.addDays(-1)) return QStringLiteral("Yesterday");
    return QLocale(QLocale::English, QLocale::Australia).toString(d, d.year() == today.year() || d.daysTo(today) < 180 ? QStringLiteral("dddd d MMMM") : QStringLiteral("d MMMM yyyy"));
}

static qreal shape(const Item &x)
{
    if (x.width <= 0 || x.height <= 0) return x.kind == Kind::Film ? 9. / 16 : 0.75;
    // Not so narrow that it can't be seen, nor a line for itself.
    return qBound(0.5, qreal(x.width) / x.height, 2.2);
}

QList<Library::Row> Library::rows() const
{
    QList<Row> out;
    if (m_width <= 0) return out;
    for (int i = 0; i < m_shown.size();) {
        const QDate day = QDateTime::fromMSecsSinceEpoch(m_items[m_shown[i]].time).date();
        int end = i;
        while (end < m_shown.size() && QDateTime::fromMSecsSinceEpoch(m_items[m_shown[end]].time).date() == day) end++;
        out << Row { dayName(day), i, 0, m_head };
        // The lines of a day are chosen together, each filling the page and all as near as can be to the height that is
        // wanted, so none is left with one small picture beside nothing.
        const int n = end - i, most = 12;
        QList<qreal> cost(n + 1, 1e18), tall(n + 1, 0); QList<int> from(n + 1, 0);
        cost[0] = 0;
        for (int to = 1; to <= n; to++) {
            qreal sum = 0;
            for (int k = 1; k <= qMin(to, most); k++) {
                sum += shape(m_items[m_shown[i + to - k]]);
                const qreal full = (m_width - m_gap * (k - 1)) / sum, off = std::log(full / m_line), c = cost[to - k] + off * off;
                if (c < cost[to]) { cost[to] = c; from[to] = to - k; tall[to] = full; }
            }
        }
        QList<Row> lines;
        // One that would be taller than this, a lone upright picture, is shown in part.
        for (int to = n; to > 0; to = from[to]) lines.prepend(Row { {}, i + from[to], to - from[to], qMin(tall[to], m_line * 2.3) + m_gap });
        out << lines;
        i = end;
    }
    return out;
}

void Library::lay()
{
    const QList<Row> next = rows();
    // Lines of the same shape stay, and only what is in them changes.
    const auto same = [&](const Row &a, const Row &b) { return a.title == b.title && a.count == b.count && qFuzzyCompare(a.tall, b.tall); };
    if (m_rows.isEmpty() || next.isEmpty() || m_rows.size() != next.size() || !std::equal(next.cbegin(), next.cend(), m_rows.cbegin(), same)) {
        beginResetModel(); m_rows = next; endResetModel();
    } else {
        m_rows = next;
        emit dataChanged(index(0), index(int(m_rows.size()) - 1));
    }
}

void Library::setWidth(qreal v) { if (v != m_width) { m_width = v; m_relay.start(); emit shapeChanged(); } }
void Library::setLine(qreal v) { if (v != m_line) { m_line = v; m_relay.start(); emit shapeChanged(); } }
void Library::setGap(qreal v) { if (v != m_gap) { m_gap = v; m_relay.start(); emit shapeChanged(); } }
void Library::setHead(qreal v) { if (v != m_head) { m_head = v; m_relay.start(); emit shapeChanged(); } }

QVariantMap Library::at(int i) const
{
    if (i < 0 || i >= m_shown.size()) return {};
    const Item &x = m_items[m_shown[i]];
    return { { QStringLiteral("path"), x.path }, { QStringLiteral("raw"), x.raw }, { QStringLiteral("time"), x.time }, { QStringLiteral("bytes"), x.bytes }, { QStringLiteral("changed"), x.changed },
             { QStringLiteral("width"), x.width }, { QStringLiteral("height"), x.height }, { QStringLiteral("seconds"), x.seconds }, { QStringLiteral("film"), x.kind == Kind::Film },
             { QStringLiteral("isRaw"), x.kind == Kind::Raw } };
}

int Library::indexOf(const QString &path) const
{
    for (int i = 0; i < m_shown.size(); i++) if (m_items[m_shown[i]].path == path) return i;
    return -1;
}

int Library::rowOf(int i) const
{
    const auto it = std::upper_bound(m_rows.cbegin(), m_rows.cend(), i, [](int v, const Row &r) { return v < r.first; });
    return it == m_rows.cbegin() ? 0 : int(it - m_rows.cbegin()) - 1;
}

QString Library::monthAt(int row) const
{
    if (row < 0 || row >= m_rows.size()) return {};
    const QDate d = QDateTime::fromMSecsSinceEpoch(m_items[m_shown[m_rows[row].first]].time).date();
    return QLocale(QLocale::English).toString(d, QStringLiteral("MMMM yyyy"));
}

QVariant Library::data(const QModelIndex &index, int role) const
{
    if (!index.isValid() || index.row() >= m_rows.size()) return {};
    const Row &r = m_rows[index.row()];
    switch (role) {
    case Title: return r.title;
    case Tall: return r.tall;
    case Time: return m_items[m_shown[r.first]].time;
    case Tiles: {
        QVariantList out;
        qreal x = 0, sum = 0;
        for (int i = r.first; i < r.first + r.count; i++) sum += shape(m_items[m_shown[i]]);
        const qreal each = (m_width - m_gap * (r.count - 1)) / qMax(sum, 0.01);
        for (int i = r.first; i < r.first + r.count; i++) {
            const Item &it = m_items[m_shown[i]];
            const qreal w = shape(it) * each;
            out << QVariantMap { { QStringLiteral("i"), i }, { QStringLiteral("x"), x }, { QStringLiteral("w"), w }, { QStringLiteral("path"), it.path }, { QStringLiteral("changed"), it.changed },
                                 { QStringLiteral("seconds"), it.kind == Kind::Film ? it.seconds : -1 }, { QStringLiteral("raw"), it.kind == Kind::Raw || !it.raw.isEmpty() } };
            x += w + m_gap;
        }
        return out;
    }
    }
    return {};
}
