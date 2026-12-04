#pragma once

#include <QQuickItem>

// Hardware-accelerated GPU scene-graph renderer for the dual cyan optical
// ribbon waves behind Vio's helmet during voice listening (port of
// VioLoop-UI's makeRibbonTexture() + drawBackWave()).
//
// Uploads the 192 x 96 optical profile texture to the GPU once per scene-graph
// node and deforms a lightweight triangle mesh (2 wings x 64 columns) on the
// render thread with zero CPU rasterization.
class ListeningWaveItem : public QQuickItem
{
    Q_OBJECT
    Q_PROPERTY(qreal waveOpacity READ waveOpacity WRITE setWaveOpacity NOTIFY appearanceChanged)
    Q_PROPERTY(qreal level READ level WRITE setLevel NOTIFY appearanceChanged)
    Q_PROPERTY(qreal timeSec READ timeSec WRITE setTimeSec NOTIFY appearanceChanged)
    Q_PROPERTY(qreal centerYRatio READ centerYRatio WRITE setCenterYRatio NOTIFY appearanceChanged)
    Q_PROPERTY(qreal innerLeftRatio READ innerLeftRatio WRITE setInnerLeftRatio NOTIFY appearanceChanged)
    Q_PROPERTY(qreal innerRightRatio READ innerRightRatio WRITE setInnerRightRatio NOTIFY appearanceChanged)
    Q_PROPERTY(qreal wingHeightRatio READ wingHeightRatio WRITE setWingHeightRatio NOTIFY appearanceChanged)

public:
    explicit ListeningWaveItem(QQuickItem *parent = nullptr);

    qreal waveOpacity() const { return m_waveOpacity; }
    void setWaveOpacity(qreal v);

    qreal level() const { return m_level; }
    void setLevel(qreal v);

    qreal timeSec() const { return m_timeSec; }
    void setTimeSec(qreal v);

    qreal centerYRatio() const { return m_centerYRatio; }
    void setCenterYRatio(qreal v);

    qreal innerLeftRatio() const { return m_innerLeftRatio; }
    void setInnerLeftRatio(qreal v);

    qreal innerRightRatio() const { return m_innerRightRatio; }
    void setInnerRightRatio(qreal v);

    qreal wingHeightRatio() const { return m_wingHeightRatio; }
    void setWingHeightRatio(qreal v);

signals:
    void appearanceChanged();

protected:
    QSGNode *updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *data) override;

private:
    qreal m_waveOpacity = 0.0;
    qreal m_level = 0.0;
    qreal m_timeSec = 0.0;
    qreal m_centerYRatio = 0.43;
    qreal m_innerLeftRatio = 0.355;
    qreal m_innerRightRatio = 0.645;
    qreal m_wingHeightRatio = 0.36;
};
