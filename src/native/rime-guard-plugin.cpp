// Rime.Guard: what the Shell tells other programs through the accessibility bus.
//
// Qt publishes every window of the process on that bus, carries out what is
// asked of it there, and sends every key the process receives to it. Two things
// must not go that way:
//
//   1. A secret (a password, a PIN, a pairing code): not its characters, not its
//      length, not the keys typed into it. Name, description and state stay, so
//      a screen reader can say which field it is, what was wrong with the last
//      attempt and whether Caps Lock is on.
//   2. While the session is locked: anything but the lock screen. No window
//      behind it is named, read or pressed.
//
// Three hooks, all public Qt:
//
//   KEYS. Qt's bridge reads keys in an application event filter and looks only
//   at spontaneous events (qspiapplicationadaptor.cpp). A key for a secret is
//   delivered here as a copy, sent synchronously, which is not spontaneous: the
//   window gets the same event at the same moment and the bridge ignores it.
//   This filter has to run first, and the bridge installs its own again each
//   time a program registers a listener. So it goes back to the front then, at
//   every ShortcutOverride (Qt sends one before each key press, in the same
//   call) and after every key.
//
//   EVENTS. QAccessible::installUpdateHandler sees each one before the bridge.
//
//   REQUESTS. The bridge answers on the D-Bus connection named "a11y" through
//   one virtual object. Gate takes its path and hands requests on to it.
//
// tests/run-guard-test.sh reads the bus of a running Shell. If a Qt update moves
// any of this, that suite fails, and the Shell says "rime-guard:" in its log.

#include <QtCore/QCoreApplication>
#include <QtCore/QPointer>
#include <QtCore/QTimer>
#include <QtDBus/QtDBus>
#include <QtGui/QAccessible>
#include <QtGui/QGuiApplication>
#include <QtGui/QKeyEvent>
#include <QtGui/QWindow>
#include <QtQml/QQmlEngine>
#include <QtQml/QQmlExtensionPlugin>
#include <QtQuick/QQuickItem>
#include <QtQuick/QQuickWindow>

#include <memory>

using namespace Qt::StringLiterals;

namespace {

const auto kBus = "a11y"_L1;
const auto kTree = "/org/a11y/atspi/accessible"_L1;
const auto kRoot = "/org/a11y/atspi/accessible/root"_L1;
const auto kNull = "/org/a11y/atspi/null"_L1;
const auto kAccessible = "org.a11y.atspi.Accessible"_L1;
const auto kApplication = "org.a11y.atspi.Application"_L1;
const auto kText = "org.a11y.atspi.Text"_L1;
const auto kEditable = "org.a11y.atspi.EditableText"_L1;
const auto kValue = "org.a11y.atspi.Value"_L1;
const auto kProperties = "org.freedesktop.DBus.Properties"_L1;

const char kSecretMark[] = "_rimeSecret";

// Once a secret, always one: "show password" must not start publishing it.
bool isSecret(QObject *o)
{
    if (!o)
        return false;
    if (o->property(kSecretMark).toBool())
        return true;
    const auto *item = qobject_cast<QQuickItem *>(o);
    if (!item)
        return false;
    // echoMode: 0 is Normal. The hints are how a field that shows what it holds
    // (a pairing code) says that it is one.
    const int hints = item->inputMethodQuery(Qt::ImHints).toInt();
    if (o->property("echoMode").toInt() == 0 && !(hints & (Qt::ImhHiddenText | Qt::ImhSensitiveData)))
        return false;
    o->setProperty(kSecretMark, true);
    return true;
}

struct Ref {
    QString service;
    QDBusObjectPath path;
};
QDBusArgument &operator<<(QDBusArgument &a, const Ref &r)
{
    a.beginStructure();
    a << r.service << r.path;
    a.endStructure();
    return a;
}
const QDBusArgument &operator>>(const QDBusArgument &a, Ref &r)
{
    a.beginStructure();
    a >> r.service >> r.path;
    a.endStructure();
    return a;
}

} // namespace
Q_DECLARE_METATYPE(Ref)

