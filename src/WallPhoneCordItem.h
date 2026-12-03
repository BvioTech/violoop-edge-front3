#pragma once

#include <QQuickItem>

// Hardware-accelerated GPU scene-graph renderer for the wall phone's 27-turn
// helical coiled cord (port of VioLoop-Call-UI's drawWinding()).
//
// Replaces the QML Canvas version, which rasterised a 968 x 540 software
// QImage on the GUI thread every frame during a call and pegged one ARM64 core
// at ~100% CPU. This item builds an anti-aliased feathered triangle ribbon
// (rubber body + front-facing specular sheen) in a single QSGGeometryNode on
// the render thread with zero software rasterisation and zero texture uploads.
class WallPhoneCordItem : public QQuickItem
{
    Q_OBJECT
    Q_PROPERTY(qreal startX READ startX WRITE setStartX NOTIFY geometryChanged)
    Q_PROPERTY(qreal startY READ startY WRITE setStartY NOTIFY geometryChanged)
    Q_PROPERTY(qreal endX READ endX WRITE setEndX NOTIFY geometryChanged)
    Q_PROPERTY(qreal endY READ endY WRITE setEndY NOTIFY geometryChanged)
    Q_PROPERTY(qreal startAngleRad READ startAngleRad WRITE setStartAngleRad NOTIFY geometryChanged)
    Q_PROPERTY(qreal dockWidth READ dockWidth WRITE setDockWidth NOTIFY geometryChanged)
    Q_PROPERTY(qreal waveAlpha READ waveAlpha WRITE setWaveAlpha NOTIFY geometryChanged)
    Q_PROPERTY(qreal waveOriginX READ waveOriginX WRITE setWaveOriginX NOTIFY geometryChanged)
    Q_PROPERTY(qreal waveOriginY READ waveOriginY WRITE setWaveOriginY NOTIFY geometryChanged)
    Q_PROPERTY(qreal wavePhase READ wavePhase WRITE setWavePhase NOTIFY geometryChanged)

public:
    explicit WallPhoneCordItem(QQuickItem *parent = nullptr);

    qreal startX() const { return m_startX; }
    void setStartX(qreal v);

    qreal startY() const { return m_startY; }
    void setStartY(qreal v);

    qreal endX() const { return m_endX; }
    void setEndX(qreal v);

    qreal endY() const { return m_endY; }
    void setEndY(qreal v);

    qreal startAngleRad() const { return m_startAngleRad; }
    void setStartAngleRad(qreal v);

    qreal dockWidth() const { return m_dockWidth; }
    void setDockWidth(qreal v);

    qreal waveAlpha() const { return m_waveAlpha; }
    void setWaveAlpha(qreal v);

    qreal waveOriginX() const { return m_waveOriginX; }
    void setWaveOriginX(qreal v);

    qreal waveOriginY() const { return m_waveOriginY; }
    void setWaveOriginY(qreal v);

    qreal wavePhase() const { return m_wavePhase; }
    void setWavePhase(qreal v);

signals:
    void geometryChanged();

protected:
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *data) override;

private:
    qreal m_startX = 0.0;
    qreal m_startY = 0.0;
    qreal m_endX = 0.0;
    qreal m_endY = 0.0;
    qreal m_startAngleRad = 0.0;
    qreal m_dockWidth = 204.0;
    qreal m_waveAlpha = 0.0;
    qreal m_waveOriginX = 0.0;
    qreal m_waveOriginY = 0.0;
    qreal m_wavePhase = 0.0;
};
