// "image://rimephotos/<width>x<height>/<corner>/<changed>/<path, percent-encoded>": a picture or a film's first moment, cut to exactly that
// shape, with round corners in the picture itself, so that showing it takes no shader and no layer. "<n>x0" is all of it,
// at most n on its longer side.
#pragma once
#include <QQuickAsyncImageProvider>
#include <QThreadPool>

class Thumbs : public QQuickAsyncImageProvider
{
public:
    Thumbs();
    ~Thumbs() override;
    QQuickImageResponse *requestImageResponse(const QString &id, const QSize &requested) override;

private:
    QThreadPool m_pool;
};
