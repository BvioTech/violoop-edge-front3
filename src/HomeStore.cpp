#include "HomeStore.h"
#include "RestClient.h"

#include <QDateTime>
#include <QDebug>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

namespace {
const QString kDisplayPath = QStringLiteral("/settings/display");
constexpr int kPollIntervalMs = 15000;
}

HomeStore::HomeStore(RestClient *rest, QObject *parent)
    : QObject(parent)
    , m_rest(rest)
{
    connect(m_rest, &RestClient::requestSucceeded, this,
            [this](const QString &path, int statusCode, const QString &body, qint64, const QVariantMap &) {
                if (path == kDisplayPath)
                    onSucceeded(path, statusCode, body);
            });
    connect(m_rest, &RestClient::requestFailed, this,
            [this](const QString &path, const QString &errorString) {
                if (path == kDisplayPath)
                    onFailed(path, errorString);
            });

    m_pollTimer.setInterval(kPollIntervalMs);
    connect(&m_pollTimer, &QTimer::timeout, this, &HomeStore::refreshAll);
}

void HomeStore::start()
{
    if (m_started)
        return;
    m_started = true;
    refreshAll();
    m_pollTimer.start();
}

void HomeStore::refreshAll()
{
    m_rest->get(kDisplayPath);
}

void HomeStore::onSucceeded(const QString &path, int statusCode, const QString &body)
{
    if (statusCode < 200 || statusCode >= 300) {
        onFailed(path, QStringLiteral("HTTP %1").arg(statusCode));
        return;
    }
    m_failingPaths.remove(path);

    const QJsonObject obj = QJsonDocument::fromJson(body.toUtf8()).object();

    if (path == kDisplayPath) {
        const QString format = obj.value("timeFormat").toString();
        if (format == QLatin1String("12h") || format == QLatin1String("24h")) {
            if (format != m_timeFormat) {
                m_timeFormat = format;
                emit timeFormatChanged();
            }
        }
        if (!m_displaySeeded) {
            m_displaySeeded = true;
            emit displaySeededChanged();
        }
        return;
    }
}

void HomeStore::onFailed(const QString &path, const QString &errorString)
{
    if (path == kDisplayPath && !m_displaySeeded) {
        m_displaySeeded = true;
        emit displaySeededChanged();
    }
    // Leave the last list in place and warn once per bad streak: the poll
    // runs every 5s and the suggestion endpoint is a 404 on today's
    // backend, so warning every time would flood the ship-to-cloud log.
    if (m_failingPaths.contains(path))
        return;
    m_failingPaths.insert(path);
    qWarning("HomeStore: %s failed: %s", qPrintable(path), qPrintable(errorString));
}

qint64 HomeStore::parseTimeMs(const QString &value)
{
    if (value.isEmpty())
        return 0;
    QString iso = value;
    // SQLite's datetime('now') shape is UTC without a zone marker.
    if (!iso.contains(QLatin1Char('T')) && iso.contains(QLatin1Char(' '))) {
        iso.replace(QLatin1Char(' '), QLatin1Char('T'));
        iso += QLatin1Char('Z');
    }
    const QDateTime time = QDateTime::fromString(iso, Qt::ISODate);
    return time.isValid() ? time.toMSecsSinceEpoch() : 0;
}