class RimeGuard : public QObject, public QAccessible::ActivationObserver
{
    Q_OBJECT
    // Bound to the lock's state by SessionGuard.qml. Starts closed: until QML has
    // said that the session is not locked, nobody knows.
    Q_PROPERTY(bool closed READ closed WRITE setClosed NOTIFY closedChanged)

public:
    static RimeGuard *instance()
    {
        static RimeGuard *g = new RimeGuard(QCoreApplication::instance());
        return g;
    }

    bool closed() const { return m_closed; }
    void setClosed(bool closed)
    {
        if (closed == m_closed)
            return;
        m_closed = closed;
        attach();
        emit closedChanged();
    }

    // An item of a lock screen's window: that window answers while closed.
    Q_INVOKABLE void admit(QQuickItem *item)
    {
        m_admitted.removeIf([](const QPointer<QQuickItem> &p) { return p.isNull(); });
        if (item)
            m_admitted.append(item);
    }

    bool mayShow(const QWindow *w) const
    {
        if (!m_closed)
            return true;
        if (!w)
            return false;
        for (const auto &item : m_admitted)
            if (item && item->window() == w)
                return true;
        return false;
    }
    // Where a key belongs while closed, whichever window it was sent to.
    QWindow *lockWindow() const
    {
        for (const auto &item : m_admitted)
            if (item && item->window() && item->window()->isVisible())
                return item->window();
        return nullptr;
    }
    bool mayShow(QAccessibleInterface *iface) const
    {
        if (!m_closed)
            return true;
        return iface && iface->isValid() && mayShow(iface->window());
    }

    void accessibilityActiveChanged(bool active) override
    {
        // Now, for a bridge that is already up; and again once this change has
        // been dealt with, because the bridge publishes itself after telling us.
        // Queued before any request can be: the first one is read after both.
        if (active) {
            attach();
            QMetaObject::invokeMethod(this, &RimeGuard::attachOrSay, Qt::QueuedConnection);
        }
    }

    bool eventFilter(QObject *target, QEvent *event) override;

public slots:
    // A program registered an accessibility listener: the bridge has put its key
    // filter in front, or does so while this same signal is delivered.
    void listenersChanged()
    {
        front();
        QMetaObject::invokeMethod(this, &RimeGuard::front, Qt::QueuedConnection);
    }

signals:
    void closedChanged();

private:
    explicit RimeGuard(QObject *parent) : QObject(parent)
    {
        qDBusRegisterMetaType<Ref>();
        qDBusRegisterMetaType<QList<Ref>>();
        m_next = QAccessible::installUpdateHandler(&RimeGuard::onUpdate);
        QAccessible::installActivationObserver(this);
        front();
        if (QAccessible::isActive())
            accessibilityActiveChanged(true);
    }

    void front()
    {
        // installEventFilter on an object that is already a filter moves it first.
        QCoreApplication::instance()->installEventFilter(this);
    }

    bool attach();
    void attachOrSay()
    {
        if (!attach() && QAccessible::isActive())
            qCritical("rime-guard: accessibility is on and its requests are NOT being checked");
        front();
    }

    static void onUpdate(QAccessibleEvent *event);
    static QAccessible::UpdateHandler m_next;

    QList<QPointer<QQuickItem>> m_admitted;
    bool m_closed = true;
};

QAccessible::UpdateHandler RimeGuard::m_next = nullptr;

namespace {

class Gate : public QDBusVirtualObject
{
public:
    Gate(QDBusVirtualObject *bridge, QObject *parent) : QDBusVirtualObject(parent), m_bridge(bridge) {}

    QString introspect(const QString &path) const override
    {
        return m_bridge && !RimeGuard::instance()->closed() ? m_bridge->introspect(path) : QString();
    }

