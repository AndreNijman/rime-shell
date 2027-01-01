// The live picture, drawn by the GPU straight from the sensor's raw frames; and
// the same picture at film size, handed to the recorder.
#pragma once
#include "camera.h"
#include <QQuickRhiItem>

class CameraView : public QQuickRhiItem
{
    Q_OBJECT
    Q_PROPERTY(RimeCamera *camera READ camera WRITE setCamera NOTIFY changed)
    Q_PROPERTY(bool zebra MEMBER m_zebra NOTIFY changed)       // stripes on what is too bright to hold
    Q_PROPERTY(bool peaking MEMBER m_peaking NOTIFY changed)   // edges that are in focus, coloured
public:
    explicit CameraView(QQuickItem *parent = nullptr);
    RimeCamera *camera() const { return m_camera; }
    void setCamera(RimeCamera *c);
    Q_INVOKABLE int frames() const { return m_times->frames.load(); }      // how many were drawn: tests ask
    // Since it was last asked, in ms: from the middle of the exposure to the picture being drawn, the longest wait between
    // two of them, and from asking for a look to the first picture with it.
    Q_INVOKABLE QVariantMap times();
    struct Times { std::atomic<int> frames{ 0 }, counted{ 0 }; std::atomic<float> late{ 0 }, gap{ 0 }, look{ 0 }; std::atomic<bool> broken{ false }, thorough{ false }; };
    std::shared_ptr<Times> counter() const { return m_times; }
    bool zebra() const { return m_zebra; }
    bool peaking() const { return m_peaking; }
signals:
    void changed();
protected:
    QQuickRhiItemRenderer *createRenderer() override;
private:
    QPointer<RimeCamera> m_camera;
    bool m_zebra = false, m_peaking = false;
    std::shared_ptr<Times> m_times = std::make_shared<Times>();
};
