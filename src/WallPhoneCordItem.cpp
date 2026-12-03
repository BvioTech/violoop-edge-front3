#include "WallPhoneCordItem.h"

#include <QSGGeometry>
#include <QSGGeometryNode>
#include <QSGVertexColorMaterial>

#include <algorithm>
#include <array>
#include <cmath>
#include <vector>

namespace {

constexpr int kCurveSegments = 48;
constexpr int kTurns = 27;
constexpr int kSteps = kTurns * 10;
constexpr double kPi = 3.14159265358979323846;

inline double clampd(double x, double a, double b)
{
    return std::min(b, std::max(a, x));
}

inline double smoothstep01(double t)
{
    return t * t * (3.0 - 2.0 * t);
}

struct Point2D
{
    float x;
    float y;
};

struct ColorPremul
{
    unsigned char r;
    unsigned char g;
    unsigned char b;
    unsigned char a;
};

inline ColorPremul makePremul(unsigned char r, unsigned char g, unsigned char b, double alpha)
{
    const double a = clampd(alpha, 0.0, 1.0);
    return ColorPremul{
        static_cast<unsigned char>(std::lround(r * a)),
        static_cast<unsigned char>(std::lround(g * a)),
        static_cast<unsigned char>(std::lround(b * a)),
        static_cast<unsigned char>(std::lround(255.0 * a)),
    };
}

inline QSGGeometry::ColoredPoint2D makeVert(float x, float y, ColorPremul c)
{
    QSGGeometry::ColoredPoint2D v;
    v.set(x, y, c.r, c.g, c.b, c.a);
    return v;
}

// Appends a feathered anti-aliased triangle ribbon for a contiguous polyline
// run pts[first..last] (inclusive). Each segment emits 3 quads (left AA edge,
// solid core, right AA edge) with premultiplied-alpha fade from 0 to color.a.
void appendRibbonRun(
    const Point2D *pts,
    int first,
    int last,
    float halfWidth,
    float feather,
    ColorPremul coreColor,
    float offsetX,
    float offsetY,
    std::vector<QSGGeometry::ColoredPoint2D> &out)
{
    const int count = last - first + 1;
    if (count < 2 || halfWidth <= 0.0f)
        return;

    const ColorPremul clear{0, 0, 0, 0};
    const float outer = halfWidth + feather;

    auto segNormal = [&](int i0, int i1, float &nx, float &ny) -> bool {
        const float dx = pts[i1].x - pts[i0].x;
        const float dy = pts[i1].y - pts[i0].y;
        const float len = std::hypot(dx, dy);
        if (len < 1e-4f)
            return false;
        nx = -dy / len;
        ny = dx / len;
        return true;
    };

    auto vertexNormal = [&](int idx, float &nx, float &ny) {
        float n0x = 0.0f, n0y = 0.0f, n1x = 0.0f, n1y = 0.0f;
        const bool hasPrev = (idx > first) && segNormal(idx - 1, idx, n0x, n0y);
        const bool hasNext = (idx < last) && segNormal(idx, idx + 1, n1x, n1y);
        if (hasPrev && hasNext) {
            float mx = n0x + n1x;
            float my = n0y + n1y;
            const float mlen = std::hypot(mx, my);
            if (mlen > 1e-4f) {
                mx /= mlen;
                my /= mlen;
                // Clamp miter join so tight coil bends never spike.
                const float dot = std::max(0.5f, mx * n0x + my * n0y);
                const float scale = std::min(1.6f, 1.0f / dot);
                nx = mx * scale;
                ny = my * scale;
                return;
            }
        }
        if (hasNext) {
            nx = n1x;
            ny = n1y;
        } else if (hasPrev) {
            nx = n0x;
            ny = n0y;
        } else {
            nx = 0.0f;
            ny = 1.0f;
        }
    };

    auto emitQuad = [&](const QSGGeometry::ColoredPoint2D &a0,
                        const QSGGeometry::ColoredPoint2D &b0,
                        const QSGGeometry::ColoredPoint2D &a1,
                        const QSGGeometry::ColoredPoint2D &b1) {
        out.push_back(a0);
        out.push_back(b0);
        out.push_back(a1);
        out.push_back(b0);
        out.push_back(b1);
        out.push_back(a1);
    };

    float prevNx = 0.0f, prevNy = 1.0f;
    vertexNormal(first, prevNx, prevNy);
    const float p0x = pts[first].x + offsetX;
    const float p0y = pts[first].y + offsetY;
    QSGGeometry::ColoredPoint2D prevOL = makeVert(p0x - prevNx * outer, p0y - prevNy * outer, clear);
    QSGGeometry::ColoredPoint2D prevIL = makeVert(p0x - prevNx * halfWidth, p0y - prevNy * halfWidth, coreColor);
    QSGGeometry::ColoredPoint2D prevIR = makeVert(p0x + prevNx * halfWidth, p0y + prevNy * halfWidth, coreColor);
    QSGGeometry::ColoredPoint2D prevOR = makeVert(p0x + prevNx * outer, p0y + prevNy * outer, clear);

    for (int i = first + 1; i <= last; ++i) {
        float nx = 0.0f, ny = 1.0f;
        vertexNormal(i, nx, ny);
        const float px = pts[i].x + offsetX;
        const float py = pts[i].y + offsetY;
        const QSGGeometry::ColoredPoint2D curOL = makeVert(px - nx * outer, py - ny * outer, clear);
        const QSGGeometry::ColoredPoint2D curIL = makeVert(px - nx * halfWidth, py - ny * halfWidth, coreColor);
        const QSGGeometry::ColoredPoint2D curIR = makeVert(px + nx * halfWidth, py + ny * halfWidth, coreColor);
        const QSGGeometry::ColoredPoint2D curOR = makeVert(px + nx * outer, py + ny * outer, clear);

        emitQuad(prevOL, prevIL, curOL, curIL);
        emitQuad(prevIL, prevIR, curIL, curIR);
        emitQuad(prevIR, prevOR, curIR, curOR);

        prevOL = curOL;
        prevIL = curIL;
        prevIR = curIR;
        prevOR = curOR;
    }
}

class CordGeometryNode : public QSGGeometryNode
{
public:
    CordGeometryNode()
        : m_geometry(QSGGeometry::defaultAttributes_ColoredPoint2D(), 0)
    {
        m_geometry.setDrawingMode(QSGGeometry::DrawTriangles);
        setGeometry(&m_geometry);
        setMaterial(&m_material);
    }

