#pragma once

#include <QObject>
#include <QString>

// The window-level overlay used by full-screen test frames (the display
// colour / grayscale sweep). It lives inside AppShell's rotated root, not in
// the Qt Quick Controls window Overlay: a Popup there sits outside the -90°
// rotation and would draw the grayscale bands sideways on the panel.
//
// The page owns the frame sequence; this object only carries what the
// overlay draws and forwards taps back to the page.
class ScreenOverlay : public QObject
{
    Q_OBJECT
    Q_PROPERTY(bool visible READ visible NOTIFY changed)
    Q_PROPERTY(QString color READ color NOTIFY changed)
    Q_PROPERTY(bool grayscale READ grayscale NOTIFY changed)

public:
    explicit ScreenOverlay(QObject *parent = nullptr);

    bool visible() const { return m_visible; }
    QString color() const { return m_color; }
    bool grayscale() const { return m_grayscale; }

    Q_INVOKABLE void showColor(const QString &color);
    Q_INVOKABLE void showGrayscale();
    Q_INVOKABLE void hide();
    Q_INVOKABLE void tap();

signals:
    void changed();
    void tapped();

private:
    bool m_visible = false;
    QString m_color = QStringLiteral("#000000");
    bool m_grayscale = false;
};
