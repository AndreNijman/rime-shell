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
    Q_INVOKABLE int frames() const { return m_frames->load(); }      // how many were drawn: tests ask
    std::shared_ptr<std::atomic<int>> counter() const { return m_frames; }
    bool zebra() const { return m_zebra; }
    bool peaking() const { return m_peaking; }
signals:
    void changed();
protected:
    QQuickRhiItemRenderer *createRenderer() override;
private:
    QPointer<RimeCamera> m_camera;
    bool m_zebra = false, m_peaking = false;
    std::shared_ptr<std::atomic<int>> m_frames = std::make_shared<std::atomic<int>>(0);
};