    void updateVertices(const std::vector<QSGGeometry::ColoredPoint2D> &verts)
    {
        const int count = static_cast<int>(verts.size());
        if (m_geometry.vertexCount() != count)
            m_geometry.allocate(count);
        if (count > 0) {
            std::copy(verts.begin(), verts.end(), m_geometry.vertexDataAsColoredPoint2D());
        }
        markDirty(QSGNode::DirtyGeometry);
    }

    std::vector<QSGGeometry::ColoredPoint2D> scratchVerts;

private:
    QSGGeometry m_geometry;
    QSGVertexColorMaterial m_material;
};

} // namespace

WallPhoneCordItem::WallPhoneCordItem(QQuickItem *parent)
    : QQuickItem(parent)
{
    setFlag(ItemHasContents, true);
}

void WallPhoneCordItem::setStartX(qreal v)
{
    if (std::abs(m_startX - v) < 0.05)
        return;
    m_startX = v;
    emit geometryChanged();
    update();
}

void WallPhoneCordItem::setStartY(qreal v)
{
    if (std::abs(m_startY - v) < 0.05)
        return;
    m_startY = v;
    emit geometryChanged();
    update();
}

void WallPhoneCordItem::setEndX(qreal v)
{
    if (std::abs(m_endX - v) < 0.05)
        return;
    m_endX = v;
    emit geometryChanged();
    update();
}

void WallPhoneCordItem::setEndY(qreal v)
{
    if (std::abs(m_endY - v) < 0.05)
        return;
    m_endY = v;
    emit geometryChanged();
    update();
}

void WallPhoneCordItem::setStartAngleRad(qreal v)
{
    if (std::abs(m_startAngleRad - v) < 0.0005)
        return;
    m_startAngleRad = v;
    emit geometryChanged();
    update();
}

