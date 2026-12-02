#include "ScreenOverlay.h"

ScreenOverlay::ScreenOverlay(QObject *parent)
    : QObject(parent)
{
}

void ScreenOverlay::showColor(const QString &color)
{
    m_visible = true;
    m_grayscale = false;
    m_color = color;
    emit changed();
}

void ScreenOverlay::showGrayscale()
{
    m_visible = true;
    m_grayscale = true;
    emit changed();
}

void ScreenOverlay::hide()
{
    if (!m_visible)
        return;
    m_visible = false;
    emit changed();
}

void ScreenOverlay::tap()
{
    emit tapped();
}
