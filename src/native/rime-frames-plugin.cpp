// Rime.Frames: a frame shows where the finger is, not where it was.
//
// Qt's threaded render loop may start the next frame while the last one is still
// being drawn. That frame reads the finger there and then, is drawn at once, and
// then waits for the next refresh with it; and as long as something moves every
// later frame does the same. So everything under a finger is one refresh behind.
//
// Here a window's update waits until its last frame has been handed over. From
// then on Wayland holds it until the next refresh by itself, and the finger is
// read at that refresh.
//
// Imported once, it works for every window of the process (FramesBootstrap.qml).
#include <QCoreApplication>
#include <QEvent>
#include <QHash>
#include <QMutex>
#include <QQmlExtensionPlugin>
#include <QQuickWindow>
#include <QTimer>
#include <atomic>
#include <memory>

namespace {

struct Frame {
    QMutex lock;
    bool drawing = false;
    bool waiting = false;
    bool asked = false;
    int number = 0;
};

class Pacer : public QObject
{
    Q_OBJECT
public:
    using QObject::QObject;

    bool eventFilter(QObject *o, QEvent *e) override
    {
        if (e->type() != QEvent::UpdateRequest)
            return false;
        auto *w = qobject_cast<QQuickWindow *>(o);
        if (!w)
            return false;
        const std::shared_ptr<Frame> f = of(w);
        QMutexLocker held(&f->lock);
        if (!f->drawing) {
            // Nor is it known yet that nothing was handed over since the refresh
            // that brought this: asked once more, Wayland holds it if so, and
            // sends it straight back if not.
            f->asked = !f->asked;
            if (f->asked)
                QMetaObject::invokeMethod(w, [w] { w->requestUpdate(); }, Qt::QueuedConnection);
            return f->asked;
        }
        f->asked = false;
        if (!f->waiting) {
            f->waiting = true;
            watch(w, f);
        }
        return true;
    }

private:
    QHash<QQuickWindow *, std::shared_ptr<Frame>> m_frames;

    std::shared_ptr<Frame> of(QQuickWindow *w)
    {
        auto it = m_frames.constFind(w);
        if (it != m_frames.constEnd())
            return *it;
        auto f = std::make_shared<Frame>();
        m_frames.insert(w, f);
        connect(w, &QObject::destroyed, this, [this, w] { m_frames.remove(w); });
        // These come from the render thread.
        connect(w, &QQuickWindow::beforeSynchronizing, w, [f] {
            QMutexLocker held(&f->lock);
            f->drawing = true;
            f->number += 1;
        }, Qt::DirectConnection);
        connect(w, &QQuickWindow::frameSwapped, w, [w, f] { go(w, f); }, Qt::DirectConnection);
        connect(w, &QQuickWindow::afterFrameEnd, w, [w, f] { go(w, f); }, Qt::DirectConnection);
        return f;
    }

    // Should the end of a frame never be heard of, its window must not stand still.
    static void watch(QQuickWindow *w, const std::shared_ptr<Frame> &f)
    {
        QTimer::singleShot(100, w, [w, f, n = f->number] {
            QMutexLocker held(&f->lock);
            const bool same = n == f->number, waiting = f->waiting;
            held.unlock();
            if (same)
                go(w, f);
            else if (waiting)
                watch(w, f);        // a later one is being drawn by now
        });
    }

    static void go(QQuickWindow *w, const std::shared_ptr<Frame> &f)
    {
        QMutexLocker held(&f->lock);
        f->drawing = false;
        if (!f->waiting)
            return;
        f->waiting = false;
        QMetaObject::invokeMethod(w, [w] { w->requestUpdate(); }, Qt::QueuedConnection);
    }
};

} // namespace

class RimeFramesPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override
    {
        qmlRegisterModule(uri, 1, 0);
        // This runs on the QML loader's thread, and a filter has to live on the
        // application's own.
        static std::atomic<bool> once{false};
        QCoreApplication *app = QCoreApplication::instance();
        if (!app || once.exchange(true))
            return;
        QMetaObject::invokeMethod(app, [app] { app->installEventFilter(new Pacer(app)); }, Qt::QueuedConnection);
    }
};

#include "rime-frames-plugin.moc"
