// Rime.Photos for QML: Library (what is on the phone, laid out) and its small pictures.
#include "library.h"
#include "thumbs.h"
#include <QQmlEngine>
#include <QQmlExtensionPlugin>

class RimePhotosPlugin : public QQmlExtensionPlugin
{
    Q_OBJECT
    Q_PLUGIN_METADATA(IID QQmlExtensionInterface_iid)
public:
    void registerTypes(const char *uri) override { qmlRegisterType<Library>(uri, 1, 0, "Library"); }
    void initializeEngine(QQmlEngine *engine, const char *) override { engine->addImageProvider(QStringLiteral("rimephotos"), new Thumbs); }
};

#include "plugin.moc"
