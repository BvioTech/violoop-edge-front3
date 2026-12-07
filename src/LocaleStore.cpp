#include "LocaleStore.h"

#include <QJsonDocument>

LocaleStore::LocaleStore(int seedTimeoutMs, QObject *parent)
    : QObject(parent)
{
    m_seedTimer.setSingleShot(true);
    m_seedTimer.setInterval(qMax(1, seedTimeoutMs));
    connect(&m_seedTimer, &QTimer::timeout, this, [this]() {
        // Best-effort seed timeout: never stall the boot gate on a slow/absent
        // /settings/language endpoint; default to English and let live SSE take over.
        markSeeded();
    });
}

QString LocaleStore::resolvePrimarySubtag(const QString &raw)
{
    const QString tag = raw.trimmed().toLower();
    if (tag.isEmpty() || tag == QLatin1String("system"))
        return QString();
    int sep = tag.indexOf(QLatin1Char('-'));
    const int under = tag.indexOf(QLatin1Char('_'));
    if (sep < 0 || (under >= 0 && under < sep))
        sep = under;
    return sep >= 0 ? tag.left(sep) : tag;
}

QString LocaleStore::resolveUiLanguage(const QJsonObject &settings)
{
    QString primary = resolvePrimarySubtag(settings.value(QLatin1String("ui")).toString());
    if (primary.isEmpty())
        primary = resolvePrimarySubtag(settings.value(QLatin1String("resolved")).toString());
    if (primary == QLatin1String("zh"))
        return QStringLiteral("zh");
    return QStringLiteral("en");
}

void LocaleStore::seed()
{
    if (m_seedRequested || m_seeded)
        return;
    m_seedRequested = true;
    m_seedTimer.start();
    requestSnapshot();
}

void LocaleStore::eventsConnected()
{
    if (!m_seeded && !m_seedTimer.isActive())
        m_seedTimer.start();
    m_seedRequested = true;
    if (m_inFlight) {
        m_resyncQueued = true;
        return;
    }
    requestSnapshot();
}

void LocaleStore::requestSnapshot()
{
    if (m_inFlight)
        return;
    m_inFlight = true;
    m_sseAppliedDuringFetch = false;
    emit snapshotWanted(languagePath());
}

void LocaleStore::eventReceived(const QString &type, const QString &data)
{
    if (type != QLatin1String("settings:language"))
        return;
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(data.toUtf8(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return;
    if (m_inFlight)
        m_sseAppliedDuringFetch = true;
    applyLanguage(resolveUiLanguage(doc.object()));
    markSeeded();
}

void LocaleStore::snapshotReceived(const QString &path, int statusCode, const QString &body)
{
    if (path != languagePath())
        return;
    m_inFlight = false;
    // If a live settings:language SSE event already arrived while this GET was
    // in flight, keep the newer SSE value.
    if (!m_sseAppliedDuringFetch && statusCode == 200) {
        QJsonParseError err;
        const QJsonDocument doc = QJsonDocument::fromJson(body.toUtf8(), &err);
        if (err.error == QJsonParseError::NoError && doc.isObject())
            applyLanguage(resolveUiLanguage(doc.object()));
    }
    markSeeded();
    if (m_resyncQueued) {
        m_resyncQueued = false;
        requestSnapshot();
    }
}

void LocaleStore::applyLanguage(const QString &lang)
{
    if (m_language == lang)
        return;
    m_language = lang;
    emit languageChanged();
}

void LocaleStore::markSeeded()
{
    m_seedTimer.stop();
    if (m_seeded)
        return;
    m_seeded = true;
    emit seededChanged();
}
