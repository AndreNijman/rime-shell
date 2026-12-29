#include "thumbs.h"
#include "facts.h"
#include <QCryptographicHash>
#include <QDir>
#include <QFileInfo>
#include <QImageReader>
#include <QMutex>
#include <QPainter>
#include <QPainterPath>
#include <QProcess>
#include <QSaveFile>
#include <QStandardPaths>
#include <QUrl>
#include <atomic>
#include <memory>

namespace {

constexpr int KEPT = 420;       // the shorter side of a small picture that is kept on the disk
constexpr int LONG = 1000;      // and the most of its longer side
QMutex big;                     // what has to be decoded whole takes 50 MB and more: one at a time

QString keptAt(const QString &path, const QString &changed)
{
    const QByteArray name = QCryptographicHash::hash((path + u'\n' + changed).toUtf8(), QCryptographicHash::Sha1).toHex();
    return QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + QStringLiteral("/rime-photos/small/") + QString::fromLatin1(name.first(2)) + u'/' + QString::fromLatin1(name.sliced(2)) + QStringLiteral(".jpg");
}

QImage read(const QString &path, int shorter, int longer, const std::atomic<bool> &stop)
{
    QImageReader r(path);
    r.setDecideFormatFromContent(true);
    r.setAutoTransform(true);
    const QSize whole = r.size();
    if (whole.isValid()) {
        QSize to = shorter > 0 ? whole.scaled(shorter, shorter, Qt::KeepAspectRatioByExpanding) : whole.scaled(longer, longer, Qt::KeepAspectRatio);
        if (qMax(to.width(), to.height()) > longer) to = whole.scaled(longer, longer, Qt::KeepAspectRatio);
        if (to.width() < whole.width()) r.setScaledSize(to.expandedTo(QSize(1, 1)));
    }
    const bool jpeg = r.format() == "jpeg";
    std::unique_ptr<QMutexLocker<QMutex>> alone;
    if (!jpeg) alone = std::make_unique<QMutexLocker<QMutex>>(&big);
    if (stop) return {};
    return r.read();
}

QImage filmStill(const QString &path, const std::atomic<bool> &stop)
{
    const QMutexLocker alone(&big);
    if (stop) return {};
    QProcess p;
    p.setStandardInputFile(QProcess::nullDevice());
    p.setStandardErrorFile(QProcess::nullDevice());
    p.start(qEnvironmentVariable("RIME_FFMPEG", QStringLiteral("ffmpeg")),
            { QStringLiteral("-v"), QStringLiteral("error"), QStringLiteral("-threads"), QStringLiteral("1"), QStringLiteral("-i"), QStringLiteral("file:") + path, QStringLiteral("-frames:v"), QStringLiteral("1"),
              QStringLiteral("-vf"), QStringLiteral("scale=%1:%1:force_original_aspect_ratio=decrease").arg(LONG), QStringLiteral("-c:v"), QStringLiteral("mjpeg"), QStringLiteral("-q:v"), QStringLiteral("3"), QStringLiteral("-f"), QStringLiteral("image2pipe"), QStringLiteral("-") });
    if (!p.waitForFinished(15000)) { p.kill(); p.waitForFinished(1000); return {}; }
    return QImage::fromData(p.readAllStandardOutput(), "jpeg");
}

class Answer : public QQuickImageResponse, public QRunnable
{
public:
    explicit Answer(const QString &id) : m_id(id) { setAutoDelete(false); }
    QQuickTextureFactory *textureFactory() const override { return QQuickTextureFactory::textureFactoryForImage(m_image); }
    QString errorString() const override { return m_image.isNull() ? QStringLiteral("not a picture that can be shown") : QString(); }
    void cancel() override { m_stop = true; }
    void run() override
    {
        if (!m_stop) make();
        emit finished();
    }

private:
    void make()
    {
        const QString size = m_id.section(u'/', 0, 0), changed = m_id.section(u'/', 2, 2), path = QUrl::fromPercentEncoding(m_id.section(u'/', 3).toUtf8());
        const int w = size.section(u'x', 0, 0).toInt(), h = size.section(u'x', 1).toInt();
        const qreal corner = m_id.section(u'/', 1, 1).toDouble();
        if (w < 1 || w > 8192 || h < 0 || h > 8192) return;
        const Kind kind = kindOf(path);
        const QString kept = keptAt(path, changed);
        const bool small = h > 0 || kind == Kind::Film;         // what a kept one is large enough for
        QImage i;
        if (small) i = QImage(kept, "jpeg");
        if (i.isNull()) {
            if (kind == Kind::Film) i = filmStill(path, m_stop);
            else i = small ? read(path, KEPT, LONG, m_stop) : read(path, 0, w, m_stop);
            if (i.isNull()) return;
            if (small) {
                QDir().mkpath(kept.section(u'/', 0, -2));
                QSaveFile f(kept);
                // What is see-through is on white there, as a print of it would be.
                QImage solid = i;
                if (i.hasAlphaChannel()) { solid = QImage(i.size(), QImage::Format_RGB32); solid.fill(Qt::white); QPainter(&solid).drawImage(0, 0, i); i = solid; }
                if (f.open(QIODevice::WriteOnly) && solid.save(&f, "jpeg", 84)) f.commit();
            }
        }
        if (h == 0) { m_image = i; return; }
        if (m_stop) return;
        // Cut from its middle to the shape asked for.
        const QSizeF from = QSizeF(w, h).scaled(i.size(), Qt::KeepAspectRatio);
        const QRectF cut((i.width() - from.width()) / 2, (i.height() - from.height()) / 2, from.width(), from.height());
        // Made small in one go first: a painter looks at four points for each it paints.
        QImage part = i.copy(cut.toAlignedRect()).scaled(w, h, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
        if (corner <= 0) { m_image = part.convertToFormat(QImage::Format_RGB32); return; }
        QImage out(w, h, QImage::Format_ARGB32_Premultiplied);
        out.fill(Qt::transparent);
        QPainter p(&out);
        p.setRenderHint(QPainter::Antialiasing);
        p.setPen(Qt::NoPen);
        p.setBrush(QBrush(part));
        p.drawRoundedRect(QRectF(0, 0, w, h), corner, corner);
        p.end();
        m_image = out;
    }

    QString m_id;
    QImage m_image;
    std::atomic<bool> m_stop = false;
};

}

// Two at a time: enough to keep up with a finger, and what is being decoded is most of the memory this takes.
Thumbs::Thumbs() { m_pool.setMaxThreadCount(2); m_pool.setExpiryTimeout(5000); m_pool.setThreadPriority(QThread::LowPriority); }
Thumbs::~Thumbs() { m_pool.clear(); m_pool.waitForDone(); }

QQuickImageResponse *Thumbs::requestImageResponse(const QString &id, const QSize &)
{
    auto *a = new Answer(id);
    // The last asked for is what is on the screen now.
    static std::atomic<int> turn = 0;
    m_pool.start(a, ++turn);
    return a;
}