void WallPhoneCordItem::setDockWidth(qreal v)
{
    if (std::abs(m_dockWidth - v) < 0.05)
        return;
    m_dockWidth = v;
    emit geometryChanged();
    update();
}

void WallPhoneCordItem::setWaveAlpha(qreal v)
{
    if (std::abs(m_waveAlpha - v) < 0.005)
        return;
    m_waveAlpha = v;
    emit geometryChanged();
    update();
}

void WallPhoneCordItem::setWaveOriginX(qreal v)
{
    if (std::abs(m_waveOriginX - v) < 0.1)
        return;
    m_waveOriginX = v;
    emit geometryChanged();
    update();
}

void WallPhoneCordItem::setWaveOriginY(qreal v)
{
    if (std::abs(m_waveOriginY - v) < 0.1)
        return;
    m_waveOriginY = v;
    emit geometryChanged();
    update();
}

void WallPhoneCordItem::setWavePhase(qreal v)
{
    if (std::abs(m_wavePhase - v) < 0.002)
        return;
    m_wavePhase = v;
    emit geometryChanged();
    update();
}

QSGNode *WallPhoneCordItem::updatePaintNode(QSGNode *oldNode, UpdatePaintNodeData *)
{
    auto *node = static_cast<CordGeometryNode *>(oldNode);
    if (!node)
        node = new CordGeometryNode();

    auto &verts = node->scratchVerts;
    verts.clear();

    if (m_dockWidth <= 0.0) {
        node->updateVertices(verts);
        return node;
    }

    const double bx = m_startX;
    const double by = m_startY;
    const double ax = m_endX;
    const double ay = m_endY;
    const double angle = m_startAngleRad;
    const double w = m_dockWidth;
    const double s = w / 90.0;

    const double stretch = std::max(0.0, std::hypot(ax - bx, ay - by) - w * 0.23081);
    const double rest = w * 0.425;
    const double lead = rest + std::min(65.0 * s, stretch * 0.24);
    const double cx = bx - std::sin(angle) * lead;
    const double cy = by + std::cos(angle) * lead;
    const double ex = ax;
    const double ey = std::max(ay, by) + rest + std::min(69.0 * s, stretch * 0.27);

    std::array<double, kCurveSegments + 1> lengths{};
    double prevX = bx;
    double prevY = by;
    for (int i = 1; i <= kCurveSegments; ++i) {
        const double t = static_cast<double>(i) / kCurveSegments;
        const double u = 1.0 - t;
        const double x = u*u*u*bx + 3.0*u*u*t*cx + 3.0*u*t*t*ex + t*t*t*ax;
        const double y = u*u*u*by + 3.0*u*u*t*cy + 3.0*u*t*t*ey + t*t*t*ay;
        lengths[i] = lengths[i - 1] + std::hypot(x - prevX, y - prevY);
        prevX = x;
        prevY = y;
    }

    const double totalLength = lengths[kCurveSegments];
    if (totalLength <= 0.1) {
        node->updateVertices(verts);
        return node;
    }

    const double radius = (w * 0.023) / (1.0 + std::min(0.55, stretch / (520.0 * s)));
    const double relief = w * 0.052;

    std::array<Point2D, kSteps + 1> pts{};
    std::array<bool, kSteps + 1> front{};

    int edge = 1;
    for (int i = 0; i <= kSteps; ++i) {
        const double d = totalLength * i / kSteps;
        while (edge < kCurveSegments && lengths[edge] < d)
            ++edge;
        const double segLen = std::max(0.001, lengths[edge] - lengths[edge - 1]);
        const double t = (edge - 1 + (d - lengths[edge - 1]) / segLen) / kCurveSegments;
        const double u = 1.0 - t;
        const double x = u*u*u*bx + 3.0*u*u*t*cx + 3.0*u*t*t*ex + t*t*t*ax;
        const double y = u*u*u*by + 3.0*u*u*t*cy + 3.0*u*t*t*ey + t*t*t*ay;
        const double dx = u*u*(cx - bx) + 2.0*u*t*(ex - cx) + t*t*(ax - ex);
        const double dy = u*u*(cy - by) + 2.0*u*t*(ey - cy) + t*t*(ay - ey);
        const double norm = std::hypot(dx, dy);
        const double invNorm = norm > 1e-6 ? 1.0 / norm : 1.0;

        const double phase = 2.0 * kPi * kTurns
            * clampd((d - relief) / std::max(1.0, totalLength - 2.0 * relief), 0.0, 1.0);
        const double r = radius * smoothstep01(clampd(std::min(d, totalLength - d) / (relief + 1.0), 0.0, 1.0));
        const double cross = r * std::sin(phase);
        const double along = 0.64 * r * (std::cos(phase) - 1.0);
        pts[i] = Point2D{
            static_cast<float>(x + (along * dx - cross * dy) * invNorm),
            static_cast<float>(y + (along * dy + cross * dx) * invNorm),
        };
        front[i] = std::cos(phase - 0.5) > -0.12;
    }

    // Reserve roughly enough for rubber + front-facing sheen runs so the buffer
    // reaches steady-state capacity after the very first frame.
    verts.reserve(kSteps * 28);

    // 1. Molded dark teal-grey rubber body (#344547).
    const float rubberHalfW = static_cast<float>(0.5 * 1.65 * s);
    const ColorPremul rubberColor = makePremul(0x34, 0x45, 0x47, 1.0);
    appendRibbonRun(pts.data(), 0, kSteps, rubberHalfW, 0.9f, rubberColor, 0.0f, 0.0f, verts);

    // 2. Front-facing specular sheen highlight (#8b9c9d @ 0.82 opacity).
    const float sheenHalfW = static_cast<float>(0.5 * 0.65 * s);
    const ColorPremul sheenColor = makePremul(0x8b, 0x9c, 0x9d, 0.82);
    const float sheenDx = static_cast<float>(-0.13 * s);
    const float sheenDy = static_cast<float>(-0.23 * s);

    int runStart = -1;
    for (int i = 0; i <= kSteps; ++i) {
        if (front[i]) {
            if (runStart < 0)
                runStart = i;
        } else if (runStart >= 0) {
            appendRibbonRun(pts.data(), runStart, i - 1, sheenHalfW, 0.65f, sheenColor, sheenDx, sheenDy, verts);
            runStart = -1;
        }
    }
    if (runStart >= 0)
        appendRibbonRun(pts.data(), runStart, kSteps, sheenHalfW, 0.65f, sheenColor, sheenDx, sheenDy, verts);

    // 3. Optional subtle cyan soundwave arcs radiating left from the hovering
    // handset's speaker/mic side toward Vio while on a call (same single GPU
    // draw call, zero extra overhead).
    if (m_waveAlpha > 0.01) {
        constexpr int kArcSegments = 18;
        std::array<Point2D, kArcSegments + 1> arcPts{};
        // Centered at ~164 deg (down-left) to match the handset's gentle tilt
        // so the arcs radiate perpendicularly from the speaker/mic toward Vio.
        const double startAng = kPi * 0.66;
        const double endAng = kPi * 1.16;
        for (int i = 0; i < 3; ++i) {
            double ph = std::fmod(m_wavePhase + static_cast<double>(i) / 3.0, 1.0);
            if (ph < 0.0)
                ph += 1.0;
            const double r = (26.0 + ph * 68.0) * (w / 204.0);
            const double alpha = clampd(m_waveAlpha, 0.0, 1.0) * std::sin(ph * kPi) * 0.78;
            if (alpha <= 0.01)
                continue;
            for (int k = 0; k <= kArcSegments; ++k) {
                const double a = startAng + (endAng - startAng) * k / kArcSegments;
                arcPts[k] = Point2D{
                    static_cast<float>(m_waveOriginX + std::cos(a) * r),
                    static_cast<float>(m_waveOriginY + std::sin(a) * r),
                };
            }
            const float halfW = static_cast<float>((1.6 - ph * 0.65) * (w / 204.0));
            const ColorPremul waveCol = makePremul(0x62, 0xe0, 0xee, alpha);
            appendRibbonRun(arcPts.data(), 0, kArcSegments, halfW, 1.1f, waveCol, 0.0f, 0.0f, verts);
        }
    }

    node->updateVertices(verts);
    return node;
}