    bool handleMessage(const QDBusMessage &m, const QDBusConnection &c) override
    {
        if (!m_bridge)
            return false;
        const RimeGuard *guard = RimeGuard::instance();

        QString interface = m.interface();
        QString function = m.member();
        const QVariantList args = m.arguments();
        if (interface == kProperties && !args.isEmpty()) {
            interface = args.at(0).toString();
            if (args.size() > 1)
                function += args.at(1).toString();
        }

        if (m.path() == kRoot) {
            if (guard->closed())
                return root(interface, function, args, m, c);
            return m_bridge->handleMessage(m, c);
        }

        const QAccessible::Id id = m.path().section(u'/', -1).toUInt();
        QAccessibleInterface *iface = id ? QAccessible::accessibleInterface(id) : nullptr;
        if (guard->closed()) {
            if (!guard->mayShow(iface))
                return refuse(m, c);
            // The bridge counts the windows that are not published too.
            if (iface->object() && iface->object()->isWindowType() && interface == kAccessible
                    && function == "GetIndexInParent"_L1) {
                c.send(m.createReply(int(windows().indexOf(iface))));
                return true;
            }
        }
        if (iface && iface->isValid() && isSecret(iface->object())
                && (interface == kText || interface == kEditable || interface == kValue || interface.isEmpty()))
            return secret(interface, function, m, c);
        return m_bridge->handleMessage(m, c);
    }

private:
    static bool refuse(const QDBusMessage &m, const QDBusConnection &c)
    {
        c.send(m.createErrorReply(QDBusError::UnknownObject, u"Not available"_s));
        return true;
    }

    static QList<QAccessibleInterface *> windows()
    {
        QList<QAccessibleInterface *> out;
        QAccessibleInterface *app = QAccessible::queryAccessibleInterface(qApp);
        for (int i = 0; app && i < app->childCount(); ++i) {
            QAccessibleInterface *w = app->child(i);
            if (w && RimeGuard::instance()->mayShow(w))
                out.append(w);
        }
        return out;
    }
    static Ref ref(QAccessibleInterface *w, const QDBusConnection &c)
    {
        return { c.baseService(),
                 QDBusObjectPath(w ? "%1/%2"_L1.arg(kTree).arg(QAccessible::uniqueId(w)) : QString(kNull)) };
    }

    // The application itself, while closed: its children are the lock's windows.
    bool root(const QString &interface, const QString &function, const QVariantList &args,
              const QDBusMessage &m, const QDBusConnection &c)
    {
        if (interface == kApplication)
            return m_bridge->handleMessage(m, c);
        if (interface != kAccessible)
            return refuse(m, c);
        const auto open = windows();
        if (function == "GetChildren"_L1) {
            QList<Ref> refs;
            for (QAccessibleInterface *w : open)
                refs.append(ref(w, c));
            c.send(m.createReply(QVariant::fromValue(refs)));
            return true;
        }
        if (function == "GetChildAtIndex"_L1) {
            c.send(m.createReply(QVariant::fromValue(ref(open.value(args.value(0).toInt()), c))));
            return true;
        }
        if (function == "GetChildCount"_L1) {
            c.send(m.createReply(QVariant::fromValue(QDBusVariant(int(open.size())))));
            return true;
        }
        return m_bridge->handleMessage(m, c);
    }

    // A secret field is an empty one, whatever is in it.
    static bool secret(const QString &interface, const QString &function, const QDBusMessage &m,
                       const QDBusConnection &c)
    {
        QVariantList reply;
        if (interface == kText) {
            if (function == "GetCharacterCount"_L1 || function == "GetCaretOffset"_L1)
                reply = { QVariant::fromValue(QDBusVariant(0)) };
            else if (function == "GetText"_L1)
                reply = { QString() };
            else if (function == "GetTextAtOffset"_L1 || function == "GetTextBeforeOffset"_L1
                     || function == "GetTextAfterOffset"_L1 || function == "GetStringAtOffset"_L1)
                reply = { QString(), 0, 0 };
            else if (function == "GetNSelections"_L1 || function == "GetCharacterAtOffset"_L1)
                reply = { 0 };
            else if (function == "SetCaretOffset"_L1 || function == "SetSelection"_L1
                     || function == "AddSelection"_L1 || function == "RemoveSelection"_L1)
                reply = { false };
        }
        if (reply.isEmpty()) {
            c.send(m.createErrorReply(QDBusError::NotSupported, u"Not available for this field"_s));
            return true;
        }
        c.send(m.createReply(reply));
        return true;
    }

