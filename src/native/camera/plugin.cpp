// Rime.Camera for QML: Camera, CameraView (the live picture) and LookTile (a small
// one with a look on it).
#include "view.h"
#include <QQmlExtensionPlugin>
#include <QQuickItem>
#include <QSGImageNode>
#include <QQuickWindow>

class LookTile : public QQuickItem
{
    Q_OBJECT
    Q_PROPERTY(RimeCamera *camera READ camera WRITE setCamera NOTIFY changed)
    Q_PROPERTY(QString look READ look WRITE setLook NOTIFY changed)
public:
    explicit LookTile(QQuickItem *parent = nullptr) : QQuickItem(parent) { setFlag(ItemHasContents); }
    ~LookTile() override { show(nullptr, {}); }
    RimeCamera *camera() const { return m_camera; }
    void setCamera(RimeCamera *c)
    {
        if (c == m_camera) return;
        if (m_camera) disconnect(m_camera, nullptr, this, nullptr);
        m_camera = c;
        if (c) connect(c, &RimeCamera::tilesChanged, this, [this] { m_fresh = true; update(); });
        show(c, m_look);
        m_fresh = true; update(); emit changed();
    }
    QString look() const { return m_look; }
    void setLook(const QString &l) { if (l == m_look) return; m_look = l; show(m_camera, l); m_fresh = true; update(); emit changed(); }
signals:
    void changed();
protected:
    QSGNode *updatePaintNode(QSGNode *old, UpdatePaintNodeData *) override
    {
        auto *n = static_cast<QSGImageNode *>(old);
        if (m_fresh || !n) {
            const QImage i = m_camera ? m_camera->tile(m_look) : QImage();
            if (i.isNull()) return n;
            if (!n) { n = window()->createImageNode(); n->setOwnsTexture(true); n->setFiltering(QSGTexture::Linear); }
            n->setTexture(window()->createTextureFromImage(i, QQuickWindow::TextureIsOpaque));
            m_fresh = false;
        }
        // Filled, and cut where it doesn't fit.
        const QSizeF t = n->texture()->textureSize();
        const qreal k = std::min(t.width() / std::max(width(), 1.0), t.height() / std::max(height(), 1.0));
        const QSizeF part(width() * k, height() * k);
        n->setSourceRect(QRectF((t.width() - part.width()) / 2, (t.height() - part.height()) / 2, part.width(), part.height()));
        n->setRect(boundingRect());
        return n;
    }
private:
    // The camera makes the pictures that are asked for, and no others.
    void show(RimeCamera *c, const QString &look)
    {
        if (m_asked) m_asked->showTile(m_askedFor, -1);
        m_asked = c; m_askedFor = look;
        if (c) c->showTile(look, 1);
    }
    QPointer<RimeCamera> m_camera, m_asked; QString m_look, m_askedFor; bool m_fresh = true;
};

class RimeCameraPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override
    {
        qmlRegisterType<RimeCamera>(uri, 1, 0, "Camera");
        qmlRegisterType<CameraView>(uri, 1, 0, "CameraView");
        qmlRegisterType<LookTile>(uri, 1, 0, "LookTile");
    }
};

#include "plugin.moc"
