#include "ListeningWaveItem.h"

#include <QImage>
#include <QQuickWindow>
#include <QSGGeometry>
#include <QSGGeometryNode>
#include <QSGOpacityNode>
#include <QSGTexture>
#include <QSGTextureMaterial>

#include <algorithm>
#include <cmath>
#include <memory>

namespace {

constexpr int kTexWidth = 192;
constexpr int kTexHeight = 96;
constexpr int kWingColumns = 64;
constexpr double kPi = 3.14159265358979323846;

inline double clamp01(double v)
{
    if (!std::isfinite(v))
        return 0.0;
    return std::min(1.0, std::max(0.0, v));
}

// Builds VioLoop-UI's optical ribbon profile (soft transverse haze, bright cyan
// body, and a curved specular glint highlight) in premultiplied RGBA8888.
QImage makeRibbonImage()
{
    QImage img(kTexWidth, kTexHeight, QImage::Format_RGBA8888_Premultiplied);
    for (int y = 0; y < kTexHeight; ++y) {
        const double v = (2.0 * y) / (kTexHeight - 1) - 1.0;
        const double haze = std::exp(-5.0 * v * v);
        const double body = std::exp(-10.0 * (v + 0.08) * (v + 0.08));
        const double baseAlpha = 0.22 * haze + 0.36 * body;
        uchar *row = img.scanLine(y);
        for (int x = 0; x < kTexWidth; ++x) {
            const double u = static_cast<double>(x) / (kTexWidth - 1);
            const double fold = 0.32 * std::sin(4.3 * u - 1.1);
            const double tip = std::min(1.0, (1.0 - u) / 0.22);
            const double feather = std::min(1.0, u / 0.065) * tip * tip * (3.0 - 2.0 * tip);
            const double glint = std::exp(-30.0 * (v - fold) * (v - fold));

            const double r = (16.0 + 28.0 * body) * (1.0 - glint) + 172.0 * glint;
            const double g = (138.0 + 48.0 * body) * (1.0 - glint) + 230.0 * glint;
            const double b = (164.0 + 38.0 * body) * (1.0 - glint) + 238.0 * glint;
            const double alpha = clamp01(feather * (baseAlpha + (0.76 - baseAlpha) * glint));

            uchar *px = row + x * 4;
            px[0] = static_cast<uchar>(std::lround(r * alpha));
            px[1] = static_cast<uchar>(std::lround(g * alpha));
            px[2] = static_cast<uchar>(std::lround(b * alpha));
            px[3] = static_cast<uchar>(std::lround(255.0 * alpha));
        }
    }
    return img;
}

class RibbonRootNode : public QSGOpacityNode
{
public:
    explicit RibbonRootNode(std::unique_ptr<QSGTexture> tex)
        : texture(std::move(tex))
    {
        auto *geom = new QSGGeometry(QSGGeometry::defaultAttributes_TexturedPoint2D(), 0);
        geom->setDrawingMode(QSGGeometry::DrawTriangles);

        auto *mat = new QSGTextureMaterial();
        mat->setTexture(texture.get());
        mat->setFiltering(QSGTexture::Linear);
        mat->setHorizontalWrapMode(QSGTexture::ClampToEdge);
        mat->setVerticalWrapMode(QSGTexture::ClampToEdge);
        mat->setFlag(QSGMaterial::Blending, true);

        geomNode = new QSGGeometryNode();
        geomNode->setGeometry(geom);
        geomNode->setFlag(QSGNode::OwnsGeometry);
        geomNode->setMaterial(mat);
        geomNode->setFlag(QSGNode::OwnsMaterial);
        appendChildNode(geomNode);
    }

    std::unique_ptr<QSGTexture> texture;
    QSGGeometryNode *geomNode = nullptr;
};

} // namespace

ListeningWaveItem::ListeningWaveItem(QQuickItem *parent)
    : QQuickItem(parent)
{
    setFlag(ItemHasContents, true);
}

void ListeningWaveItem::setWaveOpacity(qreal v)
{
    const qreal clamped = clamp01(v);
    if (qFuzzyCompare(m_waveOpacity + 1.0, clamped + 1.0))
        return;
    m_waveOpacity = clamped;
    emit appearanceChanged();
    update();
}

void ListeningWaveItem::setLevel(qreal v)
{
    const qreal clamped = clamp01(v);
    if (qFuzzyCompare(m_level + 1.0, clamped + 1.0))
        return;
    m_level = clamped;
    emit appearanceChanged();
    if (m_waveOpacity > 0.001)
        update();
}

void ListeningWaveItem::setTimeSec(qreal v)
{
    if (qFuzzyCompare(m_timeSec + 1.0, v + 1.0))
        return;
    m_timeSec = v;
    emit appearanceChanged();
    if (m_waveOpacity > 0.001)
        update();
}