    QPointer<QDBusVirtualObject> m_bridge;
};

} // namespace

bool RimeGuard::attach()
{
    QDBusConnection bus{QString(kBus)};
    if (!bus.isConnected())
        return false;
    QObject *there = bus.objectRegisteredAt(kTree);
    if (dynamic_cast<Gate *>(there))
        return true;
    auto *bridge = qobject_cast<QDBusVirtualObject *>(there);
    if (!bridge)
        return false;
    bus.unregisterObject(kTree);
    if (!bus.registerVirtualObject(kTree, new Gate(bridge, this), QDBusConnection::SubPath))
        return false;
    for (const auto &member : { "EventListenerRegistered"_L1, "EventListenerDeregistered"_L1 })
        bus.connect(u"org.a11y.atspi.Registry"_s, u"/org/a11y/atspi/registry"_s, u"org.a11y.atspi.Registry"_s,
                    member, this, SLOT(listenersChanged()));
    qInfo("rime-guard: accessibility requests are checked");
    return true;
}

bool RimeGuard::eventFilter(QObject *target, QEvent *event)
{
    switch (event->type()) {
    case QEvent::ShortcutOverride:
        front();
        return false;
    case QEvent::WindowActivate:
    case QEvent::WindowDeactivate:
    case QEvent::KeyPress:
    case QEvent::KeyRelease:
        break;
    default:
        return false;
    }
    auto *window = qobject_cast<QWindow *>(target);
    if (!window || !event->spontaneous())
        return false;

    const bool key = event->type() == QEvent::KeyPress || event->type() == QEvent::KeyRelease;
    if (!m_closed && !(key && isSecret(window->focusObject()))) {
        if (key)
            QMetaObject::invokeMethod(this, &RimeGuard::front, Qt::QueuedConnection);
        return false;
    }
    // While closed, the lock's own window may still say that it became active.
    if (!key && mayShow(window))
        return false;

    // While closed, a key sent to a window behind the lock is the lock's.
    if (key && !mayShow(window))
        if (QWindow *lock = lockWindow())
            target = lock;

    const std::unique_ptr<QEvent> copy(event->clone());
    copy->setAccepted(event->isAccepted());
    QCoreApplication::sendEvent(target, copy.get());
    event->setAccepted(copy->isAccepted());
    front();
    return true;
}

void RimeGuard::onUpdate(QAccessibleEvent *event)
{
    const RimeGuard *guard = instance();
    // An object that is being destroyed is only a number by now.
    if (event->type() != QAccessible::ObjectDestroyed) {
        QAccessibleInterface *iface = event->accessibleInterface();
        if (guard->closed() && !guard->mayShow(iface))
            return;
        switch (event->type()) {
        case QAccessible::TextInserted:
        case QAccessible::TextRemoved:
        case QAccessible::TextUpdated:
        case QAccessible::TextCaretMoved:
        case QAccessible::TextSelectionChanged:
        case QAccessible::ValueChanged:
            if (isSecret(event->object() ? event->object() : iface ? iface->object() : nullptr))
                return;
            break;
        default:
            break;
        }
    }
    if (m_next) {
        m_next(event);
        return;
    }
    // The way on to the bridge is QAccessible's own, without this handler.
    QAccessible::installUpdateHandler(nullptr);
    QAccessible::updateAccessibility(event);
    QAccessible::installUpdateHandler(&RimeGuard::onUpdate);
}

class RimeGuardPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)

public:
    void registerTypes(const char *uri) override
    {
        // One for the process: a reload of the Shell brings a new engine, and the
        // lock it is reloaded under is the same one.
        qmlRegisterSingletonType<RimeGuard>(uri, 1, 0, "RimeGuard", [](QQmlEngine *, QJSEngine *) -> QObject * {
            RimeGuard *g = RimeGuard::instance();
            QQmlEngine::setObjectOwnership(g, QQmlEngine::CppOwnership);
            return g;
        });
        qInfo("rime-guard: registerTypes uri=%s", uri);
    }
};

#include "rime-guard-plugin.moc"