void ListeningWaveItem::setCenterYRatio(qreal v)
{
    if (qFuzzyCompare(m_centerYRatio + 1.0, v + 1.0))
        return;
    m_centerYRatio = v;
    emit appearanceChanged();
    if (m_waveOpacity > 0.001)
        update();
}

void ListeningWaveItem::setInnerLeftRatio(qreal v)
{
    if (qFuzzyCompare(m_innerLeftRatio + 1.0, v + 1.0))
        return;
    m_innerLeftRatio = v;
    emit appearanceChanged();
    if (m_waveOpacity > 0.001)
        update();
}

void ListeningWaveItem::setInnerRightRatio(qreal v)
{
    if (qFuzzyCompare(m_innerRightRatio + 1.0, v + 1.0))
        return;
    m_innerRightRatio = v;
    emit appearanceChanged();
    if (m_waveOpacity > 0.001)
        update();
}

void ListeningWaveItem::setWingHeightRatio(qreal v)
{
    if (qFuzzyCompare(m_wingHeightRatio + 1.0, v + 1.0))
        return;
    m_wingHeightRatio = v;
    emit appearanceChanged();
    if (m_waveOpacity > 0.001)
        update();
}

QSGNode *ListeningWaveItem::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *)
{
    auto *root = static_cast<RibbonRootNode *>(oldNode);
    if (!root) {
        if (!window())
            return nullptr;
        std::unique_ptr<QSGTexture> tex(
            window()->createTextureFromImage(makeRibbonImage(), QQuickWindow::TextureHasAlphaChannel));
        if (!tex)
            return nullptr;
        root = new RibbonRootNode(std::move(tex));
    }

    const qreal w = width();
    const qreal h = height();
    QSGGeometry *geom = root->geomNode->geometry();

    if (m_waveOpacity <= 0.001 || w <= 1.0 || h <= 1.0 || !root->texture) {
        root->setOpacity(0.0);
        if (geom->vertexCount() != 0) {
            geom->allocate(0);
            root->geomNode->markDirty(QSGNode::DirtyGeometry);
        }
        return root;
    }

    const double strength = std::pow(clamp01(m_level), 0.78);
    root->setOpacity(m_waveOpacity * (0.54 + 0.16 * strength));

    const double bandHeight = h * m_wingHeightRatio;
    const double baseY = h * m_centerYRatio;
    const double margin = w * 0.024;
    const double wings[2][2] = {
        { w * m_innerLeftRatio, margin },
        { w * m_innerRightRatio, w - margin },
    };

    const int totalVerts = 2 * kWingColumns * 6;
    if (geom->vertexCount() != totalVerts)
        geom->allocate(totalVerts);

    auto *verts = geom->vertexDataAsTexturedPoint2D();
    int idx = 0;

    for (int side = 0; side < 2; ++side) {
        const double inner = wings[side][0];
        const double tip = wings[side][1];
        const double length = std::abs(tip - inner);
        const double dir = tip >= inner ? 1.0 : -1.0;
        const double amplitude = std::min(bandHeight * (0.09 + 0.135 * strength), length * 0.52);
        const double phase = m_timeSec * 1.95 + side * 1.18;

        auto sampleCol = [&](int c, float &xOut, float &topY, float &botY, float &uOut) {
            const double u = static_cast<double>(c) / kWingColumns;
            const double sweep = std::sin(kPi * u);
            const double crest = std::sin(u * 5.0 - phase);
            const double cy = baseY + bandHeight * (u * 0.018) + amplitude * sweep * crest;
            const double thickness = bandHeight * (0.286 + 0.215 * strength)
                * (0.50 + 0.68 * sweep) * (0.86 + 0.14 * crest);
            xOut = static_cast<float>(inner + dir * u * length);
            topY = static_cast<float>(cy - thickness * 0.5);
            botY = static_cast<float>(cy + thickness * 0.5);
            uOut = static_cast<float>(u);
        };

        float x0, t0, b0, u0;
        sampleCol(0, x0, t0, b0, u0);
        for (int c = 1; c <= kWingColumns; ++c) {
            float x1, t1, b1, u1;
            sampleCol(c, x1, t1, b1, u1);
            verts[idx++].set(x0, t0, u0, 0.0f);
            verts[idx++].set(x0, b0, u0, 1.0f);
            verts[idx++].set(x1, t1, u1, 0.0f);

            verts[idx++].set(x1, t1, u1, 0.0f);
            verts[idx++].set(x0, b0, u0, 1.0f);
            verts[idx++].set(x1, b1, u1, 1.0f);

            x0 = x1;
            t0 = t1;
            b0 = b1;
            u0 = u1;
        }
    }

    root->geomNode->markDirty(QSGNode::DirtyGeometry);
    return root;
}
